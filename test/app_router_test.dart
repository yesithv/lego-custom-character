import 'package:flutter_test/flutter_test.dart';
import 'package:run_for_win/core/router/app_router.dart';

String? _redirect(String location,
        {Object? extra, bool debugToolsAvailable = false}) =>
    AppRouter.redirectFor(
      location: location,
      extra: extra,
      debugToolsAvailable: debugToolsAvailable,
    );

void main() {
  group('Rutas que dependen de extra', () {
    test('/pre-run y /runner sin extra vuelven al inicio', () {
      expect(_redirect('/pre-run'), '/');
      expect(_redirect('/runner'), '/');
    });

    test('/ranking/<mundo> sin extra (recarga o URL directa) vuelve al inicio '
        '(F-006)', () {
      expect(_redirect('/ranking/medieval'), '/');
    });

    test('con extra no se redirige', () {
      const extra = {'worldName': 'x'};
      expect(_redirect('/ranking/medieval', extra: extra), isNull);
      expect(_redirect('/runner', extra: extra), isNull);
    });

    test('las rutas normales no se tocan', () {
      expect(_redirect('/'), isNull);
      expect(_redirect('/store'), isNull);
      expect(_redirect('/worlds'), isNull);
    });
  });

  group('Herramientas de depuración (F-018)', () {
    test('/debug/analytics no es accesible en la build de tienda', () {
      expect(_redirect('/debug/analytics'), '/');
    });

    test('sí lo es en debug/profile o con el modo de prueba habilitado', () {
      expect(
          _redirect('/debug/analytics', debugToolsAvailable: true), isNull);
    });
  });
}
