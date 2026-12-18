import 'dart:async';

import 'package:in_app_purchase/in_app_purchase.dart';

import '../../../../core/l10n/app_localizations.dart';
import '../../domain/entities/entitlements.dart';
import '../../domain/entities/store_product.dart';
import '../../domain/entities/vip_perks.dart';
import '../../domain/repositories/store_repository.dart';
import '../datasources/store_local_datasource.dart';
import '../models/entitlements_model.dart';

/// Implementación **real** de la tienda con `in_app_purchase`
/// (Google Play Billing / Apple StoreKit). Es la que se registra en móvil
/// (ver `core/di/injection.dart`); en la demo web se usa `StubStoreRepository`
/// porque el plugin no tiene implementación para web.
///
/// Los productos deben estar dados de alta en la consola de la tienda con los
/// mismos IDs que [storeCatalog].
///
/// Diseño:
/// - Las **compras** y la **restauración** pasan por la tienda (dinero real).
/// - El **estado** (gemas, VIP, poseídos, regalo diario) se sigue guardando en
///   local ([StoreLocalDatasource]): la tienda confirma la compra y entonces
///   concedemos el beneficio.
/// - Los métodos que **no** implican dinero (`entitlementsSync`, `spendGems`,
///   `claimVipDaily`) son locales (idénticos al stub).
///
/// Limitaciones asumidas en el MVP v1 (app autónoma, sin servidor propio):
/// - **Sin validación de recibos en servidor.** El beneficio se concede en el
///   cliente cuando la tienda confirma la compra. Es aceptable para un juego de
///   cosméticos: el riesgo es que un dispositivo manipulado se autoconceda
///   gemas, y eso no afecta a otros jugadores (no hay ranking en línea).
/// - **Suscripción sin control de vencimiento.** Se marca `subscriptionActive`
///   al comprar o restaurar, y no se rastrea la fecha de caducidad: al
///   cancelarse, el VIP sigue activo en el dispositivo. Resolverlo requiere
///   servidor (Play Developer API / App Store Server API) → fuera del MVP.
/// - **Estado solo local.** Si el usuario reinstala, debe usar "Restaurar
///   compras" para recuperar lo no consumible; las gemas ya gastadas no se
///   recuperan.
/// - **"Pedir permiso" (Ask to Buy):** una compra puede quedar en
///   [PurchaseStatus.pending] a la espera de aprobación parental; la UI debería
///   contemplar ese estado (aquí simplemente no se resuelve hasta que llega el
///   resultado final).
class InAppPurchaseStoreRepository implements StoreRepository {
  final StoreLocalDatasource _ds;
  final InAppPurchase _iap;
  StreamSubscription<List<PurchaseDetails>>? _sub;

  /// Compras iniciadas por nosotros, esperando confirmación del stream.
  final Map<String, Completer<PurchaseResult>> _pending = {};

  // ── Caché de precios ────────────────────────────────────────────────────────
  // Consultar precios a la tienda es un viaje a Google Play / StoreKit que
  // tarda entre uno y tres segundos. Los precios no cambian mientras la app
  // está abierta, así que se preguntan UNA vez por sesión: la segunda apertura
  // de la Tienda (o la vuelta desde la pantalla de gemas) los tiene ya puestos.

  /// Precios ya resueltos por la tienda, por id de producto.
  final Map<String, String> _priceCache = {};

  /// Ids ya preguntados a la tienda, **respondiera o no**. Un producto que no
  /// esté dado de alta en la consola no va a aparecer por reintentar, y
  /// reintentarlo costaría el viaje completo en cada apertura.
  final Set<String> _priceQueried = {};

  InAppPurchaseStoreRepository(this._ds, {InAppPurchase? iap})
      : _iap = iap ?? InAppPurchase.instance {
    _sub = _iap.purchaseStream.listen(
      _onPurchases,
      onError: _onStreamError,
    );
  }

  /// Cancela la suscripción al stream de la tienda.
  void dispose() => _sub?.cancel();

  /// El servicio de la tienda falló (p. ej. se desconectó Google Play Billing).
  /// Las compras en curso se resuelven como fallidas para que la UI no se
  /// quede esperando una respuesta que ya no va a llegar.
  void _onStreamError(Object error) {
    final pending = Map.of(_pending);
    _pending.clear();
    for (final completer in pending.values) {
      completer.complete(PurchaseResult(
        success: false,
        entitlements: _ds.get().toEntity(),
        error: L10n.t('iap_purchase_error'),
      ));
    }
    _restoreWaiter?.complete();
    _restoreWaiter = null;
  }

  /// Espera a la respuesta de la tienda tras [restorePurchases].
  Completer<void>? _restoreWaiter;

  /// Cuánto se espera, como mucho, a que la tienda entregue lo restaurado.
  static const Duration restoreTimeout = Duration(seconds: 4);

  // ── Estado local (sin dinero) ──────────────────────────────────────────────

  @override
  Future<Entitlements> getEntitlements() async => _ds.get().toEntity();

  @override
  Entitlements entitlementsSync() => _ds.get().toEntity();

  @override
  Future<({Entitlements entitlements, bool success})> spendGems(
      int amount) async {
    var e = _ds.get().toEntity();
    if (amount <= 0 || e.gems < amount) return (entitlements: e, success: false);
    e = e.copyWith(gems: e.gems - amount);
    await _ds.save(EntitlementsModel.fromEntity(e));
    return (entitlements: e, success: true);
  }

  @override
  Future<Entitlements> grantGems(int amount) async {
    var e = _ds.get().toEntity();
    if (amount <= 0) return e;
    e = e.copyWith(
      gems: e.gems + amount,
      totalGemsEarned: e.totalGemsEarned + amount,
    );
    await _ds.save(EntitlementsModel.fromEntity(e));
    return e;
  }

  @override
  Future<({Entitlements entitlements, int gemsGranted})> claimVipDaily() async {
    var e = _ds.get().toEntity();
    if (!e.canClaimVipDaily) return (entitlements: e, gemsGranted: 0);
    e = e.copyWith(
      gems: e.gems + VipPerks.dailyGems,
      totalGemsEarned: e.totalGemsEarned + VipPerks.dailyGems,
      lastVipClaim: DateTime.now(),
    );
    await _ds.save(EntitlementsModel.fromEntity(e));
    return (entitlements: e, gemsGranted: VipPerks.dailyGems);
  }

  // ── Compras reales ─────────────────────────────────────────────────────────

  @override
  Future<Map<String, String>> loadPrices(Set<String> ids) async {
    final pending = ids.difference(_priceQueried);
    if (pending.isNotEmpty && await _iap.isAvailable()) {
      final response = await _iap.queryProductDetails(pending);
      for (final d in response.productDetails) {
        _priceCache[d.id] = d.price;
      }
      // Se marca todo lo preguntado, no solo lo que respondió (ver
      // [_priceQueried]). Si la tienda NO estaba disponible no se marca nada:
      // puede ser falta de red o que aún esté inicializando, y ahí sí conviene
      // reintentar en la siguiente apertura.
      _priceQueried.addAll(pending);
    }
    return {
      for (final id in ids)
        if (_priceCache.containsKey(id)) id: _priceCache[id]!,
    };
  }

  @override
  Future<PurchaseResult> buy(StoreProduct product) async {
    final current = _ds.get().toEntity();

    if (product.type != ProductType.consumable && current.owns(product.id)) {
      return PurchaseResult(
        success: false,
        entitlements: current,
        error: L10n.t('iap_already_owned'),
      );
    }
    if (!await _iap.isAvailable()) {
      return PurchaseResult(
        success: false,
        entitlements: current,
        error: L10n.t('iap_store_unavailable'),
      );
    }

    final response = await _iap.queryProductDetails({product.id});
    if (response.productDetails.isEmpty) {
      return PurchaseResult(
        success: false,
        entitlements: current,
        error: L10n.tp('iap_product_not_found', {'id': product.id}),
      );
    }

    final param = PurchaseParam(productDetails: response.productDetails.first);
    final completer = Completer<PurchaseResult>();
    _pending[product.id] = completer;

    // El diálogo nativo de compra (con control parental de la familia) aparece
    // aquí; el resultado llega por [purchaseStream] → [_onPurchases].
    bool started;
    try {
      started = product.type == ProductType.consumable
          ? await _iap.buyConsumable(purchaseParam: param)
          : await _iap.buyNonConsumable(purchaseParam: param);
    } catch (_) {
      started = false;
    }
    if (!started) {
      // La tienda no llegó a abrir la compra: no habrá respuesta por el stream.
      if (identical(_pending[product.id], completer)) {
        _pending.remove(product.id);
      }
      if (!completer.isCompleted) {
        completer.complete(PurchaseResult(
          success: false,
          entitlements: _ds.get().toEntity(),
          error: L10n.t('iap_purchase_error'),
        ));
      }
    }
    return completer.future;
  }

  @override
  Future<Entitlements> restorePurchases() async {
    final waiter = Completer<void>();
    _restoreWaiter = waiter;
    await _iap.restorePurchases();
    // Lo restaurado llega por el stream y se concede ahí: se espera a esa
    // entrega (o a un tope, por si no hay nada que restaurar) para no informar
    // al jugador antes de que el estado esté de verdad actualizado.
    await waiter.future.timeout(restoreTimeout, onTimeout: () {});
    if (identical(_restoreWaiter, waiter)) _restoreWaiter = null;
    return _ds.get().toEntity();
  }

  // ── Stream de la tienda ────────────────────────────────────────────────────

  Future<void> _onPurchases(List<PurchaseDetails> purchases) async {
    for (final p in purchases) {
      switch (p.status) {
        case PurchaseStatus.purchased:
        case PurchaseStatus.restored:
          final ent = await _grant(p.productID, purchaseId: p.purchaseID);
          if (p.pendingCompletePurchase) await _iap.completePurchase(p);
          _pending.remove(p.productID)?.complete(
                PurchaseResult(success: true, entitlements: ent),
              );
        case PurchaseStatus.error:
          if (p.pendingCompletePurchase) await _iap.completePurchase(p);
          _pending.remove(p.productID)?.complete(
                PurchaseResult(
                  success: false,
                  entitlements: _ds.get().toEntity(),
                  error: p.error?.message ?? L10n.t('iap_purchase_error'),
                ),
              );
        case PurchaseStatus.canceled:
          if (p.pendingCompletePurchase) await _iap.completePurchase(p);
          _pending.remove(p.productID)?.complete(
                PurchaseResult(
                  success: false,
                  entitlements: _ds.get().toEntity(),
                  error: L10n.t('iap_purchase_canceled'),
                ),
              );
        case PurchaseStatus.pending:
          // A la espera (p. ej. aprobación parental "Pedir permiso"). No es un
          // fallo: resolvemos el completer como `pending` para que la UI se
          // desbloquee y avise al usuario. El beneficio se concederá cuando
          // llegue el estado final (`purchased`), que persiste vía [_grant]
          // aunque ya no haya completer, y se verá al recargar la Tienda.
          _pending.remove(p.productID)?.complete(
                PurchaseResult(
                  success: false,
                  pending: true,
                  entitlements: _ds.get().toEntity(),
                ),
              );
      }
    }
    // Una entrega tras pedir "Restaurar compras" (aunque venga vacía) es la
    // respuesta de la tienda: ya se puede informar al jugador.
    _restoreWaiter?.complete();
    _restoreWaiter = null;
  }

  /// Concede el beneficio de [productId] y persiste el estado. Los packs
  /// cosméticos solo se registran como poseídos; sus accesorios los entrega
  /// `ReconcileOwnedContent` sobre el wallet.
  ///
  /// Idempotente por transacción: si [purchaseId] ya se concedió (la tienda
  /// re-entregó la misma compra), no se vuelve a sumar nada.
  Future<Entitlements> _grant(String productId, {String? purchaseId}) async {
    var e = _ds.get().toEntity();
    if (purchaseId != null && purchaseId.isNotEmpty) {
      if (e.hasProcessed(purchaseId)) return e;
      e = e.copyWith(processedPurchaseIds: e.withProcessed(purchaseId));
    }
    final product = _catalogById(productId);
    if (product != null) {
      switch (product.kind) {
        case ProductKind.gems:
          e = e.copyWith(
            gems: e.gems + product.gemAmount,
            totalGemsEarned: e.totalGemsEarned + product.gemAmount,
          );
        case ProductKind.removeAds:
          e = e.copyWith(adsRemoved: true);
        case ProductKind.subscription:
          e = e.copyWith(subscriptionActive: true);
        case ProductKind.cosmeticBundle:
          // Accesorios y monedas los concede la UI sobre el wallet; aquí las
          // gemas del pack. Solo en la primera compra (no al restaurar): el
          // pack es no consumible y `owns` aún es false la primera vez.
          if (product.gemAmount > 0 && !e.owns(productId)) {
            e = e.copyWith(
              gems: e.gems + product.gemAmount,
              totalGemsEarned: e.totalGemsEarned + product.gemAmount,
            );
          }
      }
    }
    if (!e.owns(productId)) {
      e = e.copyWith(ownedProductIds: [...e.ownedProductIds, productId]);
    }
    await _ds.save(EntitlementsModel.fromEntity(e));
    return e;
  }

  StoreProduct? _catalogById(String id) {
    for (final p in storeCatalog) {
      if (p.id == id) return p;
    }
    return null;
  }
}
