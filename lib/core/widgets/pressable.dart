import 'package:flutter/material.dart';

import '../services/ui_feedback.dart';

/// Hace que cualquier widget se comporte como un **botón de pieza**: al
/// pulsarlo se hunde, al soltarlo rebota y suena el clic de [UiFeedback].
///
/// Pensado para los controles hechos a mano (`Container` + `GestureDetector`:
/// chips, muestras de color, tarjetas), que no tenían ninguna respuesta al
/// tocarlos. Con [onTap] a `null` queda inerte: ni se hunde ni suena.
class Pressable extends StatefulWidget {
  const Pressable({
    super.key,
    required this.onTap,
    required this.child,
    this.pressedScale = 0.9,
    this.feedback = true,
    this.behavior = HitTestBehavior.opaque,
  }) : assert(pressedScale > 0 && pressedScale <= 1);

  final VoidCallback? onTap;
  final Widget child;

  /// Escala del widget mientras está pulsado (1 = sin efecto).
  final double pressedScale;

  /// Si suena el clic al pulsar. Desactívalo solo si la acción ya tiene un
  /// sonido propio que lo sustituye.
  final bool feedback;

  final HitTestBehavior behavior;

  @override
  State<Pressable> createState() => _PressableState();
}

class _PressableState extends State<Pressable>
    with SingleTickerProviderStateMixin {
  static const _pressDuration = Duration(milliseconds: 70);
  static const _releaseDuration = Duration(milliseconds: 220);

  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: _pressDuration,
    reverseDuration: _releaseDuration,
  );

  /// Al hundirse va directo; al soltar, `easeInBack` pasa un pelo de largo
  /// antes de asentarse: el pequeño rebote de una pieza que se suelta.
  late final Animation<double> _depth = CurvedAnimation(
    parent: _controller,
    curve: Curves.easeOut,
    reverseCurve: Curves.easeInBack,
  );

  bool _pressed = false;

  bool get _enabled => widget.onTap != null;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _handleTapDown(TapDownDetails _) {
    _pressed = true;
    _controller.forward();
  }

  void _handleTapUp(TapUpDetails _) {
    _pressed = false;
    // En un toque rápido el «down» y el «up» llegan casi juntos: se termina de
    // hundir antes de rebotar para que el efecto se vea siempre.
    _controller.forward().whenCompleteOrCancel(() {
      if (mounted && !_pressed) _controller.reverse();
    });
  }

  void _handleTapCancel() {
    _pressed = false;
    _controller.reverse();
  }

  void _handleTap() {
    if (widget.feedback) UiFeedback.tap();
    widget.onTap?.call();
  }

  @override
  Widget build(BuildContext context) {
    final enabled = _enabled;
    return MouseRegion(
      cursor: enabled ? SystemMouseCursors.click : MouseCursor.defer,
      child: GestureDetector(
        behavior: widget.behavior,
        onTapDown: enabled ? _handleTapDown : null,
        onTapUp: enabled ? _handleTapUp : null,
        onTapCancel: enabled ? _handleTapCancel : null,
        onTap: enabled ? _handleTap : null,
        child: AnimatedBuilder(
          animation: _depth,
          builder: (context, child) => Transform.scale(
            scale: 1 - (1 - widget.pressedScale) * _depth.value,
            child: child,
          ),
          child: widget.child,
        ),
      ),
    );
  }
}
