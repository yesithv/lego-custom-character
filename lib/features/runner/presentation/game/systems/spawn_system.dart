part of '../brix_run_game.dart';

/// Fábrica de spawnables del juego (obstáculos, monedas, power-ups y
/// escenografía), extraída de [BrixRunGame]. La **cadencia** (cuándo generar)
/// sigue en el bucle `update` del juego; este sistema encapsula el **qué** se
/// genera y cómo. Vive en un `part` de la misma librería, así que usa el RNG y
/// el estado del juego a través de [g].
class SpawnSystem {
  final BrixRunGame g;
  SpawnSystem(this.g);

  /// Obstáculos de la carrera en curso, en orden de aparición, y la distancia
  /// (px) a la que nace cada uno. `null` hasta que empieza la carrera normal.
  List<ObstacleMove>? _moves;
  List<double> _spawnPoints = const [];
  int _nextObstacle = 0;

  /// Genera los obstáculos cuyo punto de la pista ya se alcanzó. Van por
  /// distancia y no por tiempo para que siempre salga el plan completo antes
  /// del jefe: el turbo recorre la pista en menos tiempo y dejaría el reparto
  /// a medias.
  void advanceObstacles() {
    final moves = _moves ??= _planObstacles();
    while (_nextObstacle < moves.length &&
        g._distanceTraveled >= _spawnPoints[_nextObstacle]) {
      _obstacle(moves[_nextObstacle]);
      _nextObstacle++;
    }
  }

  /// Olvida el plan: la próxima carrera vuelve a barajar.
  void resetObstacles() {
    _moves = null;
    _spawnPoints = const [];
    _nextObstacle = 0;
  }

  /// Recorre por adelantado lo que queda de pista con la cadencia del juego
  /// para saber cuántos obstáculos le tocan, y los reparte a partes iguales.
  List<ObstacleMove> _planObstacles() {
    const dt = 1 / 60;
    final finish = g.bossTriggerMeters * 100.0;
    final points = <double>[];
    var distance = g._distanceTraveled;
    var speed = g.speed;
    var speedTimer = g._speedTimer;
    var timer = 0.0;
    while ((distance += speed * dt) < finish) {
      speedTimer += dt;
      if (speedTimer >= BrixRunGame._speedRampInterval) {
        speed = BrixRunGame._rampedSpeed(speed);
        speedTimer = 0;
      }
      timer += dt;
      final zone = BrixRunGame._zoneAt((distance / 100).floor());
      if (timer >= _obstacleInterval(speed, zone)) {
        points.add(distance);
        timer = 0;
      }
    }
    _spawnPoints = points;
    return balancedMoves(points.length, g._rng);
  }

  /// Segundos entre obstáculos. En `caos` salen un 20 % más seguidos: es la
  /// misma cantidad que daba de media el antiguo 20 % de probabilidad de un
  /// segundo obstáculo simultáneo, que no cabe con obstáculos que cruzan la
  /// pista.
  static double _obstacleInterval(double speed, RunnerZone zone) {
    final interval =
        (2.2 - (speed + BrixRunGame._zoneBonus(zone)) / 900).clamp(0.65, 2.2);
    return zone == RunnerZone.caos ? interval / 1.2 : interval;
  }

  void _obstacle(ObstacleMove move) {
    final type = switch (move) {
      ObstacleMove.right || ObstacleMove.left => ObstacleType.wall,
      ObstacleMove.jump =>
        g._rng.nextBool() ? ObstacleType.block : ObstacleType.spike,
      ObstacleMove.duck => ObstacleType.overhead,
    };
    g.add(ObstacleComponent.forMove(move, type: type));
  }

  void coin() {
    g.add(CoinComponent(lane: g._rng.nextInt(3)));
  }

  void powerup() {
    final type = PowerupType.values[g._rng.nextInt(PowerupType.values.length)];
    g.add(PowerupComponent(lane: g._rng.nextInt(3), type: type));
  }

  void scenery({double startDepth = 0.0}) {
    g.add(SceneryComponent(
      side: g._rng.nextBool() ? -1 : 1,
      variant: g._rng.nextInt(3),
      lateral: 2.0 + g._rng.nextDouble() * 1.1,
      startDepth: startDepth,
    ));
  }

  // Pre-populate both sides of the track so the world isn't empty on start.
  void seedScenery() {
    for (double d = 0.12; d <= 1.0; d += 0.16) {
      scenery(startDepth: d);
      if (g._rng.nextDouble() < 0.6) {
        scenery(startDepth: (d + 0.08).clamp(0.0, 1.0));
      }
    }
  }
}
