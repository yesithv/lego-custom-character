import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:run_for_win/features/monetization/presentation/widgets/parental_gate.dart';

/// App mínima con un botón que abre la compuerta y guarda su resultado.
class _Host extends StatefulWidget {
  final int seed;
  const _Host({required this.seed});
  @override
  State<_Host> createState() => _HostState();
}

class _HostState extends State<_Host> {
  bool? result;
  @override
  Widget build(BuildContext context) => Scaffold(
        body: Center(
          child: ElevatedButton(
            onPressed: () async {
              final r =
                  await ParentalGate.show(context, random: Random(widget.seed));
              setState(() => result = r);
            },
            child: const Text('open'),
          ),
        ),
      );
}

Future<_HostState> _open(WidgetTester tester, {int seed = 7}) async {
  if (find.byType(_Host).evaluate().isEmpty) {
    await tester.pumpWidget(MaterialApp(home: _Host(seed: seed)));
  }
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
  return tester.state<_HostState>(find.byType(_Host));
}

Future<void> _type(WidgetTester tester, List<int> digits) async {
  for (final d in digits) {
    await tester.tap(find.byKey(Key('parental_key_$d')));
    await tester.pump();
  }
  await tester.pumpAndSettle();
}

/// Siempre incorrecto: la primera cifra del reto nunca es 0.
const _wrongCode = [0, 0, 0];

void main() {
  setUp(ParentalGate.resetForTest);
  tearDown(ParentalGate.resetForTest);

  testWidgets('teclear el número dictado supera la compuerta', (tester) async {
    final host = await _open(tester, seed: 7);
    await _type(tester, ParentalGate.challengeDigits(Random(7)));

    expect(host.result, isTrue);
    expect(find.byKey(const Key('parental_words')), findsNothing);
  });

  testWidgets('el número se dicta en palabras, sin cifras ni opciones',
      (tester) async {
    await _open(tester);
    final words = tester
        .widget<Text>(find.byKey(const Key('parental_words')))
        .data!;

    expect(words, isNot(matches(RegExp(r'\d'))),
        reason: 'mostrar las cifras haría trivial la compuerta');
    expect(words.split(', '), hasLength(ParentalGate.digits));
    // Teclado completo 0–9: no hay respuestas candidatas que adivinar.
    for (var d = 0; d <= 9; d++) {
      expect(find.byKey(Key('parental_key_$d')), findsOneWidget);
    }

    await tester.tap(find.byType(TextButton)); // cancelar
    await tester.pumpAndSettle();
  });

  testWidgets('tras 3 fallos se bloquea, y reabrir no levanta el bloqueo',
      (tester) async {
    var now = DateTime(2026, 1, 1, 12);
    ParentalGate.clock = () => now;

    final host = await _open(tester);
    for (var i = 0; i < ParentalGate.maxAttempts; i++) {
      await _type(tester, _wrongCode);
    }
    expect(find.byKey(const Key('parental_locked')), findsOneWidget);
    expect(find.byKey(const Key('parental_key_1')), findsNothing,
        reason: 'bloqueada: sin teclado');

    await tester.tap(find.byType(TextButton)); // cancelar
    await tester.pumpAndSettle();
    expect(host.result, isFalse);

    // Reabrir dentro del minuto: sigue bloqueada.
    now = now.add(const Duration(seconds: 30));
    await _open(tester);
    expect(find.byKey(const Key('parental_locked')), findsOneWidget);
    await tester.tap(find.byType(TextButton));
    await tester.pumpAndSettle();

    // Pasado el bloqueo vuelve a ofrecer un reto.
    now = now.add(ParentalGate.lockDuration);
    await _open(tester);
    expect(find.byKey(const Key('parental_locked')), findsNothing);
    expect(find.byKey(const Key('parental_words')), findsOneWidget);
    await tester.tap(find.byType(TextButton));
    await tester.pumpAndSettle();
  });

  testWidgets('un fallo avisa y ofrece un reto nuevo; borrar corrige',
      (tester) async {
    final host = await _open(tester, seed: 3);
    final rng = Random(3);
    ParentalGate.challengeDigits(rng); // primer reto (se falla a propósito)

    await _type(tester, _wrongCode);
    expect(find.textContaining('2'), findsWidgets,
        reason: 'quedan 2 intentos');

    // Segundo reto: dos cifras, se borra una y se completa bien.
    final second = ParentalGate.challengeDigits(rng);
    await _type(tester, second.sublist(0, 2));
    await tester.tap(find.byKey(const Key('parental_key_del')));
    await tester.pump();
    await _type(tester, [second[1], second[2]]);

    expect(host.result, isTrue);
  });
}
