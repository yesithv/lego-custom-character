// Generador del icono de la app (Run For Win).
//
// Dibuja el icono por código —con el mismo `CharacterPreview` que usa el juego—
// y exporta todos los tamaños que necesitan Android, la ficha de Google Play y
// la web. No hay ningún PNG "fuente" que mantener: se edita `app_icon_art.dart`
// y se vuelve a generar.
//
//   flutter test tool/gen_icon.dart
//
// (Se ejecuta con `flutter test` porque hace falta el rasterizador de Flutter
// para exportar PNG. Vive en `tool/` y no en `test/` a propósito, para que no
// forme parte de la batería de pruebas. Las pruebas del icono que sí corren en
// CI están en `test/app_icon_test.dart` y validan los PNG que se generan aquí.)
//
// Diseño: mosaico cuadrado azul Brix con el busto del personaje con el que
// arranca el editor (`CharacterAppearance.newCharacter`). Si cambia ese
// personaje o el arte, hay que volver a ejecutar este generador.
//
// Salidas:
//   android/app/src/main/res/mipmap-*/ic_launcher_foreground.png
//       Capa frontal del icono adaptativo (Android 8+). El fondo adaptativo es
//       transparente (`mipmap-anydpi-v26/ic_launcher.xml`), así que esta capa
//       es todo el icono: el mosaico dentro de la zona segura, para que se vea
//       cuadrado con cualquier máscara de launcher.
//   android/app/src/main/res/mipmap-*/ic_launcher.png
//       Icono clásico (Android 7 o anterior): el mosaico llena el lienzo.
//   docs/publicacion/icono-512.png
//       Ficha de Google Play: cuadrado lleno y opaco (Play pone las esquinas).
//   docs/publicacion/icono-preview.png
//       Simulación para revisar el diseño: máscara circular (Pixel), squircle
//       (Samsung) y la ficha de Play con su redondeo.
//   web/icons/Icon-{192,512}.png, Icon-maskable-{192,512}.png, web/favicon.png
//       PWA; prueba aparte "genera los iconos web".

import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

import 'app_icon_art.dart';

Future<void> _writePng(
  WidgetTester tester,
  String path,
  Size size,
  Widget child,
) async {
  const key = ValueKey('icon');
  tester.view.physicalSize = Size(size.width + 40, size.height + 40);
  tester.view.devicePixelRatio = 1.0;
  await tester.pumpWidget(
    Directionality(
      textDirection: TextDirection.ltr,
      child: Center(
        // Árbol nuevo en cada exportación: dos PNG seguidos del mismo tamaño
        // no pueden reutilizar lo pintado en el anterior.
        child: KeyedSubtree(
          key: ValueKey(path),
          child: RepaintBoundary(
            key: key,
            child: SizedBox.fromSize(size: size, child: child),
          ),
        ),
      ),
    ),
  );
  await tester.pump();
  final boundary = tester.renderObject<RenderRepaintBoundary>(find.byKey(key));
  await tester.runAsync(() async {
    final image = await boundary.toImage();
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    final file = File(path);
    file.parent.createSync(recursive: true);
    file.writeAsBytesSync(data!.buffer.asUint8List());
    image.dispose();
  });
  // ignore: avoid_print
  print('  ✓ $path (${size.width.round()}×${size.height.round()})');
}

Future<void> _writeIcon(
  WidgetTester tester,
  String path,
  AppIconLayout layout,
) =>
    _writePng(tester, path, layout.canvas, AppIconArt(layout: layout));

/// Cómo se ve el icono adaptativo en un launcher: la capa de 108 dp se muestra
/// recortada por la máscara al 66 % central (72 dp).
Widget _launcherMock(double display, Path Function(Rect) mask) {
  final layer = display * AppIconLayout.adaptiveCanvasDp / 72;
  return SizedBox.square(
    dimension: display,
    child: ClipPath(
      clipper: _MaskClipper(mask),
      child: OverflowBox(
        maxWidth: layer,
        maxHeight: layer,
        child: AppIconArt(layout: AppIconLayout.adaptive(layer)),
      ),
    ),
  );
}

class _MaskClipper extends CustomClipper<Path> {
  const _MaskClipper(this.mask);

  final Path Function(Rect) mask;

  @override
  Path getClip(Size size) => mask(Offset.zero & size);

  @override
  bool shouldReclip(covariant CustomClipper<Path> oldClipper) => true;
}

Widget _previewSheet() {
  const panel = 256.0;
  const display = 192.0;
  Widget cell(Widget child) => SizedBox.square(
        dimension: panel,
        child: Center(child: child),
      );
  return DecoratedBox(
    // Fondo de pantalla neutro y oscuro: el caso de menos contraste.
    decoration: const BoxDecoration(
      gradient: LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [Color(0xFF5B6475), Color(0xFF1E2229)],
      ),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        cell(_launcherMock(display, (r) => Path()..addOval(r))),
        cell(_launcherMock(
          display,
          (r) => Path()
            ..addRRect(
                RRect.fromRectAndRadius(r, Radius.circular(r.width * 0.34))),
        )),
        cell(ClipRRect(
          borderRadius: BorderRadius.circular(display * 0.20),
          child: AppIconArt(layout: AppIconLayout.fullBleed(display)),
        )),
      ],
    ),
  );
}

void main() {
  // Densidades de Android: el icono clásico mide 48 dp y la capa adaptativa
  // 108 dp; los píxeles salen de multiplicar por la densidad.
  const densities = <String, double>{
    'mdpi': 1.0,
    'hdpi': 1.5,
    'xhdpi': 2.0,
    'xxhdpi': 3.0,
    'xxxhdpi': 4.0,
  };
  const resDir = 'android/app/src/main/res';

  testWidgets('genera los iconos de la app', (tester) async {
    for (final entry in densities.entries) {
      final dir = '$resDir/mipmap-${entry.key}';
      await _writeIcon(
        tester,
        '$dir/ic_launcher.png',
        AppIconLayout.roundedTile((48 * entry.value).roundToDouble()),
      );
      await _writeIcon(
        tester,
        '$dir/ic_launcher_foreground.png',
        AppIconLayout.adaptive(
            (AppIconLayout.adaptiveCanvasDp * entry.value).roundToDouble()),
      );
    }

    await _writeIcon(
      tester,
      'docs/publicacion/icono-512.png',
      AppIconLayout.fullBleed(512),
    );

    await _writePng(
      tester,
      'docs/publicacion/icono-preview.png',
      const Size(768, 256),
      _previewSheet(),
    );

    expect(File('$resDir/mipmap-xxxhdpi/ic_launcher.png').existsSync(), isTrue);
  });

  // Iconos de la web/PWA (`web/manifest.json` + `web/index.html`). Va aparte
  // para poder regenerarlos sin tocar los de Android:
  //   flutter test tool/gen_icon.dart --plain-name "genera los iconos web"
  testWidgets('genera los iconos web', (tester) async {
    for (final px in const [192.0, 512.0]) {
      await _writeIcon(
        tester,
        'web/icons/Icon-${px.round()}.png',
        AppIconLayout.roundedTile(px),
      );
      // "Maskable": el sistema recorta su propia forma (como mínimo deja el
      // círculo central del 80 %), así que el fondo cubre todo y el personaje
      // se encuadra para que la cabeza quede dentro de ese círculo y el corte
      // del busto caiga en el pecho.
      await _writeIcon(
        tester,
        'web/icons/Icon-maskable-${px.round()}.png',
        AppIconLayout.fullBleed(px, safeZone: 0.9),
      );
    }
    await _writeIcon(tester, 'web/favicon.png', AppIconLayout.roundedTile(32));
    expect(File('web/icons/Icon-512.png').existsSync(), isTrue);
  });
}
