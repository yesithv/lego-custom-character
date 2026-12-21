import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:run_for_win/features/economy/presentation/animation/roulette_spin.dart';

/// Simula un giro completo a 60 fps con la física real de la ruleta y devuelve
/// los instantes (ms) en que suena cada clac.
List<int> _simulateTicks({
  required RouletteGeometry geometry,
  required int targetSegment,
  int durationMs = 5200,
}) {
  const curve = RouletteDecelerationCurve();
  final target = geometry.targetAngleFor(targetSegment);
  final ticks = RouletteTickTracker(segmentAngle: geometry.segmentAngle)
    ..reset();
  final at = <int>[];
  for (var ms = 0; ms <= durationMs; ms += 16) {
    final t = min(1.0, ms / durationMs);
    if (ticks.update(curve.transform(t) * target, Duration(milliseconds: ms))) {
      at.add(ms);
    }
  }
  return at;
}

void main() {
  const geometry = RouletteGeometry(segmentCount: 8);

  group('Curva de frenado', () {
    const curve = RouletteDecelerationCurve();

    test('arranca en el impulso máximo y se detiene del todo', () {
      expect(curve.transform(0), 0);
      expect(curve.transform(1), 1);
      expect(curve.relativeSpeedAt(0), 1);
      expect(curve.relativeSpeedAt(1), 0);
    });

    test('la velocidad solo baja: nunca vuelve a acelerar', () {
      var previous = double.infinity;
      for (var i = 0; i <= 100; i++) {
        final speed = curve.relativeSpeedAt(i / 100);
        expect(speed, lessThanOrEqualTo(previous), reason: 't=${i / 100}');
        previous = speed;
      }
    });

    test('la rueda avanza siempre hacia delante, sin rebote al final', () {
      var previous = -1.0;
      for (var i = 0; i <= 100; i++) {
        final position = curve.transform(i / 100);
        expect(position, greaterThanOrEqualTo(previous));
        expect(position, inInclusiveRange(0, 1));
        previous = position;
      }
    });

    test('la segunda mitad del tiempo recorre poco camino (suspense)', () {
      // Con frenado progresivo, a mitad de tiempo ya se ha hecho casi todo el
      // recorrido: los últimos segmentos pasan despacio, uno a uno.
      expect(1 - curve.transform(0.5), lessThanOrEqualTo(1 / 8));
    });

    test('la curva antigua (acelerar y frenar) no era un frenado', () {
      // Regresión: easeInOutCubic empezaba parada; la nueva sale disparada.
      expect(curve.relativeSpeedAt(0.05), greaterThan(0.8));
    });
  });

  group('Geometría: la rueda se detiene en el premio', () {
    test('el puntero señala el segmento pedido, para todos los segmentos', () {
      for (var i = 0; i < geometry.segmentCount; i++) {
        expect(geometry.segmentUnderPointer(geometry.targetAngleFor(i)), i,
            reason: 'segmento $i');
      }
    });

    test('se para en el CENTRO del segmento, no en una separación', () {
      final half = geometry.segmentAngle / 2;
      for (var i = 0; i < geometry.segmentCount; i++) {
        final target = geometry.targetAngleFor(i);
        // Un pelo antes o después del centro sigue siendo el mismo premio.
        expect(geometry.segmentUnderPointer(target - half * 0.9), i);
        expect(geometry.segmentUnderPointer(target + half * 0.9), i);
      }
    });

    test('da todas las vueltas completas antes de llegar al premio', () {
      for (var i = 0; i < geometry.segmentCount; i++) {
        final target = geometry.targetAngleFor(i);
        expect(target, greaterThan((geometry.fullTurns - 1) * 2 * pi));
        expect(target, lessThan(geometry.fullTurns * 2 * pi));
      }
    });
  });

  group('Clacs de la lengüeta', () {
    final segment = geometry.segmentAngle;

    test('suena un clac por cada separación que pasa por el puntero', () {
      final ticks = RouletteTickTracker(segmentAngle: segment)..reset();
      var count = 0;
      // Avance lento: medio segmento cada 100 ms, hasta 3.5 segmentos.
      for (var step = 1; step <= 7; step++) {
        if (ticks.update(step * segment / 2,
            Duration(milliseconds: step * 100))) {
          count++;
        }
      }
      expect(count, 3);
    });

    test('dentro de un mismo segmento no suena nada', () {
      final ticks = RouletteTickTracker(segmentAngle: segment)
        ..reset(segment * 0.1);
      expect(ticks.update(segment * 0.5, const Duration(milliseconds: 100)),
          isFalse);
      expect(ticks.update(segment * 0.9, const Duration(milliseconds: 200)),
          isFalse);
    });

    test('varias separaciones en un solo frame dan un solo clac', () {
      final ticks = RouletteTickTracker(segmentAngle: segment)..reset();
      expect(ticks.update(segment * 3.5, const Duration(milliseconds: 16)),
          isTrue);
      expect(ticks.update(segment * 3.6, const Duration(milliseconds: 32)),
          isFalse);
    });

    test('dos clacs más juntos que el mínimo se funden en uno', () {
      final ticks = RouletteTickTracker(
        segmentAngle: segment,
        minInterval: const Duration(milliseconds: 45),
      )..reset();
      expect(ticks.update(segment * 1.1, const Duration(milliseconds: 100)),
          isTrue);
      expect(ticks.update(segment * 2.1, const Duration(milliseconds: 120)),
          isFalse, reason: 'solo 20 ms después del anterior');
      expect(ticks.update(segment * 3.1, const Duration(milliseconds: 170)),
          isTrue, reason: '70 ms después del último que sonó');
    });

    test('reiniciar coloca la rueda sin hacer sonar nada', () {
      final ticks = RouletteTickTracker(segmentAngle: segment)
        ..reset(segment * 5.5);
      expect(ticks.update(segment * 5.7, Duration.zero), isFalse);
    });

    test('en un giro completo los clacs se van espaciando hasta parar', () {
      final at = _simulateTicks(geometry: geometry, targetSegment: 4);
      expect(at.length, greaterThan(20), reason: 'debe sonar a carraca');

      final gaps = [for (var i = 1; i < at.length; i++) at[i] - at[i - 1]];
      // Ningún par de clacs por debajo del mínimo (no satura el audio)…
      expect(gaps.every((g) => g >= 45), isTrue);
      // …y la rueda frena: los últimos clacs mucho más espaciados que los
      // primeros, que es justo el efecto de «ir disminuyendo la velocidad».
      final firstGaps = gaps.take(5).reduce((a, b) => a + b) / 5;
      final lastGaps = gaps.skip(gaps.length - 3).reduce((a, b) => a + b) / 3;
      expect(lastGaps, greaterThan(firstGaps * 4));
      // El último clac llega antes de pararse: se detiene dentro del premio.
      expect(at.last, lessThan(5200));
    });
  });

  group('Música de giro', () {
    test('plena al lanzar la rueda y al mínimo cuando está casi parada', () {
      expect(rouletteMusicVolume(1), 1);
      expect(rouletteMusicVolume(0), rouletteMusicMinVolume);
    });

    test('se va apagando a medida que la rueda frena', () {
      const curve = RouletteDecelerationCurve();
      var previous = double.infinity;
      for (var i = 0; i <= 100; i++) {
        final volume = rouletteMusicVolume(curve.relativeSpeedAt(i / 100));
        expect(volume, lessThanOrEqualTo(previous));
        previous = volume;
      }
    });

    test('nunca llega al silencio: el corte lo pone la fanfarria', () {
      for (var i = 0; i <= 100; i++) {
        expect(rouletteMusicVolume(i / 100), greaterThan(0));
      }
    });

    test('cambia en pocos pasos por giro, no en cada frame', () {
      const curve = RouletteDecelerationCurve();
      final volumes = <double>{
        for (var ms = 0; ms <= 5200; ms += 16)
          rouletteMusicVolume(curve.relativeSpeedAt(ms / 5200)),
      };
      expect(volumes.length, lessThanOrEqualTo(20));
      for (final v in volumes) {
        expect((v * 20).round() / 20, closeTo(v, 1e-9),
            reason: 'pasos de 5 %');
      }
    });

    test('valores fuera de rango no la rompen', () {
      expect(rouletteMusicVolume(-1), rouletteMusicMinVolume);
      expect(rouletteMusicVolume(3), 1);
    });
  });
}
