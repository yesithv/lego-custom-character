import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import '../l10n/app_localizations.dart';

/// Pantalla que sustituye a la app cuando los datos locales del jugador no se
/// pueden leer al arrancar (ver `StorageStartupException`).
///
/// En vez de quedarse en negro, ofrece **Reintentar** y, si se sabe qué cajas
/// fallaron, **Restablecer datos dañados** (tras confirmación: es destructivo).
class StartupErrorApp extends StatelessWidget {
  final Future<void> Function() onRetry;

  /// Borra las cajas dañadas y vuelve a arrancar. `null` si no hay nada
  /// concreto que restablecer (error de arranque no relacionado con datos).
  final Future<void> Function()? onReset;

  const StartupErrorApp({super.key, required this.onRetry, this.onReset});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      localizationsDelegates: const [
        AppLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      supportedLocales: AppLocalizations.supportedLocales,
      localeListResolutionCallback: (deviceLocales, supported) =>
          Locale(AppLocalizations.resolveLanguage(deviceLocales)),
      home: _StartupErrorPage(onRetry: onRetry, onReset: onReset),
    );
  }
}

class _StartupErrorPage extends StatefulWidget {
  final Future<void> Function() onRetry;
  final Future<void> Function()? onReset;
  const _StartupErrorPage({required this.onRetry, this.onReset});

  @override
  State<_StartupErrorPage> createState() => _StartupErrorPageState();
}

class _StartupErrorPageState extends State<_StartupErrorPage> {
  bool _working = false;

  Future<void> _run(Future<void> Function() action) async {
    setState(() => _working = true);
    try {
      await action();
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }

  Future<void> _confirmReset(Future<void> Function() reset) async {
    final l10n = context.l10n;
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        content: Text(l10n.tr('startup_reset_confirm')),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(l10n.tr('cancel')),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(l10n.tr('startup_reset')),
          ),
        ],
      ),
    );
    if (ok == true && mounted) await _run(reset);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final reset = widget.onReset;
    return Scaffold(
      backgroundColor: const Color(0xFF063574),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.sd_card_alert_outlined,
                    size: 56, color: Colors.white),
                const SizedBox(height: 16),
                Text(
                  l10n.tr('startup_error_title'),
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 20,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  l10n.tr('startup_error_body'),
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Colors.white70, fontSize: 14),
                ),
                const SizedBox(height: 24),
                if (_working)
                  const CircularProgressIndicator(color: Colors.white)
                else ...[
                  ElevatedButton(
                    onPressed: () => _run(widget.onRetry),
                    child: Text(l10n.tr('startup_retry')),
                  ),
                  if (reset != null) ...[
                    const SizedBox(height: 8),
                    TextButton(
                      onPressed: () => _confirmReset(reset),
                      child: Text(
                        l10n.tr('startup_reset'),
                        style: const TextStyle(color: Colors.white70),
                      ),
                    ),
                  ],
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
