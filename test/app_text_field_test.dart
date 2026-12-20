import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:run_for_win/core/l10n/app_localizations.dart';
import 'package:run_for_win/core/widgets/app_text_field.dart';

/// Botón ✓ del campo (se localiza por su tooltip traducido).
final Finder _doneButton = find.byTooltip(L10n.t('keyboard_done'));

/// Monta un [AppTextField] con un botón "fuera" debajo que cuenta sus toques.
Future<void> _pump(
  WidgetTester tester, {
  TextEditingController? controller,
  FocusNode? focusNode,
  ValueChanged<String>? onSubmitted,
  VoidCallback? onOutsideTap,
}) {
  return tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: Column(
          children: [
            AppTextField(
              controller: controller,
              focusNode: focusNode,
              onSubmitted: onSubmitted,
            ),
            const SizedBox(height: 40),
            ElevatedButton(
              onPressed: onOutsideTap ?? () {},
              child: const Text('fuera'),
            ),
          ],
        ),
      ),
    ),
  );
}

bool _fieldHasFocus(WidgetTester tester) =>
    tester.widget<TextField>(find.byType(TextField)).focusNode!.hasFocus;

/// Enfoca el campo (abre el teclado). `showKeyboard` aplica el foco tras su
/// único frame: uno más para que el campo se reconstruya enfocado, como
/// ocurre siempre en el dispositivo antes del siguiente toque.
Future<void> _focusField(WidgetTester tester) async {
  await tester.showKeyboard(find.byType(AppTextField));
  await tester.pump();
}

void main() {
  testWidgets(
      'tocar fuera cierra el teclado y el toque llega igualmente a su destino',
      (tester) async {
    var outsideTaps = 0;
    await _pump(tester, onOutsideTap: () => outsideTaps++);
    await _focusField(tester);
    expect(tester.testTextInput.isVisible, isTrue);

    await tester.tap(find.text('fuera'));
    await tester.pump();

    expect(tester.testTextInput.isVisible, isFalse);
    expect(_fieldHasFocus(tester), isFalse);
    expect(outsideTaps, 1, reason: 'un solo toque cierra y además activa');
  });

  testWidgets('tocar dentro del propio campo no cierra el teclado',
      (tester) async {
    await _pump(tester);
    await _focusField(tester);

    await tester.tap(find.byType(TextField));
    await tester.pump();

    expect(tester.testTextInput.isVisible, isTrue);
    expect(_fieldHasFocus(tester), isTrue);
  });

  testWidgets('la tecla "Listo" del teclado lo cierra y entrega el texto',
      (tester) async {
    String? submitted;
    await _pump(tester, onSubmitted: (v) => submitted = v);
    await tester.enterText(find.byType(TextField), 'Brix');

    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pump();

    expect(tester.testTextInput.isVisible, isFalse);
    expect(_fieldHasFocus(tester), isFalse);
    expect(submitted, 'Brix');
  });

  testWidgets('el botón ✓ solo se ve al escribir y cierra el teclado',
      (tester) async {
    final controller = TextEditingController();
    addTearDown(controller.dispose);
    await _pump(tester, controller: controller);
    expect(_doneButton, findsNothing, reason: 'sin foco no hay botón ✓');

    await tester.enterText(find.byType(TextField), 'Brix');
    await tester.pump();
    expect(_doneButton, findsOneWidget);

    await tester.tap(_doneButton);
    await tester.pump();

    expect(tester.testTextInput.isVisible, isFalse);
    expect(_fieldHasFocus(tester), isFalse);
    expect(_doneButton, findsNothing);
    expect(controller.text, 'Brix', reason: 'cerrar el teclado no borra');
  });

  testWidgets('un FocusNode externo se usa y no se libera al desmontar',
      (tester) async {
    final node = FocusNode();
    addTearDown(node.dispose);
    await _pump(tester, focusNode: node);

    await _focusField(tester);
    expect(node.hasFocus, isTrue);

    await tester.pumpWidget(const SizedBox());
    // Un FocusNode liberado lanza al registrar oyentes (aserción en debug).
    expect(() => node.addListener(() {}), returnsNormally);
  });
}
