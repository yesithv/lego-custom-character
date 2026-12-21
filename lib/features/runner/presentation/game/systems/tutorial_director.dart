part of '../brix_run_game.dart';

/// Dirige el tutorial guiado (un paso por control, ver [TutorialStep.sequence]),
/// extraído de [BrixRunGame]. Colaborador real en un `part` de la misma
/// librería: el estado del tutorial sigue en el juego y se accede por [g].
///
/// Cada paso se juega en tres tiempos:
/// 1. **Aproximación** — los obstáculos del paso nacen en el horizonte y la
///    ayuda junto al corredor anticipa el movimiento.
/// 2. **Pausa enseñable** — si al acercarse el obstáculo el jugador aún no hace
///    lo que pide el paso, el mundo frena hasta congelarse ([TutorialPacing]) y
///    aparece el entrenador de gesto (dedo + rótulo). Se espera lo que haga
///    falta: el corredor sigue respondiendo porque vive en tiempo real.
/// 3. **Superado** — con el gesto hecho el mundo se reanuda, el obstáculo cruza
///    mientras el corredor salta/se agacha/ya está en el hueco, y se celebra.
class TutorialDirector {
  final BrixRunGame g;
  TutorialDirector(this.g);

  TutorialStep get _step => TutorialStep.sequence[g._tutorialStep];

  /// Decide el ritmo del mundo para este frame y pone al día la ayuda visual.
  ///
  /// Se llama al principio de cada frame, antes de simular, así que ve el
  /// estado que dejó la entrada del jugador entre frames: un gesto correcto
  /// reanuda el mundo en el mismo frame en que se procesa.
  double beginFrame() {
    if (!g._tutorialStepSpawned || g._tutorialStepCleared) return 1.0;

    final step = _step;
    final lane = g._player.currentLane;
    final satisfied = step.isSatisfiedBy(
      lane: lane,
      jumping: g._player.isJumping,
      sliding: g._player.isSliding,
    );
    final scale = TutorialPacing.timeScale(
      timeToImpact: _timeToImpact(),
      satisfied: satisfied,
    );
    g._tutorialHint?.sync(
      direction: step.directionFrom(lane),
      satisfied: satisfied,
      worldScale: scale,
    );
    return scale;
  }

  /// Segundos, a velocidad normal, que faltan para que el obstáculo más
  /// adelantado del paso llegue al corredor. Infinito si no queda ninguno por
  /// llegar (aún no montados o ya resueltos).
  double _timeToImpact() {
    var lead = -1.0;
    for (final o in g._tutorialObstacles) {
      if (o.evaded || !o.isMounted) continue;
      if (o.depth > lead) lead = o.depth;
    }
    final rate = g.depthRate;
    if (lead < 0 || rate <= 0) return double.infinity;
    return (BrixRunGame._collisionDepth - lead) / rate;
  }

  /// Conduce la secuencia: lanza cada paso, lo celebra cuando sus obstáculos
  /// cruzan al corredor y pasa al siguiente cuando salen de escena.
  void advance(double dt) {
    if (!g._tutorialStepSpawned) {
      // Cuenta atrás antes de lanzar el paso actual (más larga la primera vez).
      g._tutorialGap += dt;
      final delay = g._tutorialStep == 0
          ? BrixRunGame._tutorialStartDelay
          : BrixRunGame._tutorialStepGap;
      if (g._tutorialGap >= delay) {
        g._tutorialGap = 0;
        _spawnStep(_step);
        g._tutorialStepSpawned = true;
      }
      return;
    }

    // Los obstáculos cruzaron el plano del corredor. Con la pausa enseñable eso
    // solo ocurre mientras el paso se cumple, así que es un acierto seguro.
    final obstacles = g._tutorialObstacles;
    if (!g._tutorialStepCleared &&
        obstacles.any((o) => o.evaded) &&
        obstacles.every((o) => o.evaded || !o.isMounted)) {
      g._tutorialStepCleared = true;
      g._tutorialHint?.removeFromParent();
      g._tutorialHint = null;
      _celebrate();
    }

    if (obstacles.every((o) => !o.isMounted)) {
      g._tutorialHint?.removeFromParent();
      g._tutorialHint = null;
      obstacles.clear();
      g._tutorialStepSpawned = false;
      g._tutorialStepCleared = false;
      g._tutorialStep++;
      if (g._tutorialStep >= TutorialStep.sequence.length) {
        g._tutorialActive = false; // se reanuda la carrera normal
      }
    }
  }

  /// Lanza los obstáculos y la ayuda de un paso. Cada paso **obliga** a su
  /// acción:
  /// - Carril: muros en los otros dos carriles → hay que ir al hueco.
  /// - Saltar: bloques de suelo en los 3 carriles (no se pasan agachado).
  /// - Agacharse: barreras colgantes en los 3 carriles (no se saltan).
  void _spawnStep(TutorialStep step) {
    switch (step.action) {
      case TutorialAction.changeLane:
        for (var lane = 0; lane < 3; lane++) {
          if (lane == step.targetLane) continue;
          // Un "muro" (bloque + colgante en el mismo carril) ni se salta ni se
          // pasa agachado: solo se esquiva cambiando de carril.
          _addObstacle(lane, ObstacleType.block);
          _addObstacle(lane, ObstacleType.overhead);
        }
      case TutorialAction.jump:
        for (var lane = 0; lane < 3; lane++) {
          _addObstacle(lane, ObstacleType.block);
        }
      case TutorialAction.duck:
        for (var lane = 0; lane < 3; lane++) {
          _addObstacle(lane, ObstacleType.overhead);
        }
    }

    g._tutorialHint = TutorialHintComponent(
      direction: step.directionFrom(g._player.currentLane),
    );
    g.add(g._tutorialHint!);
  }

  void _addObstacle(int lane, ObstacleType type) {
    final obs = ObstacleComponent(lane: lane, type: type, tutorial: true);
    g._tutorialObstacles.add(obs);
    g.add(obs);
  }

  /// Refuerzo positivo al superar un paso: rótulo grande y sonido. El último
  /// paso anuncia además que empieza la carrera de verdad (desde ahí los
  /// obstáculos ya golpean).
  void _celebrate() {
    final last = g._tutorialStep == TutorialStep.sequence.length - 1;
    AudioService.instance.playTutorialSuccess();
    g.add(ScorePopupComponent(
      L10n.t(last ? 'tutorial_done' : 'tutorial_nice'),
      spawnPosition: Vector2(g.playerX, g.playerY - 44),
      color: const Color(0xFF69F0AE),
      fontSize: 26,
    ));
  }

  void reset() {
    g._tutorialActive = g.showTutorial;
    g._tutorialStep = 0;
    g._tutorialStepSpawned = false;
    g._tutorialStepCleared = false;
    g._tutorialGap = 0;
    g._tutorialObstacles.clear();
    g._tutorialHint?.removeFromParent();
    g._tutorialHint = null;
  }
}
