import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:run_for_win/core/l10n/app_localizations.dart';
import 'package:run_for_win/core/l10n/app_strings.dart';
import 'package:run_for_win/core/services/audio_service.dart';
import 'package:run_for_win/features/runner/presentation/game/brix_run_game.dart';
import 'package:run_for_win/features/runner/presentation/game/components/obstacle_component.dart';
import 'package:run_for_win/features/runner/presentation/game/components/player_component.dart';
import 'package:run_for_win/features/runner/presentation/game/components/score_popup_component.dart';
import 'package:run_for_win/features/runner/presentation/game/components/tutorial_hint_component.dart';
import 'package:run_for_win/features/runner/presentation/game/tutorial_step.dart';

import 'player_position_test.dart' show startGame;

/// Tutorial guiado de controles y su **pausa enseñable**.
///
/// En pruebas con niños no se descubría que el corredor puede saltar y
/// agacharse: las flechas ↑/↓ se leían como "avanzar/retroceder" en la pista en
/// perspectiva, y los obstáculos del tutorial atravesaban al corredor sin
/// consecuencia hiciera lo que hiciera. Ahora cada paso congela el mundo
/// delante del obstáculo hasta que el jugador hace el gesto, con un fantasma
/// que muestra el movimiento y un dedo que enseña el swipe.
void main() {
  setUpAll(() => AudioService.instance.muteAll = true);

  group('TutorialStep: qué pide cada paso', () {
    test('desde el carril inicial, cada paso de carril pide UN solo swipe', () {
      // El corredor arranca en el centro; siguiendo la flecha una vez por paso
      // tiene que quedar en el hueco. Si alguien reordena la secuencia o cambia
      // el carril de salida, este test avisa.
      var lane = 1;
      for (final step in TutorialStep.sequence
          .where((s) => s.action == TutorialAction.changeLane)) {
        expect(
          step.isSatisfiedBy(lane: lane, jumping: false, sliding: false),
          isFalse,
          reason: 'el paso no debe empezar ya cumplido',
        );
        lane += step.directionFrom(lane) == HintDirection.left ? -1 : 1;
        expect(
          step.isSatisfiedBy(lane: lane, jumping: false, sliding: false),
          isTrue,
          reason: 'un swipe en la dirección indicada debe bastar',
        );
      }
    });

    test('saltar y agacharse se enseñan con ↑ y ↓, en ese orden y al final', () {
      final vertical = TutorialStep.sequence
          .skipWhile((s) => s.action == TutorialAction.changeLane)
          .map((s) => s.directionFrom(1))
          .toList();
      expect(vertical, [HintDirection.up, HintDirection.down]);
    });

    test('cada acción solo se cumple con su propio movimiento', () {
      const jump = TutorialStep.jump();
      const duck = TutorialStep.duck();
      const lane = TutorialStep.lane(0);

      expect(jump.isSatisfiedBy(lane: 1, jumping: true, sliding: false), isTrue);
      expect(jump.isSatisfiedBy(lane: 1, jumping: false, sliding: true), isFalse,
          reason: 'agacharse no vale para el paso de saltar');
      expect(jump.isSatisfiedBy(lane: 0, jumping: false, sliding: false),
          isFalse);

      expect(duck.isSatisfiedBy(lane: 1, jumping: false, sliding: true), isTrue);
      expect(duck.isSatisfiedBy(lane: 1, jumping: true, sliding: false), isFalse,
          reason: 'saltar no vale para el paso de agacharse');

      expect(lane.isSatisfiedBy(lane: 0, jumping: false, sliding: false),
          isTrue);
      expect(lane.isSatisfiedBy(lane: 1, jumping: true, sliding: false),
          isFalse);
    });

    test('la flecha de carril apunta siempre al hueco, aunque el jugador se pase',
        () {
      const center = TutorialStep.lane(1);
      expect(center.directionFrom(0), HintDirection.right);
      expect(center.directionFrom(2), HintDirection.left);
      const left = TutorialStep.lane(0);
      expect(left.directionFrom(2), HintDirection.left);
    });
  });

  group('TutorialPacing: la pausa enseñable', () {
    test('con el paso cumplido el mundo nunca frena', () {
      for (final tti in [0.0, 0.1, TutorialPacing.freezeAt, 0.5, 9.0]) {
        expect(TutorialPacing.timeScale(timeToImpact: tti, satisfied: true), 1,
            reason: 'tti=$tti');
      }
    });

    test('lejos va a ritmo normal, a freezeAt se congela y entre medias frena',
        () {
      double scale(double tti) =>
          TutorialPacing.timeScale(timeToImpact: tti, satisfied: false);

      expect(scale(double.infinity), 1);
      expect(scale(TutorialPacing.slowFrom), 1);
      expect(scale(TutorialPacing.freezeAt), 0);
      expect(scale(0.05), 0, reason: 'pasado el punto de espera sigue quieto');

      var previous = 1.0;
      for (var tti = TutorialPacing.slowFrom;
          tti >= TutorialPacing.freezeAt;
          tti -= 0.01) {
        final s = scale(tti);
        expect(s, lessThanOrEqualTo(previous),
            reason: 'la frenada no puede acelerar (tti=$tti)');
        previous = s;
      }
    });

    for (final fps in [60, 15]) {
      test('a $fps fps la frenada acaba en ~0.5 s y sin pasarse del punto', () {
        // Integra la llegada del obstáculo como lo hace el juego: cada frame
        // avanza `escala · dt` segundos de los que le quedan.
        final dt = 1 / fps;
        var tti = TutorialPacing.slowFrom;
        var elapsed = 0.0;
        while (TutorialPacing.timeScale(timeToImpact: tti, satisfied: false) >
            0) {
          tti -= TutorialPacing.timeScale(timeToImpact: tti, satisfied: false) *
              dt;
          elapsed += dt;
          expect(elapsed, lessThan(2), reason: 'la frenada no termina nunca');
        }
        final ideal =
            2 * (TutorialPacing.slowFrom - TutorialPacing.freezeAt);
        // Margen de dos frames (más un poco) por integrar a pasos discretos.
        // Una frenada proporcional (asintótica) tardaría más de 2 s en parar.
        expect(elapsed, closeTo(ideal, 2 * dt + 0.01),
            reason: 'deceleración constante: 2·tramo, no una cola asintótica');
        expect(tti, greaterThan(0.10 * PlayerComponent.jumpDuration),
            reason: 'aun pasándose, el salto debe seguir librando el obstáculo');
      });
    }

    test('el punto de espera cae dentro de lo que libran el salto y el agachado',
        () {
      // CollisionSystem da por librado un salto entre el 10 % y el 90 % de su
      // duración, y un agachado durante toda su duración. Si se retocan esos
      // tiempos, el tutorial no puede quedar enseñando un timing que falla.
      expect(TutorialPacing.freezeAt,
          greaterThan(0.10 * PlayerComponent.jumpDuration));
      expect(TutorialPacing.freezeAt,
          lessThan(0.90 * PlayerComponent.jumpDuration));
      expect(TutorialPacing.freezeAt, lessThan(PlayerComponent.slideDuration));
    });
  });

  group('La pausa en la partida', () {
    testWidgets('sin gesto, el mundo se congela delante del obstáculo y espera',
        (tester) async {
      final game = await startGame(tester, showTutorial: true);
      await _waitForFreeze(tester, game);

      final depths = _tutorialObstacles(game).map((o) => o.depth).toList();
      expect(depths, isNotEmpty);
      expect(depths.every((d) => d < 1.0), isTrue,
          reason: 'se congela ANTES de llegar al corredor');

      await _pumpFor(tester, 1.5);

      expect(game.timeScale, 0, reason: 'sigue esperando el gesto');
      expect(_tutorialObstacles(game).map((o) => o.depth), depths,
          reason: 'con el mundo congelado nada se acerca');
      expect(game.tutorialStepIndex, 0);
      expect(_hint(game).coachOpacity, 1,
          reason: 'el dedo y el rótulo se muestran mientras se espera');
    });

    testWidgets('el gesto correcto reanuda el mundo y el paso se celebra',
        (tester) async {
      final game = await startGame(tester, showTutorial: true);
      await _waitForFreeze(tester, game);

      game.onSwipeLeft();
      await tester.pump(const Duration(milliseconds: 16));
      expect(game.timeScale, 1, reason: 'se reanuda en el siguiente frame');

      await _pumpUntil(tester, () => _sawPopup(game, 'tutorial_nice'),
          reason: 'debe celebrarse el acierto');
      await _pumpUntil(tester, () => game.tutorialStepIndex == 1,
          reason: 'y pasar al siguiente paso');
    });

    testWidgets('un gesto equivocado no suelta la pausa y la flecha se gira',
        (tester) async {
      final game = await startGame(tester, showTutorial: true);
      await _waitForFreeze(tester, game);
      expect(_hint(game).direction, HintDirection.left);

      game.onSwipeRight(); // al muro de la derecha
      await _pumpFor(tester, 0.3);
      expect(game.timeScale, 0, reason: 'contra el muro no se reanuda');
      expect(_hint(game).direction, HintDirection.left);

      game.onSwipeLeft(); // vuelve al centro: aún no es el hueco
      await _pumpFor(tester, 0.3);
      expect(game.timeScale, 0);

      game.onSwipeLeft(); // ahora sí, el hueco
      await tester.pump(const Duration(milliseconds: 16));
      expect(game.timeScale, 1);
    });

    testWidgets(
        'con el mundo congelado el corredor sigue vivo y termina su salto '
        '(nunca se queda atascado)', (tester) async {
      final game = await startGame(tester, showTutorial: true);
      await _waitForFreeze(tester, game);
      final ground = game.playerY;

      game.onSwipeUp(); // no es lo que pide el paso de carril
      await _pumpFor(tester, 0.3);
      expect(game.timeScale, 0, reason: 'saltar no cumple el paso de carril');
      expect(game.playerY, lessThan(ground - 40),
          reason: 'el salto avanza en tiempo real aunque el mundo esté quieto');

      await _pumpFor(tester, 0.5);
      expect(game.playerY, closeTo(ground, 0.01),
          reason: 'aterriza: si se congelara con el mundo quedaría colgado');

      expect(game.onSwipeLeft(), isTrue);
      await tester.pump(const Duration(milliseconds: 16));
      expect(game.timeScale, 1);
      expect(game.jumpCount, 1);
    });

    testWidgets('quien ya sabe jugar no ve la pausa ni el entrenador',
        (tester) async {
      final game = await startGame(tester, showTutorial: true);
      await _pumpUntil(tester, () => _tutorialObstacles(game).isNotEmpty,
          reason: 'el primer paso debe lanzarse');

      game.onSwipeLeft(); // anticipa el gesto antes de que el mundo frene
      var minScale = 1.0;
      var maxCoach = 0.0;
      await _pumpUntil(tester, () {
        minScale = minScale < game.timeScale ? minScale : game.timeScale;
        final hint = _hintOrNull(game);
        if (hint != null && hint.coachOpacity > maxCoach) {
          maxCoach = hint.coachOpacity;
        }
        return game.tutorialStepIndex == 1;
      }, reason: 'el paso se supera sin pausa');

      expect(minScale, 1, reason: 'el mundo no frena si ya se cumple el paso');
      expect(maxCoach, 0, reason: 'el entrenador de gesto no llega a salir');
    });

    testWidgets('saltar en la pausa libra los bloques EN EL AIRE',
        (tester) async {
      final game = await startGame(tester, showTutorial: true);
      await _clearStep(tester, game, game.onSwipeLeft);
      await _clearStep(tester, game, game.onSwipeRight);
      expect(TutorialStep.sequence[game.tutorialStepIndex].action,
          TutorialAction.jump);

      await _waitForFreeze(tester, game);
      expect(_hint(game).direction, HintDirection.up);
      game.onSwipeUp();

      final airborne = game.playerBaseY - PlayerComponent.bodyHeight - 40;
      await _pumpUntil(tester, () {
        final obstacles = _tutorialObstacles(game);
        if (obstacles.isEmpty || !obstacles.every((o) => o.evaded)) {
          return false;
        }
        expect(game.playerY, lessThan(airborne),
            reason: 'los bloques cruzan con el corredor bien arriba');
        return true;
      }, reason: 'los bloques deben cruzar al corredor');
    });

    testWidgets(
        'agacharse en la pausa pasa bajo las barreras agachado, y al final '
        'vuelve la carrera normal', (tester) async {
      final game = await startGame(tester, showTutorial: true);
      await _clearStep(tester, game, game.onSwipeLeft);
      await _clearStep(tester, game, game.onSwipeRight);
      await _clearStep(tester, game, game.onSwipeUp);
      expect(TutorialStep.sequence[game.tutorialStepIndex].action,
          TutorialAction.duck);

      await _waitForFreeze(tester, game);
      expect(_hint(game).direction, HintDirection.down);
      game.onSwipeDown();

      final ducked = game.playerBaseY - PlayerComponent.slideBodyHeight;
      await _pumpUntil(tester, () {
        final obstacles = _tutorialObstacles(game);
        if (obstacles.isEmpty || !obstacles.every((o) => o.evaded)) {
          return false;
        }
        expect(game.playerY, closeTo(ducked, 0.01),
            reason: 'las barreras cruzan con el corredor agachado');
        return true;
      }, reason: 'las barreras deben cruzar al corredor');

      await _pumpUntil(tester, () => _sawPopup(game, 'tutorial_done'),
          reason: 'el último paso anuncia que empieza la carrera');
      await _pumpUntil(tester, () => !game.tutorialActive,
          reason: 'el tutorial termina');
      expect(game.timeScale, 1);
    });

    testWidgets('reiniciar en plena pausa no deja el mundo congelado',
        (tester) async {
      final game = await startGame(tester, showTutorial: true);
      await _waitForFreeze(tester, game);

      game.restart();
      await tester.pump(const Duration(milliseconds: 16));

      expect(game.timeScale, 1);
      expect(game.tutorialStepIndex, 0);
      expect(game.tutorialActive, isTrue, reason: 'el tutorial vuelve a empezar');
    });
  });

  group('Ayuda visual', () {
    test('cada gesto tiene su rótulo traducido en todos los idiomas', () {
      for (final direction in HintDirection.values) {
        final key = TutorialHintComponent.labelKeyFor(direction);
        for (final lang in kSupportedLanguages) {
          expect(L10n.lookupOrNull(key, lang), isNotNull,
              reason: 'falta "$key" en "$lang"');
        }
      }
    });

    testWidgets('dibuja las 4 ayudas sin crear Paint nuevos en cada frame',
        (tester) async {
      final game = await startGame(tester, showTutorial: true);
      await _waitForFreeze(tester, game);
      final hint = _hint(game);

      // Varios ciclos completos de cada ayuda con el entrenador visible: cada
      // fase (apoyar, arrastrar, levantar, descanso) usa unos Paint u otros,
      // pero siempre de entre los mismos objetos.
      final seen = Set<Paint>.identity();
      var uses = 0;
      for (final direction in HintDirection.values) {
        hint.sync(direction: direction, satisfied: false, worldScale: 0);
        for (var frame = 0; frame < 30; frame++) {
          hint.update(0.1);
          final canvas = _RecordingCanvas();
          hint.render(canvas);
          expect(canvas.paints, isNotEmpty, reason: '$direction no pintó');
          seen.addAll(canvas.paints);
          uses += canvas.paints.length;
        }
      }

      expect(uses, greaterThan(500), reason: 'se dibujó poco para medir nada');
      expect(seen.length, lessThan(25),
          reason: 'se usaron $uses Paint pero ${seen.length} objetos distintos: '
              'sin reutilización habría uno nuevo por uso');
    });
  });
}

// ── Utilidades ───────────────────────────────────────────────────────────────

/// Avanza frames de 16 ms hasta que [done] se cumpla; falla tras [maxSeconds].
Future<void> _pumpUntil(
  WidgetTester tester,
  bool Function() done, {
  required String reason,
  double maxSeconds = 8,
}) async {
  final frames = (maxSeconds * 1000 / 16).ceil();
  for (var i = 0; i < frames; i++) {
    if (done()) return;
    await tester.pump(const Duration(milliseconds: 16));
  }
  fail('No ocurrió en ${maxSeconds}s: $reason');
}

Future<void> _pumpFor(WidgetTester tester, double seconds) async {
  final frames = (seconds * 1000 / 16).ceil();
  for (var i = 0; i < frames; i++) {
    await tester.pump(const Duration(milliseconds: 16));
  }
}

Future<void> _waitForFreeze(WidgetTester tester, BrixRunGame game) async {
  await _pumpUntil(tester, () => game.timeScale == 0,
      reason: 'el mundo debía congelarse esperando el gesto');
  // Deja terminar el fundido de entrada del entrenador de gesto.
  await _pumpFor(tester, 0.3);
}

/// Espera la pausa del paso en curso, hace [gesture] y espera al siguiente.
Future<void> _clearStep(
  WidgetTester tester,
  BrixRunGame game,
  void Function() gesture,
) async {
  final step = game.tutorialStepIndex;
  await _waitForFreeze(tester, game);
  gesture();
  await _pumpUntil(tester, () => game.tutorialStepIndex > step,
      reason: 'el paso $step debía superarse');
}

List<ObstacleComponent> _tutorialObstacles(BrixRunGame game) =>
    game.activeObstacles.where((o) => o.tutorial).toList();

TutorialHintComponent? _hintOrNull(BrixRunGame game) =>
    game.children.whereType<TutorialHintComponent>().firstOrNull;

TutorialHintComponent _hint(BrixRunGame game) => _hintOrNull(game)!;

bool _sawPopup(BrixRunGame game, String key) => game.children
    .whereType<ScorePopupComponent>()
    .any((p) => p.text == L10n.t(key));

/// Lienzo que anota los `Paint` que recibe (ver paint_reuse_test.dart).
class _RecordingCanvas implements Canvas {
  final List<Paint> paints = [];

  @override
  dynamic noSuchMethod(Invocation invocation) {
    for (final arg in invocation.positionalArguments) {
      if (arg is Paint) paints.add(arg);
    }
    return null;
  }
}
