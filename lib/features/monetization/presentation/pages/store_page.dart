import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/di/injection.dart';
import '../../../../core/l10n/app_localizations.dart';
import '../../../../core/services/ui_feedback.dart';
import '../../../../core/widgets/game_snackbar.dart';
import '../../../analytics/domain/analytics_service.dart';
import '../../../analytics/domain/entities/analytics_event.dart';
import '../../../economy/presentation/bloc/wallet_bloc.dart';
import '../../../economy/presentation/bloc/wallet_event.dart';
import '../../domain/entities/entitlements.dart';
import '../../domain/entities/store_product.dart';
import '../../domain/entities/vip_perks.dart';
import '../../domain/repositories/store_repository.dart';
import '../../domain/usecases/reconcile_owned_content.dart';
import '../widgets/parental_gate.dart';

/// Tienda del juego.
///
/// Muestra el catálogo de [storeCatalog] y ejecuta las compras a través del
/// [StoreRepository] (hoy simulado). Toda compra pasa por la
/// [ParentalGate]. Los packs cosméticos desbloquean accesorios en el wallet.
class StorePage extends StatefulWidget {
  const StorePage({super.key});

  @override
  State<StorePage> createState() => _StorePageState();
}

class _StorePageState extends State<StorePage> {
  final StoreRepository _store = sl<StoreRepository>();
  final AnalyticsService _analytics = sl<AnalyticsService>();

  /// Estado de desbloqueos. Se lee de local (Hive) de forma **síncrona**, así
  /// que la Tienda tiene todo lo que necesita para pintarse ya en su primer
  /// frame: no hay nada que esperar.
  late Entitlements _ent = _store.entitlementsSync();

  /// Precios reales localizados por id (moneda del usuario). Vacío en web o
  /// mientras la tienda todavía no ha respondido: se cae al `priceLabel` de
  /// relleno del catálogo (ver [_priceLabel]).
  Map<String, String> _prices = {};
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _analytics.track(AnalyticsEvents.storeOpen);
    _loadPrices();
  }

  /// Pide a la tienda los precios reales **en segundo plano**.
  ///
  /// Antes la pantalla entera esperaba a esta consulta detrás de un spinner, y
  /// es un viaje a Google Play / StoreKit de uno a tres segundos. El precio
  /// real es un adorno —hay etiqueta de relleno para cada producto—, así que no
  /// tiene por qué bloquear nada: el catálogo se pinta al instante y las
  /// etiquetas se sustituyen cuando la tienda contesta. El repositorio cachea
  /// la respuesta, de modo que las siguientes aperturas ya la tienen.
  Future<void> _loadPrices() async {
    final prices =
        await _store.loadPrices(storeCatalog.map((p) => p.id).toSet());
    if (!mounted || prices.isEmpty) return;
    setState(() => _prices = prices);
  }

  /// Relee el estado de desbloqueos desde local. Se usa al volver de la
  /// pantalla de gemas, que puede haber cambiado el saldo. Es síncrono: no
  /// merece ni spinner ni `await`.
  void _refreshEntitlements() {
    setState(() => _ent = _store.entitlementsSync());
  }

  /// Precio a mostrar: el real de la tienda si está disponible, si no el de
  /// relleno del catálogo.
  String _priceLabel(StoreProduct p) => _prices[p.id] ?? p.priceLabel;

  Future<void> _buy(StoreProduct product) async {
    if (_busy) return;

    final oneTime = product.type != ProductType.consumable;
    if (oneTime && _ent.owns(product.id)) {
      _snack(context.l10n.trp('already_owned', {
        'title': context.l10n.storeProductTitle(product.id, product.title),
      }));
      return;
    }

    // Compuerta parental obligatoria antes de cualquier compra.
    _analytics.track(AnalyticsEvents.parentalGateShown);
    final approved = await ParentalGate.show(context);
    if (!approved || !mounted) return;
    _analytics.track(AnalyticsEvents.parentalGatePassed);
    _analytics
        .track(AnalyticsEvents.purchaseAttempt, params: {'product': product.id});

    setState(() => _busy = true);
    try {
      await _completePurchase(product);
    } finally {
      // Pase lo que pase (incluida una excepción de la tienda), los botones de
      // compra vuelven a estar disponibles.
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _completePurchase(StoreProduct product) async {
    PurchaseResult result;
    try {
      result = await _store.buy(product);
    } catch (_) {
      if (mounted) _snack(context.l10n.tr('purchase_failed'));
      return;
    }
    if (!mounted) return;

    if (result.pending) {
      // "Pedir permiso" (Ask to Buy): la compra espera aprobación de un adulto.
      // No es éxito ni fallo; el beneficio llegará al confirmarse.
      _analytics.track(AnalyticsEvents.purchaseAttempt,
          params: {'product': product.id, 'pending': 'true'});
      _snack(context.l10n.tr('iap_purchase_pending'));
      return;
    }

    if (result.success) {
      _analytics.track(AnalyticsEvents.purchaseSuccess, params: {
        'product': product.id,
        'kind': product.kind.name,
      });
      // Los packs cosméticos entregan sus accesorios (vía la reconciliación,
      // idempotente) y, si trae, sus monedas en el wallet existente. Las gemas
      // del pack ya las concedió el repositorio.
      if (product.kind == ProductKind.cosmeticBundle) {
        final wallet = context.read<WalletBloc>();
        await sl<ReconcileOwnedContent>()();
        if (product.coinAmount > 0) {
          wallet.add(EarnCoinsEvent(product.coinAmount));
        }
        wallet.add(const LoadWallet());
        if (!mounted) return;
      }
      setState(() => _ent = result.entitlements);
      _snack(context.l10n.trp('purchase_done', {
        'title': context.l10n.storeProductTitle(product.id, product.title),
      }));
    } else {
      _snack(result.error ?? context.l10n.tr('purchase_failed'));
    }
  }

  Future<void> _restore() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final wallet = context.read<WalletBloc>();
      final e = await _store.restorePurchases();
      // Un pack restaurado (p. ej. tras borrar datos) vuelve con sus accesorios.
      final granted = await sl<ReconcileOwnedContent>()();
      if (granted.isNotEmpty) wallet.add(const LoadWallet());
      if (!mounted) return;
      setState(() => _ent = e);
      _snack(context.l10n.tr('purchases_restored'));
    } catch (_) {
      if (mounted) _snack(context.l10n.tr('purchase_failed'));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _claimVipDaily() async {
    if (_busy) return;
    setState(() => _busy = true);
    final result = await _store.claimVipDaily();
    if (!mounted) return;
    setState(() {
      _ent = result.entitlements;
      _busy = false;
    });
    if (result.gemsGranted > 0) {
      _analytics.track(AnalyticsEvents.vipDailyClaim,
          params: {'gems': result.gemsGranted});
      _snack(context.l10n.trp('vip_gift_snack', {'n': result.gemsGranted}));
    } else {
      _snack(context.l10n.tr('vip_already_claimed'));
    }
  }

  void _snack(String msg) {
    showGameSnackBar(context, msg);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF063574),
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        foregroundColor: Colors.white,
        title: Text('🛍️ ${context.l10n.tr('store_title')}',
            style: const TextStyle(fontWeight: FontWeight.w900)),
        actions: [
          TextButton(
            onPressed: UiFeedback.wrap(_busy ? null : _restore),
            child: Text(context.l10n.tr('store_restore'),
                style: const TextStyle(color: Colors.white70, fontSize: 13)),
          ),
        ],
      ),
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xFF1466C8), Color(0xFF0A4A9E), Color(0xFF063574)],
          ),
        ),
        child: SafeArea(
          top: false,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
            children: [
              _StatusHeader(ent: _ent),
              const SizedBox(height: 10),
              _RedeemGemsButton(
                onTap: () async {
                  await context.pushNamed('gems');
                  // Al volver, refresca el saldo de gemas.
                  if (mounted) _refreshEntitlements();
                },
              ),
              if (_ent.subscriptionActive) ...[
                const SizedBox(height: 10),
                _VipDailyCard(
                  available: _ent.canClaimVipDaily,
                  busy: _busy,
                  onClaim: _claimVipDaily,
                ),
              ],
              // El aviso de "compras simuladas" solo aplica a la demo web
              // (stub). En móvil el pago es real: mostrarlo confundiría.
              if (kIsWeb) ...[
                const SizedBox(height: 12),
                const _StubBanner(),
              ],
              const SizedBox(height: 12),
              ...storeCatalog.map((p) => _ProductCard(
                    product: p,
                    priceLabel: _priceLabel(p),
                    owned: p.type != ProductType.consumable &&
                        _ent.owns(p.id),
                    busy: _busy,
                    onBuy: () => _buy(p),
                  )),
            ],
          ),
        ),
      ),
    );
  }
}

/// Cabecera con el estado: gemas, sin-anuncios y VIP.
class _StatusHeader extends StatelessWidget {
  final Entitlements ent;
  const _StatusHeader({required this.ent});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: Colors.white24, width: 1),
      ),
      child: Row(
        children: [
          const Text('💎', style: TextStyle(fontSize: 22)),
          const SizedBox(width: 8),
          Text(
            '${ent.gems}',
            style: const TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.w900,
              fontSize: 20,
            ),
          ),
          const SizedBox(width: 4),
          Text(context.l10n.tr('gems_label'),
              style: const TextStyle(color: Colors.white60, fontSize: 13)),
          const Spacer(),
          if (ent.subscriptionActive)
            const _MiniBadge(emoji: '👑', label: 'VIP'),
        ],
      ),
    );
  }
}

class _MiniBadge extends StatelessWidget {
  final String emoji;
  final String label;
  const _MiniBadge({required this.emoji, required this.label});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: const Color(0xFF43A047).withValues(alpha: 0.9),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text('$emoji $label',
          style: const TextStyle(
              color: Colors.white, fontSize: 11, fontWeight: FontWeight.w800)),
    );
  }
}

/// Botón que lleva a la canjería de gemas.
class _RedeemGemsButton extends StatelessWidget {
  final VoidCallback onTap;
  const _RedeemGemsButton({required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white.withValues(alpha: 0.06),
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: UiFeedback.wrap(onTap),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: Colors.white24, width: 1),
          ),
          child: Row(
            children: [
              const Text('💎', style: TextStyle(fontSize: 18)),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  context.l10n.tr('redeem_gems_for_prizes'),
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w800,
                    fontSize: 14,
                  ),
                ),
              ),
              const Icon(Icons.chevron_right_rounded, color: Colors.white54),
            ],
          ),
        ),
      ),
    );
  }
}

/// Tarjeta del regalo diario VIP (solo visible para suscriptores).
class _VipDailyCard extends StatelessWidget {
  final bool available;
  final bool busy;
  final VoidCallback onClaim;

  const _VipDailyCard({
    required this.available,
    required this.busy,
    required this.onClaim,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            const Color(0xFFB8860B).withValues(alpha: 0.35),
            const Color(0xFF8A5E00).withValues(alpha: 0.25),
          ],
        ),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFFFD700), width: 1.5),
      ),
      child: Row(
        children: [
          const Text('👑', style: TextStyle(fontSize: 22)),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  context.l10n.tr('vip_daily_title'),
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w900,
                    fontSize: 15,
                  ),
                ),
                Text(
                  context.l10n
                      .trp('vip_daily_subtitle', {'n': VipPerks.dailyGems}),
                  style: const TextStyle(color: Colors.white70, fontSize: 12),
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor:
                  available ? const Color(0xFFFFD700) : Colors.white24,
              foregroundColor:
                  available ? const Color(0xFF3D2C00) : Colors.white54,
              shape:
                  RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            ),
            onPressed: UiFeedback.wrap((busy || !available) ? null : onClaim),
            child: Text(
              available
                  ? context.l10n.tr('vip_claim')
                  : context.l10n.tr('vip_tomorrow'),
              style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 13),
            ),
          ),
        ],
      ),
    );
  }
}

/// Aviso de que las compras son simuladas (entorno de desarrollo).
class _StubBanner extends StatelessWidget {
  const _StubBanner();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: const Color(0xFFFFB300).withValues(alpha: 0.18),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFFFB300), width: 1),
      ),
      child: Row(
        children: [
          const Text('🧪', style: TextStyle(fontSize: 14)),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              context.l10n.tr('store_stub_banner'),
              style: const TextStyle(color: Colors.white, fontSize: 11.5),
            ),
          ),
        ],
      ),
    );
  }
}

class _ProductCard extends StatelessWidget {
  final StoreProduct product;

  /// Precio ya resuelto (real de la tienda o de relleno). Ver `_priceLabel`.
  final String priceLabel;
  final bool owned;
  final bool busy;
  final VoidCallback onBuy;

  const _ProductCard({
    required this.product,
    required this.priceLabel,
    required this.owned,
    required this.busy,
    required this.onBuy,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white24, width: 1),
      ),
      child: Row(
        children: [
          Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.10),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Center(
                child: Text(product.emoji,
                    style: const TextStyle(fontSize: 24))),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        context.l10n.storeProductTitle(product.id, product.title),
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w900,
                          fontSize: 15,
                        ),
                      ),
                    ),
                    if (product.badge != null) ...[
                      const SizedBox(width: 6),
                      _MarketingBadge(
                        label: context.l10n
                                .storeProductBadge(product.id, product.badge) ??
                            product.badge!,
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  context.l10n
                      .storeProductDescription(product.id, product.description),
                  style: const TextStyle(color: Colors.white60, fontSize: 12),
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          owned
              ? const _OwnedChip()
              : _BuyButton(
                  label: priceLabel,
                  busy: busy,
                  onTap: onBuy,
                ),
        ],
      ),
    );
  }
}

/// Etiqueta de marketing (p. ej. "MÁS POPULAR", "MEJOR VALOR") en las tarjetas
/// de producto. Naranja llamativo para captar la mirada sin ser agresivo.
class _MarketingBadge extends StatelessWidget {
  final String label;
  const _MarketingBadge({required this.label});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFFFF8A00), Color(0xFFFF5A00)],
        ),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        label,
        style: const TextStyle(
          color: Colors.white,
          fontSize: 9,
          fontWeight: FontWeight.w900,
          letterSpacing: 0.5,
        ),
      ),
    );
  }
}

class _OwnedChip extends StatelessWidget {
  const _OwnedChip();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: const Color(0xFF43A047),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(context.l10n.tr('owned'),
          style: const TextStyle(
              color: Colors.white, fontWeight: FontWeight.w800, fontSize: 12)),
    );
  }
}

class _BuyButton extends StatelessWidget {
  final String label;
  final bool busy;
  final VoidCallback onTap;

  const _BuyButton({
    required this.label,
    required this.busy,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return ElevatedButton(
      style: ElevatedButton.styleFrom(
        backgroundColor: const Color(0xFFFFD700),
        foregroundColor: const Color(0xFF3D2C00),
        shape:
            RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      ),
      onPressed: UiFeedback.wrap(busy ? null : onTap),
      child: Text(
        label,
        style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 13),
      ),
    );
  }
}
