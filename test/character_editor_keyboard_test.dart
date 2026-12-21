import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:run_for_win/core/di/injection.dart';
import 'package:run_for_win/core/l10n/app_localizations.dart';
import 'package:run_for_win/features/character_editor/domain/entities/character.dart';
import 'package:run_for_win/features/character_editor/domain/repositories/character_repository.dart';
import 'package:run_for_win/features/character_editor/domain/usecases/delete_character.dart';
import 'package:run_for_win/features/character_editor/domain/usecases/get_all_characters.dart';
import 'package:run_for_win/features/character_editor/domain/usecases/save_character.dart';
import 'package:run_for_win/features/character_editor/presentation/bloc/character_editor_bloc.dart';
import 'package:run_for_win/features/character_editor/presentation/pages/character_editor_page.dart';
import 'package:run_for_win/features/economy/data/datasources/wallet_local_datasource.dart';
import 'package:run_for_win/features/economy/data/models/wallet_model.dart';
import 'package:run_for_win/features/economy/data/repositories/wallet_repository_impl.dart';
import 'package:run_for_win/features/economy/domain/usecases/claim_daily_roulette.dart';
import 'package:run_for_win/features/economy/domain/usecases/earn_coins.dart';
import 'package:run_for_win/features/economy/domain/usecases/open_chest.dart';
import 'package:run_for_win/features/economy/domain/usecases/record_run.dart';
import 'package:run_for_win/features/economy/domain/usecases/unlock_part.dart';
import 'package:run_for_win/features/economy/presentation/bloc/wallet_bloc.dart';

/// Repositorio de personajes en memoria (sin Hive).
class _FakeCharacterRepo implements CharacterRepository {
  final List<Character> _store = [];

  @override
  Future<List<Character>> getAllCharacters() async => List.of(_store);

  @override
  Future<void> saveCharacter(Character c) async => _store.add(c);

  @override
  Future<void> deleteCharacter(String id) async =>
      _store.removeWhere((c) => c.id == id);

  @override
  Future<Character?> getCharacterById(String id) async =>
      _store.where((c) => c.id == id).firstOrNull;

  @override
  Future<int> getCharacterCount() async => _store.length;
}

/// Billetera vacía en memoria: sin monedas ni piezas, así los accesorios de
/// pago salen bloqueados.
class _FakeWalletDs implements WalletLocalDatasource {
  WalletModel model = WalletModel(
    coins: 0,
    unlockedParts: [],
    runStreak: 0,
    totalCoinsEarned: 0,
  );

  @override
  WalletModel getWallet() => model;

  @override
  Future<void> saveWallet(WalletModel m) async => model = m;
}

WalletBloc _walletBloc() {
  final repo = WalletRepositoryImpl(_FakeWalletDs());
  return WalletBloc(
    repository: repo,
    earnCoins: EarnCoins(repo),
    claimDailyRoulette: ClaimDailyRoulette(repo),
    openChest: OpenChest(repo),
    recordRun: RecordRun(repo),
    unlockPart: UnlockPart(repo),
  );
}

void main() {
  late WalletBloc wallet;

  setUp(() {
    final repo = _FakeCharacterRepo();
    sl.registerFactory<CharacterEditorBloc>(() => CharacterEditorBloc(
          saveCharacter: SaveCharacter(repo),
          getAllCharacters: GetAllCharacters(repo),
          deleteCharacter: DeleteCharacter(repo),
        ));
    wallet = _walletBloc();
  });

  tearDown(() async {
    await wallet.close();
    await sl.reset();
  });

  /// Abre el editor con un personaje nuevo y espera a que se cargue.
  Future<void> pumpEditor(WidgetTester tester) async {
    await tester.pumpWidget(
      BlocProvider.value(
        value: wallet,
        child: const MaterialApp(home: CharacterEditorPage()),
      ),
    );
    // Sin pumpAndSettle: la vista previa del personaje puede estar animada.
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.byType(TextField), findsOneWidget);
  }

  CharacterEditorBloc editorBloc(WidgetTester tester) =>
      tester.element(find.byType(TextField)).read<CharacterEditorBloc>();

  bool nameHasFocus(WidgetTester tester) =>
      tester.widget<TextField>(find.byType(TextField)).focusNode!.hasFocus;

  testWidgets(
      'tras escribir el nombre, tocar una opción cierra el teclado y la aplica',
      (tester) async {
    await pumpEditor(tester);
    await tester.enterText(find.byType(TextField), 'Brix');
    await tester.pump();
    expect(tester.testTextInput.isVisible, isTrue);

    const chosen = EyeStyle.starry;
    final option = find.text(L10n.t('eye_${chosen.name}'));
    expect(option, findsOneWidget);
    await tester.tap(option);
    await tester.pump();

    expect(tester.testTextInput.isVisible, isFalse);
    expect(nameHasFocus(tester), isFalse);
    final character = editorBloc(tester).state.currentCharacter!;
    expect(character.appearance.eyes, chosen,
        reason: 'el mismo toque que cierra el teclado elige la opción');
    expect(character.name, 'Brix');
  });

  testWidgets('cerrar el diálogo de una pieza bloqueada no reabre el teclado',
      (tester) async {
    await pumpEditor(tester);
    await tester.tap(find.text(L10n.t('tab_accessories')));
    // Varios frames: el cambio de pestaña anima el TabBarView.
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }

    await tester.showKeyboard(find.byType(TextField));
    // showKeyboard aplica el foco tras su único frame: uno más para que el
    // campo se reconstruya enfocado (en el dispositivo siempre lo hay).
    await tester.pump();
    expect(tester.testTextInput.isVisible, isTrue);

    await tester.tap(find.byIcon(Icons.lock_outline).hitTestable().first);
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.byType(AlertDialog), findsOneWidget);

    await tester.tap(find.text(L10n.t('cancel')));
    await tester.pump(const Duration(milliseconds: 500));

    expect(find.byType(AlertDialog), findsNothing);
    expect(tester.testTextInput.isVisible, isFalse);
    expect(nameHasFocus(tester), isFalse);
  });
}
