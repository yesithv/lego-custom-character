import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:run_for_win/features/character_editor/domain/repositories/character_repository.dart';
import 'package:run_for_win/features/character_editor/domain/usecases/delete_character.dart';
import 'package:run_for_win/features/character_editor/domain/usecases/get_all_characters.dart';
import 'package:run_for_win/features/character_editor/domain/usecases/save_character.dart';
import 'package:run_for_win/features/character_editor/presentation/bloc/character_editor_bloc.dart';
import 'package:run_for_win/features/character_editor/presentation/bloc/character_editor_event.dart';
import 'package:run_for_win/features/character_editor/presentation/widgets/character_preview.dart';

import '../tool/app_icon_art.dart';

/// Pruebas del icono de la app. Validan los PNG que se empaquetan (los genera
/// `flutter test tool/gen_icon.dart`), no solo el código que los dibuja: si
/// alguien cambia el arte y no regenera, o regenera con otra geometría, falla.
void main() {
  const resDir = 'android/app/src/main/res';

  group('Icono adaptativo de Android (el que se ve al instalar)', () {
    test('el fondo es transparente: el launcher no pinta un disco con su forma',
        () {
      final xml =
          File('$resDir/mipmap-anydpi-v26/ic_launcher.xml').readAsStringSync();
      final background = RegExp(r'<background\s+android:drawable="([^"]+)"')
          .firstMatch(xml)
          ?.group(1);
      expect(background, '@android:color/transparent');
    });

    const densities = {
      'mdpi': 1.0,
      'hdpi': 1.5,
      'xhdpi': 2.0,
      'xxhdpi': 3.0,
      'xxxhdpi': 4.0,
    };
    for (final MapEntry(key: density, value: scale) in densities.entries) {
      test(
          'capa frontal $density: mosaico cuadrado entero dentro de la zona '
          'segura, así ninguna máscara lo vuelve redondo', () async {
        final icon = await _decodePng(
            '$resDir/mipmap-$density/ic_launcher_foreground.png');
        final side = (AppIconLayout.adaptiveCanvasDp * scale).round();
        expect((icon.width, icon.height), (side, side));

        final center = side / 2;
        final safeRadius = side *
            AppIconLayout.adaptiveSafeZoneDp /
            AppIconLayout.adaptiveCanvasDp /
            2;

        // 1) Nada visible fuera del círculo de 66 dp (1 px de tolerancia por
        //    el suavizado del borde).
        var farthest = 0.0;
        for (var y = 0; y < side; y++) {
          for (var x = 0; x < side; x++) {
            if (icon.alpha(x, y) == 0) continue;
            farthest = math.max(
              farthest,
              math.sqrt(math.pow(x + 0.5 - center, 2) +
                  math.pow(y + 0.5 - center, 2)),
            );
          }
        }
        expect(farthest, lessThanOrEqualTo(safeRadius + 1),
            reason: 'hay píxeles que una máscara circular recortaría');

        // 2) Lo opaco forma un cuadrado centrado.
        final box = icon.opaqueBounds();
        expect((box.width - box.height).abs(), lessThanOrEqualTo(1));
        expect((box.center.dx - center).abs(), lessThanOrEqualTo(1));
        expect((box.center.dy - center).abs(), lessThanOrEqualTo(1));

        // 3) Es un cuadrado y no un círculo: en las cuatro diagonales sigue
        //    habiendo mosaico más allá del círculo inscrito en esa caja.
        final probe = box.width / 2 * 1.15 / math.sqrt2;
        for (final (dx, dy) in const [(-1, -1), (1, -1), (-1, 1), (1, 1)]) {
          final x = (center + dx * probe).floor();
          final y = (center + dy * probe).floor();
          expect(icon.alpha(x, y), 255,
              reason: 'la esquina ($dx, $dy) del mosaico no está pintada');
        }
      });
    }
  });

  testWidgets('el icono muestra el personaje con el que arranca el editor',
      (tester) async {
    final repo = _MockCharacterRepository();
    final bloc = CharacterEditorBloc(
      saveCharacter: SaveCharacter(repo),
      getAllCharacters: GetAllCharacters(repo),
      deleteCharacter: DeleteCharacter(repo),
    );
    addTearDown(bloc.close);
    bloc.add(const StartNewCharacter());
    await tester.pump();
    final editorDefault = bloc.state.currentCharacter!.appearance;

    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: Center(
          child: AppIconArt(
            layout: AppIconLayout.adaptive(AppIconLayout.adaptiveCanvasDp),
          ),
        ),
      ),
    );

    final shown = tester.widget<CharacterPreview>(find.byType(CharacterPreview));
    expect(shown.appearance, editorDefault);
  });

  test(
      'la ficha de Google Play es un cuadrado lleno y opaco (Play aplica su '
      'propio redondeo)', () async {
    final icon = await _decodePng('docs/publicacion/icono-512.png');
    expect((icon.width, icon.height), (512, 512));
    expect(icon.isFullyOpaque, isTrue,
        reason: 'esquinas transparentes quedarían vacías bajo la máscara');
  });
}

class _MockCharacterRepository extends Mock implements CharacterRepository {}

/// Píxeles RGBA de un PNG decodificado.
class _Pixels {
  _Pixels(this.width, this.height, this._rgba);

  final int width;
  final int height;
  final Uint8List _rgba;

  int alpha(int x, int y) => _rgba[(y * width + x) * 4 + 3];

  bool get isFullyOpaque {
    for (var i = 3; i < _rgba.length; i += 4) {
      if (_rgba[i] != 255) return false;
    }
    return true;
  }

  /// Caja de los píxeles mayormente opacos (ignora el suavizado del borde).
  Rect opaqueBounds() {
    var left = width, top = height, right = -1, bottom = -1;
    for (var y = 0; y < height; y++) {
      for (var x = 0; x < width; x++) {
        if (alpha(x, y) < 128) continue;
        left = math.min(left, x);
        right = math.max(right, x);
        top = math.min(top, y);
        bottom = math.max(bottom, y);
      }
    }
    expect(right, greaterThanOrEqualTo(0), reason: 'el PNG está vacío');
    return Rect.fromLTRB(
      left.toDouble(),
      top.toDouble(),
      right + 1.0,
      bottom + 1.0,
    );
  }
}

Future<_Pixels> _decodePng(String path) async {
  final codec = await ui.instantiateImageCodec(File(path).readAsBytesSync());
  final frame = await codec.getNextFrame();
  final image = frame.image;
  final data =
      await image.toByteData(format: ui.ImageByteFormat.rawStraightRgba);
  final pixels = _Pixels(image.width, image.height, data!.buffer.asUint8List());
  image.dispose();
  codec.dispose();
  return pixels;
}
