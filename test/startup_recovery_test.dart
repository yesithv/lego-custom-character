import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:run_for_win/core/di/storage_bootstrap.dart';
import 'package:run_for_win/core/error/startup_error_app.dart';

void main() {
  group('openStorage: recuperación de cajas al arrancar (F-013)', () {
    test('si todo abre, no lanza ni borra nada', () async {
      final deleted = <String>[];
      await openStorage(
        openers: {'wallet': () async {}, 'analytics_events': () async {}},
        disposable: {'analytics_events'},
        deleteBox: (name) async => deleted.add(name),
      );
      expect(deleted, isEmpty);
    });

    test('la analítica dañada se borra y se recrea sin preguntar', () async {
      final deleted = <String>[];
      var analyticsOpens = 0;
      await openStorage(
        openers: {
          'wallet': () async {},
          'analytics_events': () async {
            analyticsOpens++;
            if (analyticsOpens == 1) throw StateError('corrupt');
          },
        },
        disposable: {'analytics_events'},
        deleteBox: (name) async => deleted.add(name),
      );
      expect(deleted, ['analytics_events']);
      expect(analyticsOpens, 2, reason: 'se reabre vacía tras borrarla');
    });

    test('las cajas del jugador NUNCA se borran solas: se informan todas',
        () async {
      final deleted = <String>[];
      final errors = <String>[];
      final call = openStorage(
        openers: {
          'characters': () async => throw StateError('bad'),
          'wallet': () async {},
          'entitlements': () async => throw StateError('bad'),
        },
        disposable: const {'analytics_events'},
        deleteBox: (name) async => deleted.add(name),
        onError: (e, s, box) => errors.add(box),
      );

      await expectLater(
        call,
        throwsA(isA<StorageStartupException>().having(
            (e) => e.boxes, 'boxes', ['characters', 'entitlements'])),
      );
      expect(deleted, isEmpty);
      expect(errors, containsAll(['characters', 'entitlements']));
    });
  });

  group('StartupErrorApp', () {
    testWidgets('Reintentar llama al arranque', (tester) async {
      var retries = 0;
      await tester.pumpWidget(StartupErrorApp(onRetry: () async => retries++));
      await tester.pumpAndSettle();

      await tester.tap(find.byType(ElevatedButton));
      await tester.pumpAndSettle();
      expect(retries, 1);
    });

    testWidgets('Restablecer pide confirmación y respeta el cancelar',
        (tester) async {
      var resets = 0;
      await tester.pumpWidget(StartupErrorApp(
        onRetry: () async {},
        onReset: () async => resets++,
      ));
      await tester.pumpAndSettle();

      // Restablecer → cancelar: no se borra nada.
      await tester.tap(find.byType(TextButton));
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsOneWidget);
      await tester.tap(find.widgetWithText(TextButton, 'Cancel'));
      await tester.pumpAndSettle();
      expect(resets, 0);

      // Restablecer → confirmar.
      await tester.tap(find.byType(TextButton));
      await tester.pumpAndSettle();
      await tester.tap(find.descendant(
        of: find.byType(AlertDialog),
        matching: find.byType(TextButton),
      ).last);
      await tester.pumpAndSettle();
      expect(resets, 1);
    });

    testWidgets('sin cajas concretas no ofrece restablecer', (tester) async {
      await tester.pumpWidget(StartupErrorApp(onRetry: () async {}));
      await tester.pumpAndSettle();
      expect(find.byType(TextButton), findsNothing);
    });
  });
}
