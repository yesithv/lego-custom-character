import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../test_mode/test_mode.dart';
import '../../features/character_editor/domain/entities/character.dart';
import '../../features/character_editor/domain/entities/preset_characters.dart';
import '../../features/character_editor/presentation/pages/character_editor_page.dart';
import '../../features/character_editor/presentation/pages/character_gallery_page.dart';
import '../../features/character_editor/presentation/pages/preset_gallery_page.dart';
import '../../features/economy/presentation/pages/daily_roulette_page.dart';
import '../../features/economy/presentation/pages/wallet_page.dart';
import '../../features/analytics/presentation/pages/analytics_debug_page.dart';
import '../../features/home/presentation/pages/home_page.dart';
import '../../features/monetization/presentation/pages/gem_store_page.dart';
import '../../features/monetization/presentation/pages/store_page.dart';
import '../../features/ranking/presentation/pages/ranking_page.dart';
import '../../features/runner/presentation/pages/pre_run_page.dart';
import '../../features/runner/presentation/pages/runner_page.dart';
import '../../features/runner/presentation/pages/world_selection_page.dart';

class AppRouter {
  /// Rutas que se construyen a partir de `extra` (datos en memoria que se
  /// pierden al recargar la página o al abrir la URL directamente).
  static bool _needsExtra(String location) =>
      location == '/pre-run' ||
      location == '/runner' ||
      location.startsWith('/ranking/');

  /// Reglas de redirección, separadas del [GoRouter] para poder probarlas.
  ///
  /// - Rutas que dependen de `extra` sin él (recarga en web, enlace directo)
  ///   → inicio, en vez de una pantalla de error por un cast de `null`.
  /// - Herramientas de depuración (`/debug/…`) solo si [debugToolsAvailable]
  ///   (debug/profile o modo de prueba habilitado); en la build de tienda
  ///   llevan al inicio.
  @visibleForTesting
  static String? redirectFor({
    required String location,
    required Object? extra,
    required bool debugToolsAvailable,
  }) {
    if (_needsExtra(location) && extra == null) return '/';
    if (location.startsWith('/debug/') && !debugToolsAvailable) return '/';
    return null;
  }

  static final GoRouter router = GoRouter(
    initialLocation: '/',
    errorBuilder: (context, state) => const HomePage(),
    redirect: (context, state) => redirectFor(
      location: state.matchedLocation,
      extra: state.extra,
      debugToolsAvailable: TestMode.instance.isAvailable,
    ),
    routes: [
      GoRoute(
        path: '/',
        name: 'home',
        builder: (context, state) => const HomePage(),
      ),
      GoRoute(
        path: '/gallery',
        name: 'gallery',
        builder: (context, state) => const CharacterGalleryPage(),
      ),
      GoRoute(
        path: '/editor',
        name: 'editor-new',
        builder: (context, state) =>
            CharacterEditorPage(preset: state.extra as PresetCharacter?),
      ),
      GoRoute(
        path: '/presets',
        name: 'presets',
        builder: (context, state) => const PresetGalleryPage(),
      ),
      GoRoute(
        path: '/editor/:id',
        name: 'editor-edit',
        builder: (context, state) =>
            CharacterEditorPage(characterId: state.pathParameters['id']),
      ),
      GoRoute(
        path: '/worlds',
        name: 'worlds',
        builder: (context, state) => WorldSelectionPage(
          selectedCharacterId: state.uri.queryParameters['character'],
        ),
      ),
      GoRoute(
        path: '/roulette',
        name: 'roulette',
        builder: (context, state) => const DailyRoulettePage(),
      ),
      GoRoute(
        path: '/wallet',
        name: 'wallet',
        builder: (context, state) => const WalletPage(),
      ),
      GoRoute(
        path: '/store',
        name: 'store',
        builder: (context, state) => const StorePage(),
      ),
      GoRoute(
        path: '/gems',
        name: 'gems',
        builder: (context, state) => const GemStorePage(),
      ),
      GoRoute(
        path: '/debug/analytics',
        name: 'analytics-debug',
        builder: (context, state) => const AnalyticsDebugPage(),
      ),
      GoRoute(
        path: '/pre-run',
        name: 'pre-run',
        builder: (context, state) {
          final extra = state.extra as Map<String, dynamic>;
          return PreRunPage(
            character: extra['character'] as Character,
            worldId: extra['worldId'] as String,
            worldName: extra['worldName'] as String,
            worldEmoji: extra['worldEmoji'] as String,
            worldColor: extra['worldColor'] as Color,
          );
        },
      ),
      GoRoute(
        path: '/runner',
        name: 'runner',
        builder: (context, state) {
          final extra = state.extra as Map<String, dynamic>;
          return RunnerPage(
            character: extra['character'] as Character,
            worldId: extra['worldId'] as String,
            worldName: extra['worldName'] as String,
            worldEmoji: extra['worldEmoji'] as String,
            worldColor: extra['worldColor'] as Color,
            musicAsset: extra['musicAsset'] as String?,
          );
        },
      ),
      GoRoute(
        path: '/ranking/:worldId',
        name: 'ranking',
        builder: (context, state) {
          final extra = state.extra as Map<String, dynamic>;
          return RankingPage(
            worldId: state.pathParameters['worldId']!,
            worldName: extra['worldName'] as String,
            worldEmoji: extra['worldEmoji'] as String,
            worldColor: extra['worldColor'] as Color,
          );
        },
      ),
    ],
  );
}
