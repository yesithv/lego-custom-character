import 'package:flutter/material.dart';

import '../l10n/app_localizations.dart';

/// Campo de texto estándar de la app: **el teclado nunca se queda abierto**.
///
/// En Android/iOS nativos, Flutter no le quita el foco a un `TextField` cuando
/// se toca fuera de él con el dedo (convención de plataforma), y en la web
/// móvil depende del navegador. En una app para niños eso deja el teclado
/// tapando la pantalla sin una forma evidente de cerrarlo. Este campo lo cierra:
///  - al tocar en cualquier otro punto de la pantalla. El toque **no** se
///    consume: con uno solo se cierra el teclado y se activa lo tocado (una
///    pestaña, una opción, un botón…);
///  - con la tecla de acción del teclado cuando es [TextInputAction.done]
///    ("Listo", la acción por defecto);
///  - con un botón ✓ que aparece dentro del campo mientras se escribe
///    (ver [showDoneButton]).
///
/// Úsalo en lugar de `TextField` para cualquier entrada de texto de la app.
class AppTextField extends StatefulWidget {
  final TextEditingController? controller;

  /// Si es null, el campo crea y libera su propio [FocusNode]. Uno externo
  /// nunca se libera aquí: su dueño es quien lo pasa.
  final FocusNode? focusNode;

  final InputDecoration decoration;
  final TextStyle? style;
  final int? maxLength;
  final TextInputAction textInputAction;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;

  /// Muestra el botón ✓ (cerrar teclado) mientras el campo tiene el foco.
  /// Mientras se ve, sustituye al `suffixIcon` de [decoration].
  final bool showDoneButton;

  /// Color del icono ✓. Verde por defecto: se lee como "listo" sin texto.
  final Color doneButtonColor;

  const AppTextField({
    super.key,
    this.controller,
    this.focusNode,
    this.decoration = const InputDecoration(),
    this.style,
    this.maxLength,
    this.textInputAction = TextInputAction.done,
    this.onChanged,
    this.onSubmitted,
    this.showDoneButton = true,
    this.doneButtonColor = const Color(0xFF43A047),
  });

  @override
  State<AppTextField> createState() => _AppTextFieldState();
}

class _AppTextFieldState extends State<AppTextField> {
  FocusNode? _ownedFocusNode;

  FocusNode get _focusNode =>
      widget.focusNode ?? (_ownedFocusNode ??= FocusNode());

  @override
  void dispose() {
    _ownedFocusNode?.dispose();
    super.dispose();
  }

  void _dismissKeyboard() => _focusNode.unfocus();

  void _handleSubmitted(String value) {
    widget.onSubmitted?.call(value);
    if (widget.textInputAction == TextInputAction.done) _dismissKeyboard();
  }

  @override
  Widget build(BuildContext context) {
    final focusNode = _focusNode;
    return ListenableBuilder(
      listenable: focusNode,
      builder: (context, _) {
        final showDone = widget.showDoneButton && focusNode.hasFocus;
        return TextField(
          controller: widget.controller,
          focusNode: focusNode,
          maxLength: widget.maxLength,
          style: widget.style,
          textInputAction: widget.textInputAction,
          onChanged: widget.onChanged,
          onSubmitted: _handleSubmitted,
          onTapOutside: (_) => _dismissKeyboard(),
          decoration: showDone
              ? widget.decoration.copyWith(
                  suffixIcon: _DoneButton(
                    color: widget.doneButtonColor,
                    onPressed: _dismissKeyboard,
                  ),
                  suffixIconConstraints: const BoxConstraints(
                    minWidth: _DoneButton.size,
                    minHeight: _DoneButton.size,
                  ),
                )
              : widget.decoration,
        );
      },
    );
  }
}

/// Botón ✓ que cierra el teclado.
class _DoneButton extends StatelessWidget {
  /// Área táctil (mínimo recomendado en iOS): cómoda para dedos de niños sin
  /// hacer crecer apenas un campo compacto (`isDense`).
  static const double size = 44;

  final Color color;
  final VoidCallback onPressed;

  const _DoneButton({required this.color, required this.onPressed});

  @override
  Widget build(BuildContext context) {
    return IconButton(
      tooltip: context.l10n.tr('keyboard_done'),
      onPressed: onPressed,
      color: color,
      iconSize: 28,
      padding: EdgeInsets.zero,
      constraints: const BoxConstraints.tightFor(width: size, height: size),
      icon: const Icon(Icons.check_circle_rounded),
    );
  }
}
