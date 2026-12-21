import 'dart:math' as math;

import 'package:flutter/animation.dart';

// Física del giro de la ruleta diaria, sin widgets de por medio para poder
// probarla con precisión: cómo frena, dónde se detiene, cuándo suena cada
// «clac» de la lengüeta y cómo se apaga la música al frenar.

/// Curva de frenado: la rueda **sale disparada y frena poco a poco** hasta
/// detenerse, como una rueda real con rozamiento.
///
/// Posición `1 - (1 - t)^p` y velocidad relativa `(1 - t)^(p - 1)`: máxima en
/// el impulso inicial y exactamente 0 al final, sin frenazo seco ni rebote.
/// Con p = 3 la segunda mitad del tiempo recorre solo 1/8 del camino: los
/// últimos segmentos pasan despacio, uno a uno, que es donde está el suspense.
class RouletteDecelerationCurve extends Curve {
  const RouletteDecelerationCurve({this.power = 3}) : assert(power > 1);

  final double power;

  @override
  double transformInternal(double t) => 1 - math.pow(1 - t, power).toDouble();

  /// Velocidad en [t] relativa a la del impulso: 1 al soltarla, 0 parada.
  double relativeSpeedAt(double t) =>
      math.pow(1 - t.clamp(0.0, 1.0), power - 1).toDouble();
}

/// Geometría de la rueda: [segmentCount] segmentos iguales y el puntero fijo
/// arriba. El segmento `i` se pinta empezando en `i * segmentAngle` desde las
/// 12 en punto, en sentido horario; la rueda gira en sentido horario
/// (ángulo creciente).
class RouletteGeometry {
  const RouletteGeometry({required this.segmentCount, this.fullTurns = 7})
      : assert(segmentCount > 0),
        assert(fullTurns >= 0);

  final int segmentCount;

  /// Vueltas completas que da antes de ir a por el premio.
  final int fullTurns;

  double get segmentAngle => 2 * math.pi / segmentCount;

  /// Ángulo final para que el **centro** del segmento [index] quede bajo el
  /// puntero, tras [fullTurns] vueltas completas.
  double targetAngleFor(int index) =>
      fullTurns * 2 * math.pi - (index + 0.5) * segmentAngle;

  /// Segmento que queda bajo el puntero con la rueda girada [angle] radianes.
  int segmentUnderPointer(double angle) {
    final normalized = (-angle) % (2 * math.pi);
    return (normalized / segmentAngle).floor() % segmentCount;
  }
}

/// Decide cuándo suena el «clac» de la lengüeta: cada vez que una separación
/// entre segmentos pasa por debajo del puntero.
///
/// Así el sonido sale de la propia rueda: rápido al lanzarla y cada vez más
/// espaciado según frena, hasta el último clac antes de pararse. Si la rueda
/// va tan rápida que cruza varias separaciones en un frame, o dos clacs
/// quedarían más juntos que [minInterval], suena uno solo: una carraca real
/// también se emborrona a esa velocidad, y no se satura el audio.
class RouletteTickTracker {
  RouletteTickTracker({
    required this.segmentAngle,
    this.minInterval = const Duration(milliseconds: 45),
  }) : assert(segmentAngle > 0);

  final double segmentAngle;
  final Duration minInterval;

  int _lastBoundary = 0;
  Duration? _lastTickAt;

  /// Coloca la rueda en [angle] sin hacer sonar nada (inicio de un giro).
  void reset([double angle = 0]) {
    _lastBoundary = _boundaryAt(angle);
    _lastTickAt = null;
  }

  /// Avanza la rueda hasta [angle] en el instante [elapsed] del giro.
  /// Devuelve `true` si en este paso debe sonar un clac.
  bool update(double angle, Duration elapsed) {
    final boundary = _boundaryAt(angle);
    if (boundary == _lastBoundary) return false;
    _lastBoundary = boundary;
    final last = _lastTickAt;
    if (last != null && elapsed - last < minInterval) return false;
    _lastTickAt = elapsed;
    return true;
  }

  int _boundaryAt(double angle) => (angle / segmentAngle).floor();
}

/// Volumen relativo mínimo de la música de giro, con la rueda casi parada.
const double rouletteMusicMinVolume = 0.35;

/// Volumen relativo (0..1) de la música de giro según la velocidad relativa
/// de la rueda (ver [RouletteDecelerationCurve.relativeSpeedAt]).
///
/// Plena al lanzarla y se va apagando al frenar, para dejar oír los últimos
/// clacs, pero sin llegar al silencio ([rouletteMusicMinVolume]): el corte lo
/// pone la fanfarria del premio. Va en pasos de 5 % para que la página solo
/// toque el volumen del reproductor unas pocas veces por giro, no en cada
/// frame.
double rouletteMusicVolume(double relativeSpeed) {
  final speed = relativeSpeed.clamp(0.0, 1.0);
  final volume = rouletteMusicMinVolume +
      (1 - rouletteMusicMinVolume) * math.sqrt(speed);
  return (volume * 20).round() / 20;
}
