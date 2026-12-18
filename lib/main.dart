import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'core/di/injection.dart';
import 'core/di/storage_bootstrap.dart';
import 'core/error/error_reporting.dart';
import 'core/error/startup_error_app.dart';
import 'core/l10n/app_localizations.dart';
import 'core/orientation/portrait_lock.dart';
import 'core/services/audio_service.dart';
import 'core/router/app_router.dart';
import 'core/theme/app_theme.dart';
import 'features/analytics/domain/analytics_service.dart';
import 'features/economy/presentation/bloc/wallet_bloc.dart';
import 'features/economy/presentation/bloc/wallet_event.dart';
import 'features/missions/presentation/bloc/mission_bloc.dart';
import 'features/missions/presentation/bloc/mission_event.dart';
import 'features/monetization/domain/usecases/reconcile_owned_content.dart';
import 'features/ranking/presentation/bloc/ranking_bloc.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  installErrorHandlers();
  await _boot();
}

/// Arranca la app. Si los datos locales no se pueden leer, muestra
/// [StartupErrorApp] (reintentar / restablecer) en vez de una pantalla negra.
/// Se vuelve a llamar desde esa pantalla.
Future<void> _boot() async {
  try {
    // Las dos tareas de arranque son independientes, así que corren a la vez
    // en vez de una detrás de otra: fijar la orientación es una llamada al
    // canal de plataforma y preparar las dependencias es leer disco. Ambas
    // terminan antes de `runApp`, que es lo único que importa del orden.
    //
    // El juego se juega en vertical: si el teléfono está en horizontal al
    // abrir, la pantalla se fuerza a vertical antes del primer frame. Si el
    // canal de plataforma fallara, se sigue igual (no es motivo para no jugar).
    await Future.wait([
      lockPortraitOrientation().catchError((Object error, StackTrace stack) =>
          reportError(error, stack, context: 'orientation')),
      initDependencies(),
    ]);
  } on StorageStartupException catch (e, stack) {
    reportError(e, stack, context: 'startup');
    runApp(StartupErrorApp(
      onRetry: _boot,
      onReset: () async {
        await deleteBoxes(e.boxes);
        await _boot();
      },
    ));
    return;
  } catch (error, stack) {
    reportError(error, stack, context: 'startup');
    runApp(StartupErrorApp(onRetry: _boot));
    return;
  }
  // Repara packs comprados que quedaron sin sus accesorios (app cerrada a mitad
  // de la entrega, compras restauradas tras borrar datos) antes de que el
  // wallet se cargue en la UI. Es idempotente y no bloquea el arranque si falla.
  try {
    await sl<ReconcileOwnedContent>()();
  } catch (error, stack) {
    reportError(error, stack, context: 'reconcile-owned-content');
  }
  // Registra el arranque (sesión + primer uso + día activo).
  sl<AnalyticsService>().startSession();
  // Precarga los efectos de sonido en segundo plano (sin bloquear el arranque)
  // para que la primera reproducción de cada uno no cause un micro-tirón.
  AudioService.instance.preload();
  runApp(const BrixRunApp());
}

class BrixRunApp extends StatelessWidget {
  const BrixRunApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MultiBlocProvider(
      providers: [
        BlocProvider(create: (_) => sl<WalletBloc>()..add(const LoadWallet())),
        BlocProvider(create: (_) => sl<MissionBloc>()..add(const LoadMissions())),
        BlocProvider(create: (_) => sl<RankingBloc>()),
      ],
      child: MaterialApp.router(
        title: 'Run For Win',
        theme: AppTheme.light,
        darkTheme: AppTheme.dark,
        routerConfig: AppRouter.router,
        debugShowCheckedModeBanner: false,
        // En la web móvil el navegador ignora el bloqueo de orientación, así
        // que ahí se tapa el juego con un aviso de "gira el teléfono".
        builder: (context, child) =>
            PortraitGate(child: child ?? const SizedBox.shrink()),
        // Internacionalización: detecta el idioma del dispositivo y carga uno
        // de los soportados; si no hay coincidencia, cae a inglés.
        localizationsDelegates: const [
          AppLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        supportedLocales: AppLocalizations.supportedLocales,
        localeListResolutionCallback: (deviceLocales, supported) =>
            Locale(AppLocalizations.resolveLanguage(deviceLocales)),
      ),
    );
  }
}

