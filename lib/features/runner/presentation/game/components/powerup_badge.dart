import 'package:flutter/rendering.dart';

/// Los tres comodines (power-ups) que aparecen en la pista.
enum PowerupType { shield, magnet, boost }

/// Identidad visual **única** de cada comodín: el mismo color y el mismo emoji
/// en la pista, en el tacómetro (dock del HUD) y en el aviso al recogerlo.
///
/// Antes cada sitio tenía sus propios literales: en la pista el comodín era un
/// círculo, el escudo usaba otro azul y un 🛡 sin selector de emoji, así que el
/// niño no reconocía en la pista lo que veía en el tacómetro y no sabía si
/// convenía tomarlo. Cambiar aquí un comodín lo cambia en todas partes.
extension PowerupIdentity on PowerupType {
  Color get color => switch (this) {
        PowerupType.shield => const Color(0xFF2E9BFF),
        PowerupType.magnet => const Color(0xFFFF6B35),
        PowerupType.boost => const Color(0xFFB266FF),
      };

  /// El escudo (U+1F6E1) se presenta como **texto** por defecto en Unicode:
  /// sin el selector U+FE0F muchos móviles lo pintan como un símbolo plano y
  /// monocromo en lugar del emoji de color.
  String get emoji => switch (this) {
        PowerupType.shield => '\u{1F6E1}\u{FE0F}', // 🛡️
        PowerupType.magnet => '\u{1F9F2}', // 🧲
        PowerupType.boost => '\u{26A1}', // ⚡
      };
}

/// Pinta el *badge* de un comodín: el cuadrado redondeado de su color, con su
/// resplandor y su emoji, tal y como se ve en el tacómetro.
///
/// Es el **único** código que dibuja un comodín. Lo usan el casillero del
/// tacómetro (con un [CustomPaint]) y el comodín de la pista
/// (`PowerupComponent.render`), así que ambos son idénticos por construcción.
class PowerupBadgePainter extends CustomPainter {
  PowerupBadgePainter({required this.type, this.active = true})
      // Repinta si cambian las fuentes del sistema (p. ej. en web la fuente de
      // emojis llega tarde): el emoji cacheado se vuelve a maquetar.
      : super(repaint: PaintingBinding.instance.systemFonts);

  final PowerupType type;

  /// `false` = casillero vacío del tacómetro: fondo translúcido y emoji tenue.
  /// En la pista el comodín siempre se pinta activo.
  final bool active;

  /// Lado de diseño en px lógicos. Es lo que mide el casillero del tacómetro y
  /// lo que mide el comodín de la pista al llegar a la altura del corredor.
  static const double designSize = 42;

  static const double _cornerRadius = 13;
  static const double _emojiFontSize = 19;

  /// Mismo desenfoque y opacidad que el antiguo `BoxShadow(blurRadius: 8)`.
  static const double _glowBlurRadius = 8;
  static const double _glowAlpha = 0.5;
  static const double _inactiveFillAlpha = 0.08;
  static const double _inactiveEmojiOpacity = 0.35;

  static final RRect _shape = RRect.fromRectAndRadius(
    const Rect.fromLTWH(0, 0, designSize, designSize),
    const Radius.circular(_cornerRadius),
  );

  // Reutilizados entre frames y entre comodines: el render es secuencial en el
  // hilo de UI, así que basta con ajustar el color antes de cada trazo.
  static final Paint _glowPaint = Paint()
    ..maskFilter = MaskFilter.blur(
      BlurStyle.normal,
      Shadow.convertRadiusToSigma(_glowBlurRadius),
    );
  static final Paint _fillPaint = Paint();
  static final Paint _dimEmojiPaint = Paint()
    ..color = const Color(0xFF000000).withValues(alpha: _inactiveEmojiOpacity);

  // Un emoji maquetado por tipo, a tamaño de diseño. El comodín de la pista
  // cambia de tamaño cada frame, pero se escala el lienzo, no el texto, así
  // que nunca se vuelve a maquetar mientras se juega.
  static final Map<PowerupType, TextPainter> _emojiCache = {};
  static bool _watchingSystemFonts = false;

  /// Pinta el badge con su esquina superior izquierda en el origen y [side] px
  /// de lado. Se dibuja siempre a [designSize] escalando el lienzo, así que el
  /// radio, el emoji y el resplandor guardan la proporción a cualquier tamaño.
  static void paintBadge(
    Canvas canvas,
    PowerupType type, {
    required double side,
    bool active = true,
  }) {
    if (side <= 0) return;
    canvas.save();
    canvas.scale(side / designSize);

    final color = type.color;
    if (active) {
      _glowPaint.color = color.withValues(alpha: _glowAlpha);
      canvas.drawRRect(_shape, _glowPaint);
      _fillPaint.color = color;
    } else {
      _fillPaint.color =
          const Color(0xFFFFFFFF).withValues(alpha: _inactiveFillAlpha);
    }
    canvas.drawRRect(_shape, _fillPaint);

    final emoji = _emojiPainter(type);
    final offset = Offset(
      (designSize - emoji.width) / 2,
      (designSize - emoji.height) / 2,
    );
    if (active) {
      emoji.paint(canvas, offset);
    } else {
      // Los emojis de color ignoran el color del texto: la transparencia se
      // aplica con una capa, igual que hacía el widget `Opacity`.
      canvas.saveLayer(_shape.outerRect, _dimEmojiPaint);
      emoji.paint(canvas, offset);
      canvas.restore();
    }

    canvas.restore();
  }

  static TextPainter _emojiPainter(PowerupType type) {
    if (!_watchingSystemFonts) {
      _watchingSystemFonts = true;
      PaintingBinding.instance.systemFonts.addListener(_dropEmojiCache);
    }
    return _emojiCache.putIfAbsent(
      type,
      () => TextPainter(
        text: TextSpan(
          text: type.emoji,
          // Blanco por si el dispositivo no tuviera emojis de color: el glifo
          // monocromo seguiría leyéndose sobre el fondo del badge.
          style: const TextStyle(
            fontSize: _emojiFontSize,
            color: Color(0xFFFFFFFF),
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout(),
    );
  }

  static void _dropEmojiCache() {
    for (final painter in _emojiCache.values) {
      painter.dispose();
    }
    _emojiCache.clear();
  }

  @override
  void paint(Canvas canvas, Size size) =>
      paintBadge(canvas, type, side: size.shortestSide, active: active);

  @override
  bool shouldRepaint(PowerupBadgePainter oldDelegate) =>
      oldDelegate.type != type || oldDelegate.active != active;
}
