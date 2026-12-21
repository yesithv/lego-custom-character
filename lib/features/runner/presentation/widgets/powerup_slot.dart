import 'package:flutter/material.dart';

import '../game/components/powerup_badge.dart';

/// Casillero del tacómetro (dock de comodines del HUD): el badge del comodín
/// y, debajo, su estado ("10s", "x1", "—"…).
///
/// El badge lo pinta [PowerupBadgePainter], el mismo que dibuja el comodín en
/// la pista: lo que el niño ve venir por la pista es exactamente lo que luego
/// se enciende aquí. Además, cada vez que [pickups] sube (recogió uno de este
/// tipo) el casillero da un rebote corto que une la recogida con el tacómetro.
class PowerupSlot extends StatefulWidget {
  const PowerupSlot({
    super.key,
    required this.type,
    required this.active,
    required this.label,
    this.pickups = 0,
  });

  final PowerupType type;
  final bool active;
  final String label;

  /// Comodines de este tipo recogidos en la carrera. Solo importa que suba:
  /// si baja (carrera nueva) no se anima nada.
  final int pickups;

  static const Duration bounceDuration = Duration(milliseconds: 450);

  /// Escala máxima del rebote (1.0 = tamaño normal).
  static const double bouncePeakScale = 1.3;

  @override
  State<PowerupSlot> createState() => _PowerupSlotState();
}

class _PowerupSlotState extends State<PowerupSlot>
    with SingleTickerProviderStateMixin {
  late final AnimationController _bounce = AnimationController(
    vsync: this,
    duration: PowerupSlot.bounceDuration,
  );

  late final Animation<double> _scale = TweenSequence<double>([
    TweenSequenceItem(
      tween: Tween(begin: 1.0, end: PowerupSlot.bouncePeakScale)
          .chain(CurveTween(curve: Curves.easeOut)),
      weight: 35,
    ),
    TweenSequenceItem(
      tween: Tween(begin: PowerupSlot.bouncePeakScale, end: 1.0)
          .chain(CurveTween(curve: Curves.elasticOut)),
      weight: 65,
    ),
  ]).animate(_bounce);

  @override
  void didUpdateWidget(PowerupSlot oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.pickups > oldWidget.pickups) _bounce.forward(from: 0);
  }

  @override
  void dispose() {
    _bounce.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        ScaleTransition(
          scale: _scale,
          child: SizedBox.square(
            dimension: PowerupBadgePainter.designSize,
            child: CustomPaint(
              painter: PowerupBadgePainter(
                type: widget.type,
                active: widget.active,
              ),
            ),
          ),
        ),
        const SizedBox(height: 3),
        Text(
          widget.label,
          style: TextStyle(
            color: widget.active ? Colors.white : Colors.white38,
            fontWeight: FontWeight.w800,
            fontSize: 10,
          ),
        ),
      ],
    );
  }
}
