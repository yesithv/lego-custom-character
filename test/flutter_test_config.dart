import 'dart:async';

import 'package:run_for_win/core/services/audio_service.dart';

/// Configuración común a todos los tests (flutter_test la carga sola).
///
/// Corta el audio real: los botones hacen sonar el clic de la interfaz y, sin
/// esto, cada toque de un test de widgets intentaría crear reproductores
/// nativos de audioplayers. Los tests que verifican el audio lo reactivan con
/// dobles de prueba (ver `audio_service_test.dart`).
Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  AudioService.instance.muteAll = true;
  await testMain();
}
