/// Arranque del almacenamiento local con recuperación de errores.
///
/// Si una caja de Hive no se puede abrir (archivo dañado, registro que el
/// adapter ya no sabe leer…), antes la app se quedaba en negro al arrancar.
/// Aquí se distingue:
/// - Cajas **prescindibles** (analítica local): se borran y se recrean vacías
///   sin preguntar; perderlas no afecta al jugador.
/// - Cajas con **progreso o compras**: no se borran nunca solas. Se informa con
///   [StorageStartupException] para que la UI pregunte al jugador (reintentar o
///   restablecer esas cajas, ver `StartupErrorApp`).
library;

/// Una o más cajas con datos del jugador no se pudieron abrir.
class StorageStartupException implements Exception {
  final List<String> boxes;
  const StorageStartupException(this.boxes);

  @override
  String toString() => 'StorageStartupException(${boxes.join(', ')})';
}

/// Abre en paralelo todas las cajas de [openers] (nombre → apertura).
///
/// Las cajas de [disposable] que fallen se borran con [deleteBox] y se reabren
/// vacías. Si alguna otra falla, lanza [StorageStartupException] con sus
/// nombres (después de intentar abrir todas, para informar de todas a la vez).
Future<void> openStorage({
  required Map<String, Future<void> Function()> openers,
  required Set<String> disposable,
  required Future<void> Function(String name) deleteBox,
  void Function(Object error, StackTrace stack, String box)? onError,
}) async {
  final failed = <String>[];

  Future<void> openOne(String name, Future<void> Function() open) async {
    try {
      await open();
    } catch (error, stack) {
      onError?.call(error, stack, name);
      if (!disposable.contains(name)) {
        failed.add(name);
        return;
      }
      try {
        await deleteBox(name);
        await open();
      } catch (error, stack) {
        onError?.call(error, stack, name);
        failed.add(name);
      }
    }
  }

  await Future.wait([
    for (final entry in openers.entries) openOne(entry.key, entry.value),
  ]);
  if (failed.isNotEmpty) {
    // Orden estable (el de [openers]) para mensajes y tests reproducibles.
    final order = openers.keys.toList();
    failed.sort((a, b) => order.indexOf(a).compareTo(order.indexOf(b)));
    throw StorageStartupException(failed);
  }
}
