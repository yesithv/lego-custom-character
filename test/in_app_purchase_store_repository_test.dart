import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:in_app_purchase/in_app_purchase.dart';
import 'package:mocktail/mocktail.dart';
import 'package:run_for_win/features/economy/data/datasources/wallet_local_datasource.dart';
import 'package:run_for_win/features/economy/data/models/wallet_model.dart';
import 'package:run_for_win/features/economy/data/repositories/wallet_repository_impl.dart';
import 'package:run_for_win/features/monetization/data/datasources/store_local_datasource.dart';
import 'package:run_for_win/features/monetization/data/models/entitlements_model.dart';
import 'package:run_for_win/features/monetization/data/repositories/in_app_purchase_store_repository.dart';
import 'package:run_for_win/features/monetization/data/repositories/stub_store_repository.dart';
import 'package:run_for_win/features/monetization/domain/entities/store_product.dart';
import 'package:run_for_win/features/monetization/domain/usecases/reconcile_owned_content.dart';

class _MockIap extends Mock implements InAppPurchase {}

class _MemStoreDs implements StoreLocalDatasource {
  EntitlementsModel model = EntitlementsModel(
    gems: 0,
    adsRemoved: false,
    subscriptionActive: false,
    ownedProductIds: [],
  );
  @override
  EntitlementsModel get() => model;
  @override
  Future<void> save(EntitlementsModel m) async => model = m;
}

class _MemWalletDs implements WalletLocalDatasource {
  WalletModel model;
  _MemWalletDs(this.model);
  @override
  WalletModel getWallet() => model;
  @override
  Future<void> saveWallet(WalletModel m) async => model = m;
}

StoreProduct _product(String id) => storeCatalog.firstWhere((p) => p.id == id);

ProductDetails _details(String id) => ProductDetails(
      id: id,
      title: id,
      description: id,
      price: r'$0.99',
      rawPrice: 0.99,
      currencyCode: 'USD',
    );

PurchaseDetails _purchase(
  String productId,
  PurchaseStatus status, {
  String? purchaseId = 'GPA.1111-2222',
}) =>
    PurchaseDetails(
      purchaseID: purchaseId,
      productID: productId,
      verificationData: PurchaseVerificationData(
        localVerificationData: 'local',
        serverVerificationData: 'server',
        source: 'google_play',
      ),
      transactionDate: '0',
      status: status,
    )..pendingCompletePurchase = true;

/// Deja que el stream entregue y que [_onPurchases] termine sus `await`.
Future<void> _settle() => Future<void>.delayed(const Duration(milliseconds: 20));

void main() {
  setUpAll(() {
    registerFallbackValue(_purchase('x', PurchaseStatus.pending));
    registerFallbackValue(PurchaseParam(productDetails: _details('x')));
  });

  late _MockIap iap;
  late StreamController<List<PurchaseDetails>> purchases;
  late _MemStoreDs ds;
  late InAppPurchaseStoreRepository repo;

  setUp(() {
    iap = _MockIap();
    purchases = StreamController<List<PurchaseDetails>>.broadcast();
    ds = _MemStoreDs();
    when(() => iap.purchaseStream).thenAnswer((_) => purchases.stream);
    when(() => iap.completePurchase(any())).thenAnswer((_) async {});
    when(() => iap.isAvailable()).thenAnswer((_) async => true);
    when(() => iap.queryProductDetails(any())).thenAnswer((inv) async {
      final ids = inv.positionalArguments.first as Set<String>;
      return ProductDetailsResponse(
        productDetails: ids.map(_details).toList(),
        notFoundIDs: const [],
      );
    });
    when(() => iap.restorePurchases()).thenAnswer((_) async {});
    repo = InAppPurchaseStoreRepository(ds, iap: iap);
  });

  tearDown(() async {
    repo.dispose();
    await purchases.close();
  });

  group('Concesión idempotente por transacción (F-010)', () {
    test('la misma compra entregada dos veces concede las gemas una vez',
        () async {
      final gems = _product('gems_small').gemAmount;
      final p = _purchase('gems_small', PurchaseStatus.purchased);

      purchases.add([p]);
      await _settle();
      purchases.add([p]); // re-entrega (p. ej. tras cerrar la app sin confirmar)
      await _settle();

      expect(ds.model.gems, gems);
      verify(() => iap.completePurchase(any())).called(2);
    });

    test('dos compras distintas del mismo consumible suman ambas', () async {
      final gems = _product('gems_small').gemAmount;
      purchases.add([_purchase('gems_small', PurchaseStatus.purchased,
          purchaseId: 'GPA.A')]);
      await _settle();
      purchases.add([_purchase('gems_small', PurchaseStatus.purchased,
          purchaseId: 'GPA.B')]);
      await _settle();

      expect(ds.model.gems, gems * 2);
    });

    test('la lista de transacciones procesadas se mantiene acotada', () async {
      for (var i = 0; i < 105; i++) {
        purchases.add([_purchase('gems_small', PurchaseStatus.purchased,
            purchaseId: 'GPA.$i')]);
      }
      await _settle();

      expect(ds.model.processedPurchaseIds.length, 100);
      expect(ds.model.processedPurchaseIds.last, 'GPA.104');
    });
  });

  group('La compra nunca deja la UI esperando (F-005)', () {
    test('un error del stream de la tienda resuelve la compra como fallida',
        () async {
      when(() => iap.buyConsumable(
            purchaseParam: any(named: 'purchaseParam'),
            autoConsume: any(named: 'autoConsume'),
          )).thenAnswer((_) async => true);

      final result = repo.buy(_product('gems_small'));
      await _settle();
      purchases.addError(Exception('billing service disconnected'));

      final r = await result.timeout(const Duration(seconds: 1));
      expect(r.success, isFalse);
      expect(r.error, isNotNull);
    });

    test('si la tienda no llega a abrir la compra, falla al instante',
        () async {
      when(() => iap.buyConsumable(
            purchaseParam: any(named: 'purchaseParam'),
            autoConsume: any(named: 'autoConsume'),
          )).thenAnswer((_) async => false);

      final r = await repo
          .buy(_product('gems_small'))
          .timeout(const Duration(seconds: 1));
      expect(r.success, isFalse);
    });

    test('si la tienda lanza al abrir la compra, falla al instante', () async {
      when(() => iap.buyNonConsumable(
              purchaseParam: any(named: 'purchaseParam')))
          .thenThrow(Exception('BillingResponse.developerError'));

      final r = await repo
          .buy(_product('bundle_starter'))
          .timeout(const Duration(seconds: 1));
      expect(r.success, isFalse);
    });

    test('una compra pendiente se resuelve como pending y luego se concede',
        () async {
      when(() => iap.buyConsumable(
            purchaseParam: any(named: 'purchaseParam'),
            autoConsume: any(named: 'autoConsume'),
          )).thenAnswer((_) async => true);

      final result = repo.buy(_product('gems_small'));
      await _settle();
      purchases.add([_purchase('gems_small', PurchaseStatus.pending)]);
      final r = await result.timeout(const Duration(seconds: 1));
      expect(r.pending, isTrue);
      expect(ds.model.gems, 0, reason: 'pendiente: aún no se concede');

      purchases.add([_purchase('gems_small', PurchaseStatus.purchased)]);
      await _settle();
      expect(ds.model.gems, _product('gems_small').gemAmount);
    });
  });

  group('Restaurar compras (F-012)', () {
    test('devuelve el estado DESPUÉS de aplicar lo restaurado', () async {
      when(() => iap.restorePurchases()).thenAnswer((_) async {
        // La tienda contesta por el stream un poco después.
        Timer(const Duration(milliseconds: 30), () {
          purchases.add([_purchase('bundle_starter', PurchaseStatus.restored)]);
        });
      });

      final e = await repo.restorePurchases();

      expect(e.owns('bundle_starter'), isTrue);
    });

    test('si no hay nada que restaurar, termina tras el tope', () async {
      final e = await repo
          .restorePurchases()
          .timeout(InAppPurchaseStoreRepository.restoreTimeout * 2);
      expect(e.ownedProductIds, isEmpty);
    });
  });

  group('Reconciliar packs poseídos con el wallet (F-011)', () {
    final bundle = _product('bundle_starter');

    test('un pack restaurado tras borrar datos recupera sus accesorios',
        () async {
      // Entitlements dicen "poseído", pero el wallet está vacío (datos borrados).
      ds.model = EntitlementsModel(
        gems: 0,
        adsRemoved: false,
        subscriptionActive: false,
        ownedProductIds: ['bundle_starter'],
      );
      final walletDs = _MemWalletDs(WalletModel(
          coins: 0, unlockedParts: [], runStreak: 0, totalCoinsEarned: 0));
      final reconcile = ReconcileOwnedContent(
        store: StubStoreRepository(ds),
        wallet: WalletRepositoryImpl(walletDs),
      );

      final granted = await reconcile();

      expect(granted, bundle.grantsPartIds);
      expect(walletDs.model.unlockedParts, containsAll(bundle.grantsPartIds));
      expect(walletDs.model.coins, 0,
          reason: 'las monedas del pack no se re-entregan');
    });

    test('es idempotente y no toca packs no poseídos', () async {
      final walletDs = _MemWalletDs(WalletModel(
          coins: 0, unlockedParts: [], runStreak: 0, totalCoinsEarned: 0));
      final reconcile = ReconcileOwnedContent(
        store: StubStoreRepository(ds),
        wallet: WalletRepositoryImpl(walletDs),
      );

      expect(await reconcile(), isEmpty, reason: 'pack no poseído');

      ds.model.ownedProductIds.add('bundle_starter');
      expect(await reconcile(), isNotEmpty);
      expect(await reconcile(), isEmpty, reason: 'segunda pasada: nada que hacer');
      expect(
        walletDs.model.unlockedParts.where(bundle.grantsPartIds.contains).length,
        bundle.grantsPartIds.length,
        reason: 'sin duplicados',
      );
    });
  });

  group('Adapter Hive de entitlements (typeId 4, campo 6 nuevo)', () {
    test('un registro antiguo sin transacciones se lee con lista vacía', () {
      // Registro tal como lo escribía la versión anterior: 6 campos (0–5).
      final reader = _ScriptedReader([
        6,
        0, 50,
        1, false,
        2, true,
        3, <String>['bundle_starter'],
        4, null,
        5, 80,
      ]);
      final m = EntitlementsModelAdapter().read(reader);

      expect(m.gems, 50);
      expect(m.subscriptionActive, isTrue);
      expect(m.ownedProductIds, ['bundle_starter']);
      expect(m.processedPurchaseIds, isEmpty);
      // Y se puede añadir a la lista leída (no es una constante inmutable).
      m.processedPurchaseIds.add('GPA.X');
      expect(m.processedPurchaseIds, ['GPA.X']);
    });

    test('escribir y leer conserva las transacciones procesadas', () {
      final original = EntitlementsModel(
        gems: 3,
        adsRemoved: false,
        subscriptionActive: false,
        ownedProductIds: ['gems_small'],
        totalGemsEarned: 3,
        processedPurchaseIds: ['GPA.1', 'GPA.2'],
      );
      final writer = _RecordingWriter();
      EntitlementsModelAdapter().write(writer, original);

      final copy = EntitlementsModelAdapter().read(_ScriptedReader(writer.out));
      expect(copy.processedPurchaseIds, ['GPA.1', 'GPA.2']);
      expect(copy.gems, 3);
      expect(copy.totalGemsEarned, 3);
    });
  });
}

/// Lector que devuelve, en orden, los bytes de cabecera (`readByte`) y los
/// valores (`read`) de un registro Hive ya "decodificado".
class _ScriptedReader extends Fake implements BinaryReader {
  final List<Object?> _items;
  var _i = 0;
  _ScriptedReader(this._items);
  @override
  int readByte() => _items[_i++] as int;
  @override
  dynamic read([int? typeId]) => _items[_i++];
}

/// Escritor que registra lo escrito en el mismo formato que [_ScriptedReader].
class _RecordingWriter extends Fake implements BinaryWriter {
  final out = <Object?>[];
  @override
  void writeByte(int byte) => out.add(byte);
  @override
  void write<T>(T value, {bool writeTypeId = true}) => out.add(value);
}
