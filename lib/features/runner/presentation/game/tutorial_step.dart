/// Reglas del tutorial guiado de controles: qué exige cada paso y a qué ritmo
/// corre el mundo mientras se espera el gesto del jugador.
///
/// **Por qué vive aparte y sin Flame:** igual que `SwipeDetector`, es lógica de
/// verdad (cuándo se cumple un paso, hacia dónde hay que deslizar, cómo frena
/// el mundo) con casos límite que conviene fijar con tests unitarios sin montar
/// el motor. `TutorialDirector` la usa para dirigir la secuencia y
/// `TutorialHintComponent` solo dibuja lo que el director le dice.
library;

import 'dart:math';

/// Dirección del gesto que enseña una ayuda del tutorial.
enum HintDirection { left, right, up, down }

/// Acción que exige un paso del tutorial.
enum TutorialAction { changeLane, jump, duck }

/// Un paso del tutorial: la acción que pide y cómo saber si se cumple.
class TutorialStep {
  final TutorialAction action;

  /// Carril libre al que hay que llegar. Solo en [TutorialAction.changeLane].
  final int? targetLane;

  const TutorialStep.lane(int lane)
      : action = TutorialAction.changeLane,
        targetLane = lane;

  const TutorialStep.jump()
      : action = TutorialAction.jump,
        targetLane = null;

  const TutorialStep.duck()
      : action = TutorialAction.duck,
        targetLane = null;

  /// La secuencia completa: hueco a la izquierda, hueco en el centro, saltar y
  /// agacharse. El corredor empieza en el carril central, así que cada uno de
  /// los dos primeros pasos pide exactamente un cambio de carril.
  static const List<TutorialStep> sequence = [
    TutorialStep.lane(0),
    TutorialStep.lane(1),
    TutorialStep.jump(),
    TutorialStep.duck(),
  ];

  /// Si el corredor, en el estado dado, ya está haciendo lo que pide el paso.
  bool isSatisfiedBy({
    required int lane,
    required bool jumping,
    required bool sliding,
  }) =>
      switch (action) {
        TutorialAction.changeLane => lane == targetLane,
        TutorialAction.jump => jumping,
        TutorialAction.duck => sliding,
      };

  /// Gesto que hay que hacer AHORA desde [lane].
  ///
  /// En los pasos de carril apunta siempre hacia el hueco: si el jugador se
  /// pasó de largo, la flecha se da la vuelta en vez de seguir pidiendo un
  /// movimiento que lo llevaría contra el muro. Estando ya en el hueco el valor
  /// es irrelevante (la ayuda se oculta al cumplirse el paso).
  HintDirection directionFrom(int lane) => switch (action) {
        TutorialAction.changeLane =>
          lane > targetLane! ? HintDirection.left : HintDirection.right,
        TutorialAction.jump => HintDirection.up,
        TutorialAction.duck => HintDirection.down,
      };
}

/// Ritmo del mundo durante el tutorial: la **pausa enseñable**.
///
/// Antes los obstáculos del tutorial atravesaban al corredor sin consecuencia
/// hiciera lo que hiciera, así que un niño que no entendía la flecha aprendía
/// que no hacía falta hacer nada. Ahora, si el jugador no está cumpliendo el
/// paso cuando el obstáculo se acerca, el mundo frena hasta quedar congelado a
/// [freezeAt] segundos del impacto y espera ahí el gesto. En cuanto se cumple,
/// el ritmo vuelve a 1 de golpe y el obstáculo llega con el salto o el
/// agachado ya en marcha.
///
/// Los tiempos se miden "a velocidad normal" (profundidad restante entre la
/// tasa de avance sin escalar), así que no dependen de la velocidad del mundo.
abstract final class TutorialPacing {
  /// Tiempo hasta el impacto al que el mundo empieza a frenar.
  static const double slowFrom = 0.55;

  /// Tiempo hasta el impacto al que el mundo queda congelado.
  ///
  /// Escogido para que, al reanudar, el obstáculo cruce en el mejor momento de
  /// cada acción: el salto libra entre el 10 % y el 90 % de sus 0.62 s, así que
  /// a 0.30 s pasa justo por debajo del punto más alto; el agachado dura 0.5 s
  /// y pasa a mitad; el cambio de carril cuenta en el acto.
  static const double freezeAt = 0.30;

  /// Escala de tiempo del mundo (1 normal – 0 congelado) con el obstáculo a
  /// [timeToImpact] segundos y el paso [satisfied] o no.
  ///
  /// La frenada es de **deceleración constante**: la velocidad es la raíz de la
  /// fracción de tramo que queda (v² ∝ distancia). Así llega a 0 en un tiempo
  /// finito, `2 · (slowFrom − freezeAt)` ≈ 0.5 s, en vez de arrastrarse
  /// asintóticamente como haría una frenada proporcional a la distancia.
  static double timeScale({
    required double timeToImpact,
    required bool satisfied,
  }) {
    if (satisfied || timeToImpact >= slowFrom) return 1.0;
    if (timeToImpact <= freezeAt) return 0.0;
    return sqrt((timeToImpact - freezeAt) / (slowFrom - freezeAt));
  }
}
