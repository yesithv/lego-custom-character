/// Lo que el jugador ha desbloqueado con dinero real (o el stub simulado).
///
/// Es el estado persistente de la monetización: saldo de gemas, si se quitaron
/// los anuncios, si la suscripción VIP está activa y qué productos ya posee.
class Entitlements {
  /// Saldo de moneda dura (gemas).
  final int gems;

  /// Total de gemas obtenidas de por vida (compras, VIP diario, faucet de
  /// misiones…). Solo sube. Permite mostrar en la billetera cuántas gemas se
  /// han ganado y, por diferencia con [gems], cuántas se han gastado.
  final int totalGemsEarned;

  /// El jugador compró "quitar anuncios". (Vestigial: el producto ya no se
  /// vende porque no hay anuncios; se conserva por estabilidad del esquema.)
  final bool adsRemoved;

  /// Suscripción VIP activa.
  final bool subscriptionActive;

  /// SKUs ya adquiridos (para no volver a ofrecer no-consumibles y para
  /// restaurar compras).
  final List<String> ownedProductIds;

  /// Último día en que se reclamó el regalo diario VIP (null si nunca).
  final DateTime? lastVipClaim;

  /// Ids de transacción de la tienda (`purchaseID`) ya concedidos. La tienda
  /// puede volver a entregar la misma compra (p. ej. si la app se cerró antes
  /// de confirmarla); con esta lista cada transacción se concede una sola vez.
  /// Acotada a las [maxProcessedPurchases] más recientes.
  final List<String> processedPurchaseIds;

  /// Tope de [processedPurchaseIds] guardados (las re-entregas llegan pronto).
  static const int maxProcessedPurchases = 100;

  const Entitlements({
    this.gems = 0,
    this.totalGemsEarned = 0,
    this.adsRemoved = false,
    this.subscriptionActive = false,
    this.ownedProductIds = const [],
    this.lastVipClaim,
    this.processedPurchaseIds = const [],
  });

  /// Gemas gastadas de por vida (derivado). Nunca negativo.
  int get gemsSpent =>
      (totalGemsEarned - gems) < 0 ? 0 : totalGemsEarned - gems;

  /// No se deben mostrar anuncios si se compraron sin anuncios o hay VIP.
  bool get adsDisabled => adsRemoved || subscriptionActive;

  bool owns(String productId) => ownedProductIds.contains(productId);

  /// Si la transacción [purchaseId] ya se concedió antes.
  bool hasProcessed(String purchaseId) =>
      processedPurchaseIds.contains(purchaseId);

  /// Lista de transacciones procesadas añadiendo [purchaseId] (acotada).
  List<String> withProcessed(String purchaseId) {
    final ids = [...processedPurchaseIds, purchaseId];
    return ids.length <= maxProcessedPurchases
        ? ids
        : ids.sublist(ids.length - maxProcessedPurchases);
  }

  /// Si el VIP puede reclamar hoy su regalo diario (por día natural local).
  bool get canClaimVipDaily {
    if (!subscriptionActive) return false;
    final last = lastVipClaim;
    if (last == null) return true;
    final now = DateTime.now();
    final l = last.toLocal();
    return now.year != l.year || now.month != l.month || now.day != l.day;
  }

  Entitlements copyWith({
    int? gems,
    int? totalGemsEarned,
    bool? adsRemoved,
    bool? subscriptionActive,
    List<String>? ownedProductIds,
    DateTime? lastVipClaim,
    List<String>? processedPurchaseIds,
  }) =>
      Entitlements(
        gems: gems ?? this.gems,
        totalGemsEarned: totalGemsEarned ?? this.totalGemsEarned,
        adsRemoved: adsRemoved ?? this.adsRemoved,
        subscriptionActive: subscriptionActive ?? this.subscriptionActive,
        ownedProductIds: ownedProductIds ?? this.ownedProductIds,
        lastVipClaim: lastVipClaim ?? this.lastVipClaim,
        processedPurchaseIds: processedPurchaseIds ?? this.processedPurchaseIds,
      );
}
