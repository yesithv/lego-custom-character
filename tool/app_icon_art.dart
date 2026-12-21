// Arte del icono de la app (Run For Win): un mosaico cuadrado azul Brix con el
// busto del personaje con el que arranca el editor.
//
// Separado del exportador (`gen_icon.dart`) para que las pruebas puedan usar la
// misma geometría y el mismo widget que generan los PNG.
//
// Por qué un mosaico y no el lienzo lleno: en Android 8+ el icono es
// *adaptativo* y es el launcher quien recorta su forma (círculo en Pixel y la
// mayoría de Android, squircle en Samsung…). La app no puede imponer esa forma.
// Si el fondo llenara el lienzo, el icono saldría redondo en un launcher
// circular. Por eso el fondo adaptativo es transparente y el mosaico se dibuja
// entero dentro de la zona segura —el círculo de 66 dp que Android garantiza
// que ningún launcher recorta—: así se ve cuadrado con cualquier máscara.

import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:run_for_win/features/character_editor/domain/entities/character.dart';
import 'package:run_for_win/features/character_editor/presentation/widgets/character_preview.dart';

// Paleta de marca (misma que el tema de la app).
const _brixBlueTop = Color(0xFF0B4CA8);
const _brixBlueBottom = Color(0xFF05306B);
const _spotlight = Color(0xFF3D8BEA);

/// Dónde va el mosaico en el lienzo y cómo se encuadra el personaje, según el
/// destino del PNG.
class AppIconLayout {
  const AppIconLayout._({
    required this.canvas,
    required this.tile,
    required this.stage,
    required this.fullBleed,
  });

  /// Lado del lienzo de la capa adaptativa de Android, en dp.
  static const adaptiveCanvasDp = 108.0;

  /// Diámetro de la zona segura de la capa adaptativa, en dp: lo que queda
  /// dentro de este círculo no lo recorta ninguna máscara de launcher.
  static const adaptiveSafeZoneDp = 66.0;

  /// Radio de las esquinas del mosaico, relativo a su lado. Lo justo para que
  /// se lea como un cuadrado de app moderna sin parecer un círculo.
  static const cornerRatio = 0.22;

  /// Margen para que el suavizado del borde tampoco toque la zona segura.
  static const _antialiasMargin = 0.98;

  /// Tamaño del PNG.
  final Size canvas;

  /// Forma del mosaico azul. Fuera de ella el PNG es transparente.
  final RRect tile;

  /// Cuadrado de referencia donde se encuadra el busto del personaje.
  final Rect stage;

  /// `true` si el mosaico cubre todo el lienzo sin esquinas (lo recorta la
  /// tienda o el sistema): entonces no se dibuja el borde de luz.
  final bool fullBleed;

  /// Capa frontal del icono adaptativo (Android 8+): el mosaico más grande que
  /// cabe en la zona segura; el resto del lienzo, transparente.
  factory AppIconLayout.adaptive(double side) {
    final safeRadius = side * adaptiveSafeZoneDp / adaptiveCanvasDp / 2;
    // El punto más lejano del centro de un cuadrado de lado `a` con esquinas de
    // radio `k·a` está en la curva de la esquina, a (a/2 − k·a)·√2 + k·a.
    // Se iguala al radio de la zona segura y se despeja `a`.
    final a = safeRadius /
        (math.sqrt2 / 2 - cornerRatio * (math.sqrt2 - 1)) *
        _antialiasMargin;
    final rect = Rect.fromCenter(
      center: Offset(side / 2, side / 2),
      width: a,
      height: a,
    );
    return AppIconLayout._(
      canvas: Size.square(side),
      tile: RRect.fromRectAndRadius(rect, Radius.circular(a * cornerRatio)),
      stage: rect,
      fullBleed: false,
    );
  }

  /// El mosaico ocupa todo el lienzo con las esquinas redondeadas: icono
  /// clásico (Android 7 o anterior) e iconos web normales.
  factory AppIconLayout.roundedTile(double side) {
    final rect = Offset.zero & Size.square(side);
    return AppIconLayout._(
      canvas: Size.square(side),
      tile: RRect.fromRectAndRadius(rect, Radius.circular(side * cornerRatio)),
      stage: rect,
      fullBleed: false,
    );
  }

  /// Cuadrado lleno y opaco, sin esquinas: lo recorta quien lo muestra (Google
  /// Play redondea la ficha; la web recorta el icono "maskable"). [safeZone] es
  /// la fracción central donde se encuadra el personaje para que el recorte no
  /// le corte la cabeza.
  factory AppIconLayout.fullBleed(double side, {double safeZone = 1.0}) {
    final rect = Offset.zero & Size.square(side);
    return AppIconLayout._(
      canvas: Size.square(side),
      tile: RRect.fromRectAndRadius(rect, Radius.zero),
      stage: Rect.fromCenter(
        center: rect.center,
        width: side * safeZone,
        height: side * safeZone,
      ),
      fullBleed: true,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is AppIconLayout &&
      other.canvas == canvas &&
      other.tile == tile &&
      other.stage == stage &&
      other.fullBleed == fullBleed;

  @override
  int get hashCode => Object.hash(canvas, tile, stage, fullBleed);
}

/// El icono: mosaico azul Brix con el busto del personaje por defecto del
/// editor ([CharacterAppearance.newCharacter]), dibujado con el mismo
/// [CharacterPreview] que usa la app.
class AppIconArt extends StatelessWidget {
  const AppIconArt({super.key, required this.layout});

  final AppIconLayout layout;

  /// Ancho de la figura respecto al encuadre: la cabeza (la mitad de la
  /// figura) ocupa casi la mitad del mosaico y se lee a 48 px.
  static const _figureScale = 0.95;

  /// Separación entre el borde superior del encuadre y el pelo.
  static const _figureTop = 0.14;

  @override
  Widget build(BuildContext context) {
    final stage = layout.stage;
    final figure = stage.width * _figureScale;
    return SizedBox.fromSize(
      size: layout.canvas,
      child: ClipPath(
        clipper: _TileClipper(layout.tile),
        child: Stack(
          children: [
            Positioned.fill(
              child: CustomPaint(painter: _TileBackgroundPainter(layout)),
            ),
            // Busto: la figura completa, recortada por el borde del mosaico a
            // la altura del pecho.
            Positioned(
              left: stage.center.dx - figure / 2,
              top: stage.top + stage.height * _figureTop,
              width: figure,
              height: figure * 1.6,
              child: CharacterPreview(
                appearance: CharacterAppearance.newCharacter,
                size: figure,
              ),
            ),
            if (!layout.fullBleed)
              Positioned.fill(
                child: CustomPaint(painter: _TileRimPainter(layout.tile)),
              ),
          ],
        ),
      ),
    );
  }
}

class _TileClipper extends CustomClipper<Path> {
  const _TileClipper(this.tile);

  final RRect tile;

  @override
  Path getClip(Size size) => Path()..addRRect(tile);

  @override
  bool shouldReclip(covariant _TileClipper oldClipper) =>
      oldClipper.tile != tile;
}

/// Degradado azul con patrón de puntos (como el Home del juego) y un foco de
/// luz detrás de la cabeza para separar el pelo oscuro del fondo.
class _TileBackgroundPainter extends CustomPainter {
  const _TileBackgroundPainter(this.layout);

  final AppIconLayout layout;

  @override
  void paint(Canvas canvas, Size size) {
    final tile = layout.tile.outerRect;
    canvas.drawRect(
      tile,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [_brixBlueTop, _brixBlueBottom],
        ).createShader(tile),
    );

    final stage = layout.stage;
    final focus = Offset(stage.center.dx, stage.top + stage.height * 0.40);
    final focusRadius = stage.width * 0.55;
    canvas.drawCircle(
      focus,
      focusRadius,
      Paint()
        ..shader = RadialGradient(
          colors: [
            _spotlight.withValues(alpha: 0.55),
            _spotlight.withValues(alpha: 0.0),
          ],
        ).createShader(Rect.fromCircle(center: focus, radius: focusRadius)),
    );

    final dot = Paint()..color = Colors.white.withValues(alpha: 0.055);
    final step = stage.width / 9;
    final dotRadius = stage.width * 0.014;
    for (var y = tile.top + step / 2; y < tile.bottom; y += step) {
      for (var x = tile.left + step / 2; x < tile.right; x += step) {
        canvas.drawCircle(Offset(x, y), dotRadius, dot);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _TileBackgroundPainter oldDelegate) =>
      oldDelegate.layout != layout;
}

/// Filo de luz en el borde del mosaico: lo despega de fondos de pantalla
/// oscuros, donde el azul de abajo se confundiría con el wallpaper.
class _TileRimPainter extends CustomPainter {
  const _TileRimPainter(this.tile);

  final RRect tile;

  @override
  void paint(Canvas canvas, Size size) {
    final width = tile.width * 0.018;
    canvas.drawRRect(
      tile.deflate(width / 2),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = width
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Colors.white.withValues(alpha: 0.30),
            Colors.white.withValues(alpha: 0.12),
          ],
        ).createShader(tile.outerRect),
    );
  }

  @override
  bool shouldRepaint(covariant _TileRimPainter oldDelegate) =>
      oldDelegate.tile != tile;
}
