import 'dart:async';

import 'package:flutter/services.dart';

import 'audio_service.dart';

/// Respuesta de la interfaz al pulsar un botón: el «toc» de pieza y un toque
/// háptico ligero.
///
/// Es el **único** punto por el que la UI pide ese clic, para que suene igual
/// en toda la app y se pueda cambiar en un solo sitio. Cómo usarlo:
///
/// - Botones (propios o de Material): `onTap: UiFeedback.wrap(accion)`.
/// - Controles con valor (`Switch`, `TabBar`…): `UiFeedback.wrapValue(...)`.
/// - Si además se quiere el efecto visual de «hundirse» al pulsar, envolver el
///   control en `Pressable`, que ya hace el clic por sí mismo.
abstract final class UiFeedback {
  /// Suena el clic y vibra ligeramente.
  ///
  /// La vibración es de cortesía: donde no existe (web, tests) se ignora.
  static void tap() {
    AudioService.instance.playClick();
    unawaited(HapticFeedback.selectionClick().catchError((Object _) {}));
  }

  /// Devuelve [action] precedida del clic.
  ///
  /// Si [action] es `null` (botón deshabilitado) devuelve `null`: un botón
  /// inactivo sigue viéndose deshabilitado y no suena.
  static VoidCallback? wrap(VoidCallback? action) {
    if (action == null) return null;
    return () {
      tap();
      action();
    };
  }

  /// Igual que [wrap], para callbacks que reciben un valor.
  static ValueChanged<T>? wrapValue<T>(ValueChanged<T>? action) {
    if (action == null) return null;
    return (value) {
      tap();
      action(value);
    };
  }
}
