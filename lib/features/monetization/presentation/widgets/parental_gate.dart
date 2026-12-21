import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../../../core/l10n/app_localizations.dart';
import '../../../../core/services/ui_feedback.dart';

/// Compuerta parental.
///
/// **Obligatoria** antes de cualquier compra o enlace externo en un producto
/// para niños (requisito de App Store Kids y Google Play Designed for Families).
///
/// Dicta un número de [digits] cifras **en palabras** ("cuatro, nueve, dos")
/// que hay que teclear en un teclado numérico. Sin opciones entre las que
/// adivinar, y tras [maxAttempts] fallos se bloquea [lockDuration]. El bloqueo
/// es de la app entera (no del diálogo): cerrarlo y volver a abrirlo no lo
/// levanta.
///
/// Uso:
/// ```dart
/// if (await ParentalGate.show(context)) { /* continuar con la compra */ }
/// ```
class ParentalGate {
  const ParentalGate._();

  /// Cifras del número dictado.
  static const int digits = 3;

  /// Fallos seguidos que bloquean la compuerta.
  static const int maxAttempts = 3;

  /// Duración del bloqueo tras [maxAttempts] fallos.
  static const Duration lockDuration = Duration(seconds: 60);

  /// Reloj (inyectable en tests para no esperar el bloqueo real).
  @visibleForTesting
  static DateTime Function() clock = DateTime.now;

  static int _failures = 0;
  static DateTime? _lockedUntil;

  /// Restablece el estado global (solo para tests).
  @visibleForTesting
  static void resetForTest() {
    _failures = 0;
    _lockedUntil = null;
    clock = DateTime.now;
  }

  /// Segundos que quedan de bloqueo (0 si no está bloqueada).
  static int get _lockSecondsLeft {
    final until = _lockedUntil;
    if (until == null) return 0;
    final left = until.difference(clock());
    if (left <= Duration.zero) {
      _lockedUntil = null;
      return 0;
    }
    return (left.inMilliseconds / 1000).ceil();
  }

  /// Genera las cifras del reto (la primera nunca es 0, para que se lea como
  /// un número de [digits] cifras).
  static List<int> challengeDigits(Random rng) => [
        1 + rng.nextInt(9),
        for (var i = 1; i < digits; i++) rng.nextInt(10),
      ];

  /// Muestra la compuerta y resuelve `true` si se supera, `false` si se
  /// cancela. [random] solo se inyecta en tests.
  static Future<bool> show(BuildContext context, {Random? random}) async {
    final result = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _ParentalGateDialog(random: random ?? Random()),
    );
    return result ?? false;
  }
}

class _ParentalGateDialog extends StatefulWidget {
  final Random random;
  const _ParentalGateDialog({required this.random});

  @override
  State<_ParentalGateDialog> createState() => _ParentalGateDialogState();
}

class _ParentalGateDialogState extends State<_ParentalGateDialog> {
  late List<int> _challenge;
  final List<int> _entered = [];
  bool _wrong = false;
  Timer? _lockTicker;

  @override
  void initState() {
    super.initState();
    _challenge = ParentalGate.challengeDigits(widget.random);
    if (ParentalGate._lockSecondsLeft > 0) _startLockTicker();
  }

  @override
  void dispose() {
    _lockTicker?.cancel();
    super.dispose();
  }

  bool get _locked => ParentalGate._lockSecondsLeft > 0;

  /// Refresca la cuenta atrás del bloqueo cada segundo y, al terminar, ofrece
  /// un reto nuevo.
  void _startLockTicker() {
    _lockTicker?.cancel();
    _lockTicker = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) return;
      if (!_locked) {
        t.cancel();
        _lockTicker = null;
        setState(() {
          _wrong = false;
          _entered.clear();
          _challenge = ParentalGate.challengeDigits(widget.random);
        });
      } else {
        setState(() {});
      }
    });
  }

  void _press(int digit) {
    if (_locked || _entered.length >= ParentalGate.digits) return;
    setState(() => _entered.add(digit));
    if (_entered.length == ParentalGate.digits) _check();
  }

  void _delete() {
    if (_locked || _entered.isEmpty) return;
    setState(() => _entered.removeLast());
  }

  void _check() {
    if (listEquals(_entered, _challenge)) {
      ParentalGate._failures = 0;
      Navigator.of(context).pop(true);
      return;
    }
    ParentalGate._failures++;
    final lock = ParentalGate._failures >= ParentalGate.maxAttempts;
    if (lock) {
      ParentalGate._failures = 0;
      ParentalGate._lockedUntil =
          ParentalGate.clock().add(ParentalGate.lockDuration);
    }
    setState(() {
      _wrong = true;
      _entered.clear();
      _challenge = ParentalGate.challengeDigits(widget.random);
    });
    if (lock) _startLockTicker();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final words =
        _challenge.map((d) => l10n.tr('digit_word_$d')).join(', ');
    final secondsLeft = ParentalGate._lockSecondsLeft;
    final attemptsLeft = ParentalGate.maxAttempts - ParentalGate._failures;

    return AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      title: Row(
        children: [
          const ExcludeSemantics(child: Text('🔒', style: TextStyle(fontSize: 20))),
          const SizedBox(width: 8),
          Expanded(child: Text(l10n.tr('parental_title'))),
        ],
      ),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: secondsLeft > 0
              ? [
                  Text(
                    l10n.trp('parental_locked', {'s': secondsLeft}),
                    key: const Key('parental_locked'),
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                        color: Colors.red, fontWeight: FontWeight.w700),
                  ),
                ]
              : [
                  Text(
                    l10n.tr('parental_prompt'),
                    style: const TextStyle(fontSize: 13, color: Colors.black54),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    words,
                    key: const Key('parental_words'),
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                        fontSize: 22, fontWeight: FontWeight.w900),
                  ),
                  const SizedBox(height: 12),
                  _EnteredDigits(count: _entered.length),
                  if (_wrong) ...[
                    const SizedBox(height: 8),
                    Text(
                      '${l10n.tr('parental_wrong')} '
                      '${l10n.trp('parental_attempts_left', {'n': attemptsLeft})}',
                      style: const TextStyle(color: Colors.red, fontSize: 12),
                      textAlign: TextAlign.center,
                    ),
                  ],
                  const SizedBox(height: 12),
                  _Keypad(
                    onDigit: _press,
                    onDelete: _delete,
                    deleteLabel: l10n.tr('parental_delete'),
                  ),
                ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: UiFeedback.wrap(() => Navigator.of(context).pop(false)),
          child: Text(l10n.tr('cancel')),
        ),
      ],
    );
  }
}

/// Casillas que muestran cuántas cifras se han tecleado (sin revelarlas).
class _EnteredDigits extends StatelessWidget {
  final int count;
  const _EnteredDigits({required this.count});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        for (var i = 0; i < ParentalGate.digits; i++)
          Container(
            width: 18,
            height: 18,
            margin: const EdgeInsets.symmetric(horizontal: 6),
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: i < count ? Colors.black87 : Colors.transparent,
              border: Border.all(color: Colors.black54, width: 2),
            ),
          ),
      ],
    );
  }
}

/// Teclado numérico 3×4 (1–9, borrar, 0).
class _Keypad extends StatelessWidget {
  final ValueChanged<int> onDigit;
  final VoidCallback onDelete;
  final String deleteLabel;

  const _Keypad({
    required this.onDigit,
    required this.onDelete,
    required this.deleteLabel,
  });

  Widget _digit(int d) => Padding(
        padding: const EdgeInsets.all(4),
        child: SizedBox(
          width: 64,
          height: 52,
          child: ElevatedButton(
            key: Key('parental_key_$d'),
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFFFD700),
              foregroundColor: Colors.black87,
              padding: EdgeInsets.zero,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            onPressed: UiFeedback.wrap(() => onDigit(d)),
            child: Text(
              '$d',
              style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
            ),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    Row row(List<Widget> children) =>
        Row(mainAxisSize: MainAxisSize.min, children: children);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        row([_digit(1), _digit(2), _digit(3)]),
        row([_digit(4), _digit(5), _digit(6)]),
        row([_digit(7), _digit(8), _digit(9)]),
        row([
          Padding(
            padding: const EdgeInsets.all(4),
            child: SizedBox(
              width: 64,
              height: 52,
              child: IconButton(
                key: const Key('parental_key_del'),
                tooltip: deleteLabel,
                onPressed: UiFeedback.wrap(onDelete),
                icon: const Icon(Icons.backspace_outlined),
              ),
            ),
          ),
          _digit(0),
          const SizedBox(width: 72, height: 60),
        ]),
      ],
    );
  }
}
