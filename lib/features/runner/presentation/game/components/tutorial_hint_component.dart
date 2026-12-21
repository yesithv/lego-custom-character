import 'dart:math';

import 'package:flame/components.dart';
import 'package:flutter/material.dart' hide Image;

import '../../../../../core/l10n/app_localizations.dart';
import '../brix_run_game.dart';
import '../tutorial_step.dart';
import 'player_component.dart';

/// Ayuda visual de un paso del tutorial guiado. Dibuja dos capas:
///
/// 1. **Junto al corredor: QUÉ hace el personaje.** Para los carriles, flechas
///    que se deslizan hacia el hueco. Para saltar y agacharse, un **fantasma**
///    del propio corredor que hace el movimiento real: sube y vuelve a caer, o
///    se encoge. Sustituye a las antiguas flechas ↑/↓, que en una pista en
///    perspectiva (que "sube" hacia el horizonte) se leían como "avanzar" y
///    "retroceder", no como saltar y agacharse.
/// 2. **Entrenador de gesto: CÓMO se hace.** Un dedo que desliza en la
///    dirección pedida dejando estela, con un rótulo corto ("¡Desliza ARRIBA
///    para SALTAR!"). Aparece cuando el mundo frena por la pausa enseñable y se
///    va en cuanto el jugador cumple: quien ya sabe jugar no llega a verlo.
///
/// Es un componente "tonto": el director le empuja el estado cada frame con
/// [sync] y él solo anima y dibuja. Vive en tiempo real ([RealTimeComponent])
/// para seguir animándose con el mundo congelado, y dibuja en coordenadas de
/// pantalla leyendo la posición del corredor en cada frame. Como el resto de
/// efectos del juego anima con un acumulador `dt` (sin efectos de Flame) y
/// reutiliza sus `Paint` entre frames.
class TutorialHintComponent extends Component
    with HasGameReference<BrixRunGame>, RealTimeComponent {
  TutorialHintComponent({required HintDirection direction})
      : _direction = direction,
        super(priority: 400);

  HintDirection _direction;
  bool _satisfied = false;
  double _worldScale = 1.0;

  double _t = 0; // reloj de animación (s, tiempo real)
  double _glyph = 0; // opacidad de la capa junto al corredor (0–1)
  double _coach = 0; // opacidad del entrenador de gesto (0–1)

  static const double _fade = 0.2; // duración de los fundidos (s)
  static const double _cycle = 1.15; // ciclo de flechas y fantasma (s)
  static const double _swipeCycle = 1.3; // ciclo del dedo (s)

  static const double _arrowDrift = 34.0; // cuánto se desliza la flecha (px)
  static const double _arrowOffset = 78.0; // separación del corredor (px)

  static const double _cardPad = 14.0;
  static const double _cardGap = 6.0;
  static const double _demoHeight = 100.0;
  static const double _verticalSwipe = 44.0; // recorrido del dedo ↑/↓ (px)
  static const double _horizontalSwipe = 124.0; // recorrido del dedo ←/→ (px)

  static const Color _yellow = Color(0xFFFFD54F);

  /// Gesto que se está enseñando ahora mismo.
  HintDirection get direction => _direction;

  /// Opacidad de la capa junto al corredor (0 oculta – 1 visible).
  double get glyphOpacity => _glyph;

  /// Opacidad del entrenador de gesto (0 oculto – 1 visible).
  double get coachOpacity => _coach;

  /// Clave de traducción del rótulo que acompaña al gesto [direction].
  static String labelKeyFor(HintDirection direction) =>
      'tutorial_swipe_${direction.name}';

  /// Estado que decide el director en cada frame: el gesto a enseñar, si el
  /// paso ya se cumple (oculta la ayuda) y el ritmo del mundo (con el mundo
  /// frenando aparece el entrenador de gesto).
  void sync({
    required HintDirection direction,
    required bool satisfied,
    required double worldScale,
  }) {
    _direction = direction;
    _satisfied = satisfied;
    _worldScale = worldScale;
  }

  @override
  void update(double dt) {
    _t += dt;
    // Fundidos lineales de duración fija: no dependen de la tasa de refresco.
    final step = dt / _fade;
    _glyph = _approach(_glyph, _satisfied ? 0 : 1, step);
    _coach = _approach(_coach, !_satisfied && _worldScale < 1 ? 1 : 0, step);
  }

  static double _approach(double value, double target, double step) =>
      value < target ? min(target, value + step) : max(target, value - step);

  @override
  void onRemove() {
    _label?.dispose();
    _label = null;
    _hand?.dispose();
    _hand = null;
    super.onRemove();
  }

  @override
  void render(Canvas canvas) {
    if (_glyph > 0) {
      switch (_direction) {
        case HintDirection.left || HintDirection.right:
          _renderLaneArrows(canvas, _glyph);
        case HintDirection.up:
          _renderJumpGhost(canvas, _glyph);
        case HintDirection.down:
          _renderDuckGhost(canvas, _glyph);
      }
    }
    if (_coach > 0) _renderCoach(canvas, _coach);
  }

  // ── Capa 1: junto al corredor ──────────────────────────────────────────────

  /// Dos flechas escalonadas que aparecen, se deslizan hacia el hueco y se
  /// desvanecen (el gesto de swipe), a la altura del pecho del corredor.
  void _renderLaneArrows(Canvas canvas, double opacity) {
    final center = game.playerCenter;
    final sign = _direction == HintDirection.left ? -1.0 : 1.0;
    for (var i = 0; i < 2; i++) {
      final phase = ((_t / _cycle) + i * 0.35) % 1.0;
      final alpha = sin(phase * pi).clamp(0.0, 1.0) * opacity;
      if (alpha <= 0.01) continue;
      final x = center.x + sign * (_arrowOffset + _arrowDrift * phase);
      _drawArrow(canvas, Offset(x, center.y - 24), sign < 0 ? pi : 0.0, alpha);
    }
  }

  /// Fantasma del corredor que salta en su sitio con el mismo arco y la misma
  /// altura que el salto real, dejando una estela al subir. Sale del propio
  /// personaje y vuelve a él: se lee como "saltar", no como "avanzar".
  void _renderJumpGhost(Canvas canvas, double opacity) {
    final p = (_t % _cycle) / _cycle;
    final arc = sin(p * pi);
    final feet = Offset(
      game.playerX,
      game.playerBaseY - arc * PlayerComponent.jumpLift,
    );
    if (p < 0.5) {
      // Trazos de subida bajo los pies, más largos cuanto más rápido sube.
      final rise = cos(p * pi);
      _streak.color = Colors.white.withValues(alpha: 0.8 * opacity * rise);
      for (final dx in const [-14.0, 0.0, 14.0]) {
        final top = Offset(feet.dx + dx, feet.dy + 8);
        canvas.drawLine(top, top.translate(0, 26 * rise), _streak);
      }
    }
    _drawGhost(
      canvas,
      feet,
      PlayerComponent.bodyWidth,
      PlayerComponent.bodyHeight,
      opacity * (0.2 + 0.8 * arc),
    );
  }

  /// Fantasma del corredor que se encoge hasta la altura real del agachado,
  /// con chevrones que lo "empujan" desde encima de la cabeza del corredor de
  /// pie (sin taparla).
  void _renderDuckGhost(Canvas canvas, double opacity) {
    final p = (_t % _cycle) / _cycle;
    final squash = sin(p * pi);
    const standing = PlayerComponent.bodyHeight;
    final h = standing - (standing - PlayerComponent.slideBodyHeight) * squash;
    final w = PlayerComponent.bodyWidth * (1 + 0.18 * squash);
    final feet = Offset(game.playerX, game.playerBaseY);
    _drawGhost(canvas, feet, w, h, opacity * (0.2 + 0.8 * squash));

    final head = feet.dy - standing;
    final alpha = opacity * (0.5 + 0.5 * squash);
    for (var i = 0; i < 2; i++) {
      _drawChevronDown(
        canvas,
        Offset(feet.dx, head - 30 + i * 14 + 12 * squash),
        alpha,
      );
    }
  }

  void _drawGhost(Canvas canvas, Offset feet, double w, double h, double a) {
    if (a <= 0.01) return;
    final x = feet.dx - w / 2;
    final y = feet.dy - h;
    // Silueta de minifigura (cabeza, torso y dos piernas) en las proporciones
    // del corredor, para que se reconozca como "tu personaje".
    final body = Path()
      ..addRRect(RRect.fromRectAndRadius(
        Rect.fromLTWH(x + w * 0.24, y, w * 0.52, h * 0.30),
        Radius.circular(w * 0.14),
      ))
      ..addRRect(RRect.fromRectAndRadius(
        Rect.fromLTWH(x + w * 0.08, y + h * 0.31, w * 0.84, h * 0.31),
        Radius.circular(w * 0.10),
      ))
      ..addRRect(RRect.fromRectAndRadius(
        Rect.fromLTWH(x + w * 0.13, y + h * 0.60, w * 0.31, h * 0.40),
        Radius.circular(w * 0.06),
      ))
      ..addRRect(RRect.fromRectAndRadius(
        Rect.fromLTWH(x + w * 0.56, y + h * 0.60, w * 0.31, h * 0.40),
        Radius.circular(w * 0.06),
      ));
    _ghostHalo.color = Colors.black.withValues(alpha: 0.35 * a);
    canvas.drawPath(body, _ghostHalo);
    _ghostFill.color = Colors.white.withValues(alpha: 0.30 * a);
    canvas.drawPath(body, _ghostFill);
    _ghostLine.color = Colors.white.withValues(alpha: 0.95 * a);
    canvas.drawPath(body, _ghostLine);
  }

  // ── Capa 2: entrenador de gesto ────────────────────────────────────────────

  /// Tarjeta con el rótulo y el dedo que hace el gesto. Se coloca bajo el
  /// horizonte pero por encima del punto más alto del salto, para no tapar ni
  /// el fantasma ni los obstáculos congelados delante del corredor.
  void _renderCoach(Canvas canvas, double opacity) {
    final screen = game.size;
    final cardW = min(screen.x * 0.84, 330.0);
    final label = _labelPainter(cardW - 2 * _cardPad);
    final cardH = _cardPad + label.height + _cardGap + _demoHeight + _cardPad;
    final jumpApex = game.playerBaseY -
        PlayerComponent.bodyHeight -
        PlayerComponent.jumpLift;
    final top = max(8.0, jumpApex - 14 - cardH);
    final card = Rect.fromLTWH((screen.x - cardW) / 2, top, cardW, cardH);

    // Todo el entrenador se funde de una vez en una capa: así el texto y el
    // emoji (que no admiten alfa por color) se desvanecen con el resto.
    final faded = opacity < 1;
    if (faded) {
      _layer.color = Colors.black.withValues(alpha: opacity);
      canvas.saveLayer(card.inflate(4), _layer);
    }

    final rrect = RRect.fromRectAndRadius(card, const Radius.circular(18));
    canvas.drawRRect(rrect, _cardFill);
    canvas.drawRRect(rrect, _cardBorder);
    label.paint(
      canvas,
      Offset(card.left + (cardW - label.width) / 2, card.top + _cardPad),
    );
    _renderSwipeDemo(
      canvas,
      Rect.fromLTWH(
        card.left,
        card.top + _cardPad + label.height + _cardGap,
        cardW,
        _demoHeight,
      ),
    );

    if (faded) canvas.restore();
  }

  /// Un ciclo del gesto: apoyar el dedo (onda), arrastrarlo en la dirección
  /// pedida dejando estela, levantarlo y descansar.
  void _renderSwipeDemo(Canvas canvas, Rect area) {
    final (start, end) = _swipeTrack(area);

    // Guía tenue del recorrido con la punta de flecha al final.
    canvas.drawLine(start, end, _track);
    _drawArrow(canvas, end + _unit(_direction) * 14, _angle(_direction), 0.9,
        scale: 0.55);

    final p = (_t % _swipeCycle) / _swipeCycle;
    if (p >= 0.85) return; // descanso entre repeticiones
    final double travel;
    final double alpha;
    if (p < 0.15) {
      travel = 0;
      alpha = p / 0.15;
    } else if (p < 0.65) {
      final k = (p - 0.15) / 0.5;
      travel = k * k * (3 - 2 * k); // smoothstep: arranca y frena suave
      alpha = 1;
    } else {
      travel = 1;
      alpha = 1 - (p - 0.65) / 0.2;
    }
    final tip = Offset.lerp(start, end, travel)!;

    if (travel > 0) {
      _trail.color = _yellow.withValues(alpha: 0.85 * alpha);
      canvas.drawLine(start, tip, _trail);
    }
    if (p < 0.3) {
      final k = p / 0.3;
      _ripple.color = Colors.white.withValues(alpha: 1 - k);
      canvas.drawCircle(start, 8 + 14 * k, _ripple);
    }
    _touch.color = Colors.white.withValues(alpha: 0.95 * alpha);
    canvas.drawCircle(tip, 9, _touch);

    if (alpha > 0.01) {
      final hand = _handPainter();
      // La yema del 👆 queda arriba, un poco a la izquierda del centro.
      final at = Offset(tip.dx - hand.width * 0.42, tip.dy - hand.height * 0.08);
      _handLayer.color = Colors.black.withValues(alpha: alpha);
      canvas.saveLayer(at & hand.size, _handLayer);
      hand.paint(canvas, at);
      canvas.restore();
    }
  }

  /// Inicio y fin del recorrido del dedo dentro de [area]. El dedo cuelga por
  /// debajo de la yema, así que el recorrido vertical va en la mitad superior.
  (Offset, Offset) _swipeTrack(Rect area) {
    final cx = area.center.dx;
    final high = area.top + 12;
    final low = high + _verticalSwipe;
    const half = _horizontalSwipe / 2;
    final mid = area.top + 26;
    return switch (_direction) {
      HintDirection.up => (Offset(cx, low), Offset(cx, high)),
      HintDirection.down => (Offset(cx, high), Offset(cx, low)),
      HintDirection.left => (Offset(cx + half, mid), Offset(cx - half, mid)),
      HintDirection.right => (Offset(cx - half, mid), Offset(cx + half, mid)),
    };
  }

  TextPainter _labelPainter(double maxWidth) {
    final text = L10n.t(labelKeyFor(_direction));
    final cached = _label;
    if (cached != null && text == _labelText && maxWidth == _labelWidth) {
      return cached;
    }
    cached?.dispose();
    _labelText = text;
    _labelWidth = maxWidth;
    return _label = TextPainter(
      text: TextSpan(text: text, style: _labelStyle),
      textAlign: TextAlign.center,
      textDirection: TextDirection.ltr,
      maxLines: 2,
      ellipsis: '…',
    )..layout(maxWidth: maxWidth);
  }

  TextPainter _handPainter() => _hand ??= TextPainter(
        text: const TextSpan(text: '👆', style: TextStyle(fontSize: 34)),
        textDirection: TextDirection.ltr,
      )..layout();

  TextPainter? _label;
  String? _labelText;
  double _labelWidth = -1;
  TextPainter? _hand;

  static const TextStyle _labelStyle = TextStyle(
    color: Colors.white,
    fontSize: 20,
    fontWeight: FontWeight.w900,
    height: 1.15,
    shadows: [Shadow(color: Colors.black54, blurRadius: 4)],
  );

  // ── Primitivas ─────────────────────────────────────────────────────────────

  static Offset _unit(HintDirection d) => switch (d) {
        HintDirection.left => const Offset(-1, 0),
        HintDirection.right => const Offset(1, 0),
        HintDirection.up => const Offset(0, -1),
        HintDirection.down => const Offset(0, 1),
      };

  static double _angle(HintDirection d) => switch (d) {
        HintDirection.right => 0.0,
        HintDirection.down => pi / 2,
        HintDirection.left => pi,
        HintDirection.up => -pi / 2,
      };

  /// Flecha gruesa amarilla con halo, apuntando según [angle] (0 = derecha).
  void _drawArrow(
    Canvas canvas,
    Offset center,
    double angle,
    double alpha, {
    double scale = 1,
  }) {
    canvas.save();
    canvas.translate(center.dx, center.dy);
    canvas.rotate(angle);
    if (scale != 1) canvas.scale(scale);
    _arrowHalo.color = Colors.black.withValues(alpha: alpha * 0.45);
    canvas.drawPath(_arrowShape, _arrowHalo);
    _arrowFill.color = _yellow.withValues(alpha: alpha);
    canvas.drawPath(_arrowShape, _arrowFill);
    _arrowEdge.color = Colors.white.withValues(alpha: alpha);
    canvas.drawPath(_arrowShape, _arrowEdge);
    canvas.restore();
  }

  void _drawChevronDown(Canvas canvas, Offset center, double alpha) {
    canvas.save();
    canvas.translate(center.dx, center.dy);
    _chevronHalo.color = Colors.black.withValues(alpha: alpha * 0.45);
    canvas.drawPath(_chevronShape, _chevronHalo);
    _chevronLine.color = _yellow.withValues(alpha: alpha);
    canvas.drawPath(_chevronShape, _chevronLine);
    canvas.restore();
  }

  /// Flecha apuntando a +X, centrada en el origen (se rota al dibujarla).
  static final Path _arrowShape = () {
    const s = 26.0;
    return Path()
      ..moveTo(s, 0)
      ..lineTo(s * 0.1, -s * 0.72)
      ..lineTo(s * 0.1, -s * 0.30)
      ..lineTo(-s * 0.85, -s * 0.30)
      ..lineTo(-s * 0.85, s * 0.30)
      ..lineTo(s * 0.1, s * 0.30)
      ..lineTo(s * 0.1, s * 0.72)
      ..close();
  }();

  static final Path _chevronShape = Path()
    ..moveTo(-13, -6)
    ..lineTo(0, 6)
    ..lineTo(13, -6);

  // Paints reutilizados entre frames: solo cambia su color.
  final Paint _arrowHalo = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 6
    ..strokeJoin = StrokeJoin.round;
  final Paint _arrowFill = Paint();
  final Paint _arrowEdge = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 2
    ..strokeJoin = StrokeJoin.round;
  final Paint _chevronHalo = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 8
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round;
  final Paint _chevronLine = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 4.5
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round;
  final Paint _ghostHalo = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 5
    ..strokeJoin = StrokeJoin.round;
  final Paint _ghostFill = Paint();
  final Paint _ghostLine = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 2.5
    ..strokeJoin = StrokeJoin.round;
  final Paint _streak = Paint()
    ..strokeWidth = 3
    ..strokeCap = StrokeCap.round;
  final Paint _cardFill = Paint()..color = const Color(0x99000000);
  final Paint _cardBorder = Paint()
    ..color = _yellow
    ..style = PaintingStyle.stroke
    ..strokeWidth = 3;
  final Paint _track = Paint()
    ..color = const Color(0x38FFFFFF)
    ..strokeWidth = 12
    ..strokeCap = StrokeCap.round;
  final Paint _trail = Paint()
    ..strokeWidth = 10
    ..strokeCap = StrokeCap.round;
  final Paint _ripple = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 3;
  final Paint _touch = Paint();
  final Paint _layer = Paint();
  final Paint _handLayer = Paint();
}
