import 'dart:math';

import 'package:flame/components.dart';
import 'package:flutter/material.dart' hide Image;

import '../brix_run_game.dart';
import 'powerup_badge.dart';

export 'powerup_badge.dart' show PowerupType, PowerupIdentity;

/// Comodín que avanza por la pista hacia el corredor.
///
/// Se dibuja con [PowerupBadgePainter], el mismo badge que el casillero del
/// tacómetro: al llegar a la altura del corredor mide lo mismo que ese
/// casillero, así que el niño reconoce en la pista lo que luego se enciende en
/// el HUD. Solo añade el vaivén de flotación.
class PowerupComponent extends PositionComponent
    with HasGameReference<BrixRunGame> {
  final int lane;
  final PowerupType type;

  double _depth;
  bool collected = false;
  double _age = 0.0;

  double get depth => _depth;

  PowerupComponent({
    required this.lane,
    required this.type,
    double initialDepth = 0.0,
  })  : _depth = initialDepth,
        super(
          size: Vector2.all(PowerupBadgePainter.designSize),
          priority: 4,
        );

  @override
  void onMount() {
    super.onMount();
    game.activePowerups.add(this);
  }

  @override
  void onRemove() {
    game.activePowerups.remove(this);
    super.onRemove();
  }

  @override
  void update(double dt) {
    _depth += game.depthRate * dt;
    _age += dt;
    _syncTransform();
    if (_depth > 1.30) removeFromParent();
  }

  void _syncTransform() {
    final s = game.perspectiveScale(_depth);
    final groundPos = game.perspectivePos(lane, _depth);
    final side = PowerupBadgePainter.designSize * s;
    size.setValues(side, side);
    final bob = sin(_age * 3.5) * 7.0 * s;
    position.setValues(
      groundPos.x - side / 2,
      groundPos.y - side * 1.3 - bob,
    );
    priority = (200 * _depth).floor() + 4;
  }

  @override
  void render(Canvas canvas) {
    PowerupBadgePainter.paintBadge(canvas, type, side: size.x);
  }
}