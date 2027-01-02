import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:run_for_win/core/services/audio_service.dart';
import 'package:run_for_win/features/runner/domain/entities/obstacle_mix.dart';
import 'package:run_for_win/features/runner/domain/entities/world_config.dart';
import 'package:run_for_win/features/runner/presentation/game/brix_run_game.dart';
import 'package:run_for_win/features/runner/presentation/game/components/boss_component.dart';
import 'package:run_for_win/features/runner/presentation/game/components/obstacle_component.dart';
import 'package:run_for_win/features/runner/presentation/game/components/powerup_component.dart';

import 'player_position_test.dart' show simulate, startGame;

void _expectBalanced(List<ObstacleMove> moves, {String? reason}) {
  for (final m in ObstacleMove.values) {
    expect(moves.where((x) => x == m).length * 4, moves.length,
        reason: '${reason ?? ''} ${m.name}');
  }
}

/// Cantidad media de obstáculos con la configuración anterior al reparto: uno
/// por intervalo y, en `caos`, un 20 % de probabilidad de un segundo.
double _previousCount(int trackMeters) {
  const dt = 1 / 60;
  var distance = 0.0, speed = 220.0, speedTimer = 0.0, timer = 0.0;
  var count = 0.0;
  while (distance < trackMeters * 100) {
    distance += speed * dt;
    speedTimer += dt;
    if (speedTimer >= 5) {
      speed = min(900, speed + 12);
      speedTimer = 0;
    }
    final meters = distance ~/ 100;
    final bonus = meters < 200 ? 0 : (meters < 600 ? 60 : 160);
    timer += dt;
    if (timer >= (2.2 - (speed + bonus) / 900).clamp(0.65, 2.2)) {
      count += meters < 600 ? 1 : 1.2;
      timer = 0;
    }
  }
  return count;
}

void main() {
  setUpAll(() => AudioService.instance.muteAll = true);

  group('balancedMoves', () {
    test('reparte igual y baja al múltiplo de 4, sin añadir nunca', () {
      for (var count = 0; count <= 41; count++) {
        final moves = balancedMoves(count, Random(count));
        expect(moves.length, count - count % 4);
        _expectBalanced(moves, reason: 'count=$count');
      }
    });

    test('el orden es aleatorio', () {
      expect(
          balancedMoves(40, Random(1)), isNot(balancedMoves(40, Random(2))));
    });
  });

  for (final MapEntry(key: world, value: meters) in worldTrackMeters.entries) {
    testWidgets('$world conserva su cantidad, repartida por igual',
        (tester) async {
      final game =
          await startGame(tester, worldId: world, bossTriggerMeters: meters);
      final planned = game.plannedObstacles;
      final previous = _previousCount(meters);
      _expectBalanced(planned);
      expect(planned.length, previous.floor() - previous.floor() % 4,
          reason: 'antes: $previous');
    });
  }

  testWidgets('antes del jefe salen todos los obstáculos, también con turbo',
      (tester) async {
    final game = await startGame(tester, bossTriggerMeters: 120);
    final planned = game.plannedObstacles;
    expect(planned, isNotEmpty);

    final seen = <ObstacleComponent>{};
    for (var i = 0; i < 3000 && game.phase == GamePhase.running; i++) {
      if (i == 100) game.activatePowerup(PowerupType.boost);
      game.shieldPowerupActive = true; // sobrevive a todo
      game.update(1 / 30);
      seen.addAll(game.activeObstacles);
    }
    game.update(1 / 30);
    seen.addAll(game.activeObstacles);

    expect(game.phase, GamePhase.bossIntro);
    expect(seen.map((o) => o.move), planned);
  });

  testWidgets('reiniciar vuelve a planificar la misma cantidad',
      (tester) async {
    final game = await startGame(tester, bossTriggerMeters: 500);
    final count = game.plannedObstacles.length;
    game.restart();
    expect(game.plannedObstacles, isEmpty);
    await tester.pump(const Duration(milliseconds: 16));
    await tester.pump(const Duration(milliseconds: 16));
    expect(game.plannedObstacles.length, count);
    _expectBalanced(game.plannedObstacles);
  });

  testWidgets('el tutorial queda fuera del reparto', (tester) async {
    final game = await startGame(tester, showTutorial: true);
    await simulate(tester, 2);
    expect(game.tutorialActive, isTrue);
    expect(game.activeObstacles, isNotEmpty);
    expect(game.plannedObstacles, isEmpty);
  });

  group('cada obstáculo se libra solo con su movimiento', () {
    const types = {
      ObstacleMove.right: ObstacleType.wall,
      ObstacleMove.left: ObstacleType.wall,
      ObstacleMove.jump: ObstacleType.block,
      ObstacleMove.duck: ObstacleType.overhead,
    };
    final gestures = <ObstacleMove, void Function(BrixRunGame)>{
      ObstacleMove.right: (g) => g.onSwipeRight(),
      ObstacleMove.left: (g) => g.onSwipeLeft(),
      ObstacleMove.jump: (g) => g.onSwipeUp(),
      ObstacleMove.duck: (g) => g.onSwipeDown(),
    };
    for (final needed in ObstacleMove.values) {
      for (final done in ObstacleMove.values) {
        testWidgets('${needed.name} con ${done.name}', (tester) async {
          final game = await startGame(tester);
          game.add(ObstacleComponent.forMove(needed,
              type: types[needed]!, initialDepth: 0.9));
          gestures[done]!(game);
          await simulate(tester, 0.4);
          expect(game.awaitingContinue, needed != done);
          expect(game.obstacleStreak, needed == done ? 1 : 0,
              reason: 'ocupe los carriles que ocupe, cuenta una vez');
        });
      }
    }
  });

  testWidgets('una pelea limpia son 12 ataques, una tanda de 4 por corazón',
      (tester) async {
    final game = await startGame(tester, bossTriggerMeters: 3);
    final seen = <BossAttackComponent>{};
    for (var i = 0; i < 3000 && game.phase != GamePhase.bossDefeated; i++) {
      // Hace el gesto de cada ataque justo antes de que llegue.
      for (final atk in game.activeBossAttacks) {
        if (atk.resolved || atk.depth < 0.85) continue;
        switch (atk.move!) {
          case ObstacleMove.right:
            if (game.playerLane < 2) game.onSwipeRight();
          case ObstacleMove.left:
            if (game.playerLane > 0) game.onSwipeLeft();
          case ObstacleMove.jump:
            game.onSwipeUp();
          case ObstacleMove.duck:
            game.onSwipeDown();
        }
      }
      game.update(1 / 60);
      seen.addAll(game.activeBossAttacks);
      expect(game.awaitingContinue, isFalse);
    }

    expect(game.phase, GamePhase.bossDefeated);
    final moves = seen.map((a) => a.move!).toList();
    expect(moves.length, 12);
    for (var i = 0; i < 12; i += 4) {
      _expectBalanced(moves.sublist(i, i + 4));
    }
  });
}
