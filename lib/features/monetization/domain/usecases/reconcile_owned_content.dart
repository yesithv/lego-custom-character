import '../../../economy/domain/repositories/wallet_repository.dart';
import '../entities/store_product.dart';
import '../repositories/store_repository.dart';

/// Garantiza que cada pack cosmético **poseído** tiene sus accesorios en el
/// wallet.
///
/// La posesión del pack (entitlements) y sus accesorios (wallet) viven en dos
/// cajas distintas. Si la app se cerraba entre la confirmación de la compra y
/// la entrega de los accesorios, o el jugador restauraba compras tras borrar
/// datos, el pack constaba como comprado pero sin su contenido, y como es no
/// consumible ya no se podía volver a comprar. Este caso de uso repara ese
/// estado: es idempotente (solo añade lo que falta) y se ejecuta al arrancar,
/// tras cada compra de pack y tras "Restaurar compras".
///
/// Las monedas del pack no se re-entregan: son moneda gastable y el wallet no
/// guarda si ya se abonaron, así que repetirlas regalaría monedas.
class ReconcileOwnedContent {
  final StoreRepository store;
  final WalletRepository wallet;

  ReconcileOwnedContent({required this.store, required this.wallet});

  /// Devuelve los ids de accesorio que se han tenido que entregar (vacío si el
  /// estado ya era coherente).
  Future<List<String>> call() async {
    final owned = store.entitlementsSync();
    final unlocked = (await wallet.getWallet()).unlockedParts.toSet();
    final granted = <String>[];
    for (final product in storeCatalog) {
      if (product.kind != ProductKind.cosmeticBundle) continue;
      if (!owned.owns(product.id)) continue;
      for (final partId in product.grantsPartIds) {
        if (unlocked.contains(partId)) continue;
        final result = await wallet.unlockPart(partId, 0);
        if (result.success) {
          unlocked.add(partId);
          granted.add(partId);
        }
      }
    }
    return granted;
  }
}
