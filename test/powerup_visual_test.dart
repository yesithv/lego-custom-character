import 'dart:ui' as ui;

import 'package:flame/components.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:run_for_win/core/l10n/app_localizations.dart';
import 'package:run_for_win/core/services/audio_service.dart';
import 'package:run_for_win/features/runner/presentation/game/components/powerup_badge.dart';
import 'package:run_for_win/features/runner/presentation/game/components/powerup_component.dart';
import 'package:run_for_win/features/runner/presentation/game/components/score_popup_component.dart';
import 'package:run_for_win/features/runner/presentation/widgets/powerup_slot.dart';

import 'player_position_test.dart' show simulate, startGame;

/// Los comodines de la pista (escudo, imán y rayo) deben verse **igual** que en
/// el tacómetro del HUD. Antes la pista pintaba círculos con otro azul y un
/// escudo sin emoji de color, y de lejos ni siquiera dibujaba el emoji. El niño
/// no sabía si esos objetos eran buenos. Estas pruebas fijan ese contrato y el
/// aviso que confirma lo que se recogió.

/// Lienzo que anota los párrafos (emojis) que recibe. `noSuchMethod` intercepta
/// el resto de la superficie de `Canvas` sin implementarla a mano.
class _RecordingCanvas implements Canvas {
  final List<ui.Paragraph> paragraphs = [];

  @override
  dynamic noSuchMethod(Invocation invocation) {
    if (invocation.memberName == #drawParagraph) {
      paragraphs.add(invocation.positionalArguments.first as ui.Paragraph);
    }
    return null;
  }
}

_RecordingCanvas _record(PowerupComponent component) {
  final canvas = _RecordingCanvas();
  component.render(canvas);
  return canvas;
}

Future<Uint8List> _rgba(WidgetTester tester, ui.Image image) async {
  final data = await tester.runAsync(
    () => image.toByteData(format: ui.ImageByteFormat.rawRgba),
  );
  return data!.buffer.asUint8List();
}

void main() {
  setUpAll(() => AudioService.instance.muteAll = true);

  group('El comodín de la pista es igual al casillero del tacómetro', () {
    const side = PowerupBadgePainter.designSize;
    // Hueco alrededor del badge para que el resplandor quede dentro de la foto.
    const margin = 20.0;

    for (final type in PowerupType.values) {
      testWidgets('${type.name}: mismos píxeles en la pista y en el tacómetro',
          (tester) async {
        // Casillero ACTIVO del tacómetro, tal y como lo monta el HUD.
        final slotKey = GlobalKey();
        await tester.pumpWidget(Directionality(
          textDirection: TextDirection.ltr,
          child: Align(
            alignment: Alignment.topLeft,
            child: RepaintBoundary(
              key: slotKey,
              child: Padding(
                padding: const EdgeInsets.all(margin),
                child: PowerupSlot(type: type, active: true, label: ''),
              ),
            ),
          ),
        ));
        final boundary = tester.renderObject<RenderRepaintBoundary>(
          find.byKey(slotKey),
        );
        final hudImage = (await tester.runAsync(() => boundary.toImage()))!;

        // Comodín de la pista a la altura del corredor (escala 1).
        final pickup = PowerupComponent(lane: 1, type: type)
          ..size = Vector2.all(side);
        final recorder = ui.PictureRecorder();
        final canvas = Canvas(recorder)..translate(margin, margin);
        pickup.render(canvas);
        final picture = recorder.endRecording();
        final trackImage = (await tester.runAsync(
          () => picture.toImage(hudImage.width, hudImage.height),
        ))!;

        final hud = await _rgba(tester, hudImage);
        final track = await _rgba(tester, trackImage);

        // Que la comparación no sea vacía: el badge se ve con su color.
        final argb = type.color.toARGB32();
        var badgePixels = 0;
        for (var i = 0; i < hud.length; i += 4) {
          if (hud[i] == (argb >> 16) & 0xFF &&
              hud[i + 1] == (argb >> 8) & 0xFF &&
              hud[i + 2] == argb & 0xFF &&
              hud[i + 3] == 0xFF) {
            badgePixels++;
          }
        }
        expect(badgePixels, greaterThan(side * side * 0.5),
            reason: 'el casillero debe pintarse con el color del comodín');

        var differing = 0;
        for (var i = 0; i < hud.length; i += 4) {
          if (hud[i] != track[i] ||
              hud[i + 1] != track[i + 1] ||
              hud[i + 2] != track[i + 2] ||
              hud[i + 3] != track[i + 3]) {
            differing++;
          }
        }
        expect(differing, 0,
            reason: '$differing píxeles distintos entre la pista y el HUD');

        hudImage.dispose();
        trackImage.dispose();
        picture.dispose();
      });
    }

    testWidgets('el emoji se dibuja también de lejos (comodín diminuto)',
        (tester) async {
      // Antes, por debajo de ~20 px, solo se pintaba una bola de color sin
      // emoji: la primera mitad del recorrido no se sabía qué era.
      for (final type in PowerupType.values) {
        final farAway = PowerupComponent(lane: 1, type: type)
          ..size = Vector2.all(8);
        expect(_record(farAway).paragraphs, hasLength(1),
            reason: '${type.name} sin emoji a 8 px');
      }
    });
  });

  group('El emoji no se maqueta en cada frame', () {
    testWidgets('al cambiar de tamaño se reutiliza el mismo emoji',
        (tester) async {
      // El comodín crece cada frame al acercarse: se escala el lienzo, no se
      // vuelve a maquetar el texto.
      final pickup = PowerupComponent(lane: 1, type: PowerupType.magnet)
        ..size = Vector2.all(24);
      final first = _record(pickup).paragraphs.single;
      pickup.size = Vector2.all(37);
      final second = _record(pickup).paragraphs.single;

      expect(identical(first, second), isTrue);
    });

    testWidgets('si cambian las fuentes del sistema se vuelve a maquetar',
        (tester) async {
      // En web la fuente de emojis llega después del primer frame: un emoji
      // cacheado para siempre se quedaría como un recuadro vacío.
      final pickup = PowerupComponent(lane: 1, type: PowerupType.shield)
        ..size = Vector2.all(30);
      final before = _record(pickup).paragraphs.single;

      await tester.binding.defaultBinaryMessenger.handlePlatformMessage(
        SystemChannels.system.name,
        SystemChannels.system.codec
            .encodeMessage(<String, dynamic>{'type': 'fontsChange'}),
        (_) {},
      );
      final after = _record(pickup).paragraphs.single;

      expect(identical(before, after), isFalse);
    });
  });

  group('Al recoger un comodín', () {
    late String previousLanguage;
    setUp(() {
      previousLanguage = L10n.language;
      L10n.language = 'es';
    });
    tearDown(() => L10n.language = previousLanguage);

    const announcements = {
      PowerupType.shield: '\u{1F6E1}\u{FE0F} ¡ESCUDO!',
      PowerupType.magnet: '\u{1F9F2} ¡IMÁN!',
      PowerupType.boost: '\u{26A1} ¡TURBO!',
    };

    for (final MapEntry(key: type, value: text) in announcements.entries) {
      testWidgets('${type.name}: avisa "$text" con el color de su casillero',
          (tester) async {
        final game = await startGame(tester);
        game.add(PowerupComponent(
          lane: game.playerLane,
          type: type,
          initialDepth: 0.9,
        ));
        await simulate(tester, 0.2);

        expect(game.pickupsOf(type), 1, reason: 'el corredor lo recogió');
        final popups = game.children
            .whereType<ScorePopupComponent>()
            .where((p) => p.text == text)
            .toList();
        expect(popups, hasLength(1));
        expect(popups.single.color, type.color);
      });
    }

    testWidgets('recoger otra vez un comodín activo vuelve a avisar al HUD',
        (tester) async {
      final game = await startGame(tester);
      game.activatePowerup(PowerupType.magnet);
      final afterFirst = game.hudData.value;

      // Recién recogido, el imán sigue en 5 s: sin el contador de recogidas
      // la instantánea sería idéntica y el casillero no rebotaría.
      game.activatePowerup(PowerupType.magnet);

      expect(game.pickupsOf(PowerupType.magnet), 2);
      expect(game.hudData.value, isNot(equals(afterFirst)));
    });

    testWidgets('una carrera nueva empieza sin comodines recogidos',
        (tester) async {
      final game = await startGame(tester);
      game.activatePowerup(PowerupType.shield);
      game.activatePowerup(PowerupType.boost);

      game.restart();

      for (final type in PowerupType.values) {
        expect(game.pickupsOf(type), 0, reason: type.name);
      }
      expect(game.hudData.value.powerupPickups, 0);
    });
  });

  group('Rebote del casillero del tacómetro', () {
    Widget slot({int pickups = 0, bool active = true, String label = '5s'}) {
      return Directionality(
        textDirection: TextDirection.ltr,
        child: Center(
          child: PowerupSlot(
            type: PowerupType.magnet,
            active: active,
            label: label,
            pickups: pickups,
          ),
        ),
      );
    }

    double slotScale(WidgetTester tester) => tester
        .widget<ScaleTransition>(find.descendant(
          of: find.byType(PowerupSlot),
          matching: find.byType(ScaleTransition),
        ))
        .scale
        .value;

    testWidgets('rebota al recoger un comodín de su tipo y vuelve a su tamaño',
        (tester) async {
      await tester.pumpWidget(slot(pickups: 0));
      expect(slotScale(tester), 1.0);

      await tester.pumpWidget(slot(pickups: 1));
      await tester.pump();
      await tester.pump(PowerupSlot.bounceDuration * 0.35);
      expect(slotScale(tester), greaterThan(1.2), reason: 'en pleno rebote');

      await tester.pumpAndSettle();
      expect(slotScale(tester), 1.0);
    });

    testWidgets('no rebota en una carrera nueva ni si solo cambia su estado',
        (tester) async {
      await tester.pumpWidget(slot(pickups: 3));
      await tester.pumpWidget(slot(pickups: 0)); // restart: el contador baja
      await tester.pumpWidget(slot(active: false, label: '—'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 150));

      expect(slotScale(tester), 1.0);
    });
  });
}
