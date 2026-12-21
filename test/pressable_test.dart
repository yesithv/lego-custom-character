import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:run_for_win/core/services/ui_feedback.dart';
import 'package:run_for_win/core/widgets/pressable.dart';

import 'support/audio_spies.dart';

void main() {
  late AudioSpy audio;
  late List<MethodCall> haptics;

  setUp(() => audio = AudioSpy.install());
  tearDown(() => audio.uninstall());

  /// Registra las vibraciones que la UI pide a la plataforma.
  void recordHaptics(WidgetTester tester) {
    haptics = [];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'HapticFeedback.vibrate') haptics.add(call);
        return null;
      },
    );
    addTearDown(() => tester.binding.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, null));
  }

  Future<void> pumpPressable(
    WidgetTester tester, {
    VoidCallback? onTap,
    bool feedback = true,
  }) =>
      tester.pumpWidget(
        MaterialApp(
          home: Center(
            child: Pressable(
              onTap: onTap,
              feedback: feedback,
              child: const SizedBox(width: 120, height: 48),
            ),
          ),
        ),
      );

  /// Escala horizontal del contenido (la Z de la matriz sigue a 1).
  double scaleOf(WidgetTester tester) => tester
      .widget<Transform>(find.descendant(
        of: find.byType(Pressable),
        matching: find.byType(Transform),
      ))
      .transform
      .entry(0, 0);

  group('Pressable', () {
    testWidgets('al tocar ejecuta la acción, suena el clic y vibra',
        (tester) async {
      recordHaptics(tester);
      var taps = 0;
      await pumpPressable(tester, onTap: () => taps++);

      await tester.tap(find.byType(Pressable));
      await tester.pumpAndSettle();

      expect(taps, 1);
      expect(audio.restarts('click.wav'), 1);
      expect(haptics.single.arguments, 'HapticFeedbackType.selectionClick');
    });

    testWidgets('se hunde mientras se mantiene pulsado y rebota al soltar',
        (tester) async {
      await pumpPressable(tester, onTap: () {});
      expect(scaleOf(tester), 1);

      final gesture =
          await tester.startGesture(tester.getCenter(find.byType(Pressable)));
      await tester.pump(const Duration(milliseconds: 150));
      await tester.pump(const Duration(milliseconds: 100));
      expect(scaleOf(tester), lessThan(0.95), reason: 'pulsado se hunde');

      await gesture.up();
      await tester.pumpAndSettle();
      expect(scaleOf(tester), closeTo(1, 1e-9), reason: 'suelto vuelve');
    });

    testWidgets('un toque rápido también muestra el efecto', (tester) async {
      // En un toque rápido el «down» y el «up» llegan juntos: sin cuidado, el
      // botón no llegaría a hundirse y no se vería nada.
      await pumpPressable(tester, onTap: () {});

      await tester.tap(find.byType(Pressable));
      await tester.pump(); // primer frame: arranca el reloj de la animación
      await tester.pump(const Duration(milliseconds: 40));
      expect(scaleOf(tester), lessThan(1));

      await tester.pumpAndSettle();
      expect(scaleOf(tester), closeTo(1, 1e-9));
    });

    testWidgets('deshabilitado (sin onTap) ni se hunde ni suena',
        (tester) async {
      await pumpPressable(tester);

      await tester.tap(find.byType(Pressable), warnIfMissed: false);
      await tester.pumpAndSettle();

      expect(scaleOf(tester), 1);
      expect(audio.restarts('click.wav'), 0);
    });

    testWidgets('con feedback: false ejecuta la acción sin el clic',
        (tester) async {
      var taps = 0;
      await pumpPressable(tester, onTap: () => taps++, feedback: false);

      await tester.tap(find.byType(Pressable));
      await tester.pumpAndSettle();

      expect(taps, 1);
      expect(audio.restarts('click.wav'), 0);
    });
  });

  group('UiFeedback', () {
    testWidgets('wrap ejecuta la acción y suena el clic', (tester) async {
      var calls = 0;
      UiFeedback.wrap(() => calls++)!();
      await tester.pump();

      expect(calls, 1);
      expect(audio.restarts('click.wav'), 1);
    });

    test('un botón deshabilitado sigue deshabilitado (y mudo)', () {
      expect(UiFeedback.wrap(null), isNull);
      expect(UiFeedback.wrapValue<bool>(null), isNull);
    });

    testWidgets('wrapValue pasa el valor y suena el clic', (tester) async {
      bool? received;
      UiFeedback.wrapValue<bool>((v) => received = v)!(true);
      await tester.pump();

      expect(received, isTrue);
      expect(audio.restarts('click.wav'), 1);
    });

    testWidgets('un Switch envuelto suena al cambiar', (tester) async {
      var value = false;
      await tester.pumpWidget(
        MaterialApp(
          home: Material(
            child: StatefulBuilder(
              builder: (context, setState) => Switch(
                value: value,
                onChanged: UiFeedback.wrapValue((v) => setState(() => value = v)),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.byType(Switch));
      await tester.pumpAndSettle();

      expect(value, isTrue);
      expect(audio.restarts('click.wav'), 1);
    });
  });
}
