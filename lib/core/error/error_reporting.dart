import 'package:flutter/foundation.dart';

/// Registro de errores no capturados.
///
/// Solo local: la app es infantil y no lleva SDKs de terceros ni hace
/// peticiones de red, así que los errores se escriben en el log del sistema
/// (logcat / consola), donde se ven al depurar y en los informes de fallos de
/// la propia tienda. Nunca se envían a ningún servidor.
void reportError(Object error, StackTrace? stack, {String context = 'app'}) {
  debugPrint('[error:$context] $error');
  if (stack != null) debugPrintStack(stackTrace: stack, maxFrames: 15);
}

/// Instala los manejadores globales: errores del framework (build, layout,
/// gestos) y errores asíncronos que nadie capturó. Sin ellos, un fallo en un
/// `Future` sin `await` desaparecía sin dejar rastro.
void installErrorHandlers() {
  final previous = FlutterError.onError;
  FlutterError.onError = (details) {
    reportError(details.exception, details.stack, context: 'flutter');
    // Mantiene el comportamiento por defecto (pantalla roja en debug).
    previous?.call(details);
  };
  PlatformDispatcher.instance.onError = (error, stack) {
    reportError(error, stack, context: 'async');
    return true;
  };
}
