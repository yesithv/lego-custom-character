import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:get_it/get_it.dart';
import 'package:hive_flutter/hive_flutter.dart';

import '../error/error_reporting.dart';
import 'storage_bootstrap.dart';

import '../../features/character_editor/data/datasources/character_local_datasource.dart';
import '../../features/character_editor/data/models/character_model.dart';
import '../../features/character_editor/data/repositories/character_repository_impl.dart';
import '../../features/character_editor/domain/repositories/character_repository.dart';
import '../../features/character_editor/domain/usecases/delete_character.dart';
import '../../features/character_editor/domain/usecases/get_all_characters.dart';
import '../../features/character_editor/domain/usecases/save_character.dart';
import '../../features/analytics/data/datasources/analytics_local_datasource.dart';
import '../../features/analytics/data/local_analytics_service.dart';
import '../../features/analytics/data/models/analytics_event_model.dart';
import '../../features/analytics/domain/analytics_service.dart';
import '../../features/character_editor/presentation/bloc/character_editor_bloc.dart';
import '../../features/economy/data/datasources/wallet_local_datasource.dart';
import '../../features/economy/data/models/wallet_model.dart';
import '../../features/economy/data/repositories/wallet_repository_impl.dart';
import '../../features/economy/domain/repositories/wallet_repository.dart';
import '../../features/economy/domain/usecases/claim_daily_roulette.dart';
import '../../features/economy/domain/usecases/earn_coins.dart';
import '../../features/economy/domain/usecases/open_chest.dart';
import '../../features/economy/domain/usecases/record_run.dart';
import '../../features/economy/domain/usecases/unlock_part.dart';
import '../../features/economy/presentation/bloc/wallet_bloc.dart';
import '../../features/missions/data/datasources/mission_local_datasource.dart';
import '../../features/missions/data/repositories/mission_repository_impl.dart';
import '../../features/missions/domain/repositories/mission_repository.dart';
import '../../features/missions/presentation/bloc/mission_bloc.dart';
import '../../features/monetization/data/datasources/store_local_datasource.dart';
import '../../features/monetization/data/models/entitlements_model.dart';
import '../../features/monetization/data/repositories/in_app_purchase_store_repository.dart';
import '../../features/monetization/data/repositories/stub_store_repository.dart';
import '../../features/monetization/domain/repositories/store_repository.dart';
import '../../features/monetization/domain/usecases/reconcile_owned_content.dart';
import '../../features/ranking/data/models/score_model.dart';
import '../../features/ranking/data/repositories/score_local_repository.dart';
import '../../features/ranking/domain/repositories/score_repository.dart';
import '../../features/ranking/presentation/bloc/ranking_bloc.dart';

final sl = GetIt.instance;

/// Cajas que se pueden borrar sin preguntar si están dañadas (solo analítica
/// local; nada del progreso ni de las compras del jugador).
const Set<String> disposableBoxes = {'analytics_events', 'analytics_meta'};

/// Borra del disco las cajas [names] (opción "Restablecer datos" de la
/// pantalla de error de arranque, siempre tras confirmación del jugador).
Future<void> deleteBoxes(List<String> names) async {
  for (final name in names) {
    await Hive.deleteBoxFromDisk(name);
  }
}

void _registerAdapter<T>(TypeAdapter<T> adapter) {
  // Idempotente: el arranque puede repetirse ("Reintentar") en el mismo proceso.
  if (!Hive.isAdapterRegistered(adapter.typeId)) Hive.registerAdapter(adapter);
}

/// Prepara Hive y registra las dependencias. Lanza [StorageStartupException]
/// si alguna caja con datos del jugador no se puede abrir.
Future<void> initDependencies() async {
  await Hive.initFlutter();

  // Register adapters
  _registerAdapter(CharacterModelAdapter());
  _registerAdapter(CharacterAppearanceModelAdapter());
  _registerAdapter(WalletModelAdapter());
  _registerAdapter(ScoreModelAdapter());
  _registerAdapter(EntitlementsModelAdapter());
  _registerAdapter(AnalyticsEventModelAdapter());

  // Las cajas se abren EN PARALELO, no una detrás de otra.
  //
  // Cada `openBox` lee su archivo de disco y deserializa el contenido.
  // Encadenarlas con `await` sumaba las siete latencias; en paralelo se paga
  // solo la de la más lenta, porque la E/S de Dart va a su propio pool de
  // hilos. Es tiempo que el jugador ve como pantalla en negro antes del primer
  // frame, así que cuenta.
  //
  // Se abren todas aquí a propósito, sin diferir ninguna: los datasources
  // resuelven su caja con `Hive.box(...)` al construirse, y eso lanza si la
  // caja aún no está abierta. Abrirlas más tarde obligaría a que cada
  // registro perezoso supiera esperar, y el ahorro no lo justifica: son
  // archivos pequeños y acotados (ver la poda de `scores` y de
  // `analytics_events`).
  //
  // `openStorage` (storage_bootstrap.dart) añade la recuperación: la analítica
  // dañada se recrea sola y las cajas del jugador que fallen se informan juntas.
  await openStorage(
    openers: {
      'characters': () => Hive.openBox<CharacterModel>('characters'),
      'wallet': () => Hive.openBox<WalletModel>('wallet'),
      'missions': () => Hive.openBox<String>('missions'),
      'scores': () => Hive.openBox<ScoreModel>('scores'),
      'entitlements': () => Hive.openBox<EntitlementsModel>('entitlements'),
      'analytics_events': () =>
          Hive.openBox<AnalyticsEventModel>('analytics_events'),
      'analytics_meta': () => Hive.openBox<dynamic>('analytics_meta'),
    },
    disposable: disposableBoxes,
    deleteBox: Hive.deleteBoxFromDisk,
    onError: (error, stack, box) =>
        reportError(error, stack, context: 'hive:$box'),
  );

  // El arranque puede repetirse tras un error ("Reintentar"): se parte de un
  // contenedor limpio para no registrar dos veces.
  await sl.reset();

  // ── Character ─────────────────────────────────────────────────────────────
  sl.registerLazySingleton<CharacterLocalDatasource>(
    () => CharacterLocalDatasourceImpl(Hive.box('characters')),
  );
  sl.registerLazySingleton<CharacterRepository>(
    () => CharacterRepositoryImpl(sl()),
  );
  sl.registerLazySingleton(() => SaveCharacter(sl()));
  sl.registerLazySingleton(() => GetAllCharacters(sl()));
  sl.registerLazySingleton(() => DeleteCharacter(sl()));
  sl.registerFactory(
    () => CharacterEditorBloc(
      saveCharacter: sl(),
      getAllCharacters: sl(),
      deleteCharacter: sl(),
    ),
  );

  // ── Economy ───────────────────────────────────────────────────────────────
  sl.registerLazySingleton<WalletLocalDatasource>(
    () => WalletLocalDatasourceImpl(Hive.box('wallet')),
  );
  sl.registerLazySingleton<WalletRepository>(
    () => WalletRepositoryImpl(sl()),
  );
  sl.registerLazySingleton(() => EarnCoins(sl()));
  sl.registerLazySingleton(() => ClaimDailyRoulette(sl()));
  sl.registerLazySingleton(() => OpenChest(sl()));
  sl.registerLazySingleton(() => RecordRun(sl()));
  sl.registerLazySingleton(() => UnlockPart(sl()));
  sl.registerFactory(
    () => WalletBloc(
      repository: sl(),
      earnCoins: sl(),
      claimDailyRoulette: sl(),
      openChest: sl(),
      recordRun: sl(),
      unlockPart: sl(),
    ),
  );

  // ── Missions ──────────────────────────────────────────────────────────────
  sl.registerLazySingleton<MissionLocalDatasource>(
    () => MissionLocalDatasourceImpl(Hive.box('missions')),
  );
  sl.registerLazySingleton<MissionRepository>(
    () => MissionRepositoryImpl(sl()),
  );
  sl.registerFactory(
    () => MissionBloc(repository: sl()),
  );

  // ── Ranking ───────────────────────────────────────────────────────────────
  // Swap ScoreLocalRepository → FirebaseScoreRepository here to go online.
  sl.registerLazySingleton<ScoreRepository>(
    () => ScoreLocalRepository(Hive.box('scores')),
  );
  sl.registerFactory(
      () => RankingBloc(repository: sl(), characterRepository: sl()));

  // ── Monetización ──────────────────────────────────────────────────────────
  // Pagos REALES en móvil (Google Play Billing / StoreKit) y simulados en web.
  //
  // El adaptador de `in_app_purchase` solo existe en iOS/Android, así que en la
  // demo web se sigue usando el stub: la tienda se puede recorrer y probar sin
  // cobrar nada. Requisito en móvil: tener los productos dados de alta en la
  // consola con los mismos IDs que `storeCatalog` (`vip_monthly`, `gems_small`,
  // `gems_medium`, `bundle_starter`); si falta uno, la compra devuelve
  // "producto no encontrado" en lugar de romper la app.
  //
  // El estado (gemas, VIP, poseídos) se guarda SOLO en el dispositivo: la app
  // es autónoma, no hay servidor que valide recibos. Ver README (MVP v1).
  sl.registerLazySingleton<StoreLocalDatasource>(
    () => StoreLocalDatasourceImpl(Hive.box('entitlements')),
  );

  // Pago real en móvil, simulado en web.
  //
  // `in_app_purchase` solo tiene implementación en iOS y Android: en web no
  // existe `InAppPurchase.instance`, así que el adaptador real ni se instancia
  // y la demo web sigue funcionando con el stub. La compuerta es kIsWeb, no un
  // import condicional, porque el paquete se resuelve igual en todas las
  // plataformas y lo único que hay que evitar es *usarlo* en el navegador.
  //
  // Para que las compras funcionen de verdad hacen falta, además de este
  // registro: proyecto nativo Android/iOS, y los productos dados de alta en
  // Google Play Console y App Store Connect con los MISMOS ids que
  // `storeCatalog` (ver docs/COMPRAS_REALES.md).
  sl.registerLazySingleton<StoreRepository>(
    () => kIsWeb
        ? StubStoreRepository(sl())
        : InAppPurchaseStoreRepository(sl()),
  );
  sl.registerLazySingleton(
    () => ReconcileOwnedContent(store: sl(), wallet: sl()),
  );

  // ── Analítica (first-party, local) ────────────────────────────────────────
  // Envolver/añadir un sink remoto propio aquí para métricas agregadas.
  sl.registerLazySingleton<AnalyticsLocalDatasource>(
    () => AnalyticsLocalDatasourceImpl(
      events: Hive.box<AnalyticsEventModel>('analytics_events'),
      meta: Hive.box<dynamic>('analytics_meta'),
    ),
  );
  sl.registerLazySingleton<AnalyticsService>(
    () => LocalAnalyticsService(sl()),
  );
}
