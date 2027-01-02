import 'dart:math';

/// Movimiento que exige un obstáculo de la carrera o un ataque del jefe.
enum ObstacleMove {
  right([0, 1]),
  left([1, 2]),
  jump([0, 1, 2]),
  duck([0, 1, 2]);

  const ObstacleMove(this.blockedLanes);

  /// Carriles que ocupa. Los laterales dejan libre solo el carril del extremo
  /// hacia el que hay que moverse; saltar y agacharse cubren toda la pista,
  /// para que no baste con cambiar de carril.
  final List<int> blockedLanes;
}

/// Reparte [count] obstáculos a partes iguales entre los cuatro movimientos, en
/// orden aleatorio. Si [count] no es divisible por 4 se quitan los sobrantes:
/// nunca se añaden.
List<ObstacleMove> balancedMoves(int count, Random rng) => [
      for (var i = 0; i < count ~/ ObstacleMove.values.length; i++)
        ...ObstacleMove.values,
    ]..shuffle(rng);
