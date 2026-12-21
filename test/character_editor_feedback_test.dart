import 'package:bloc_test/bloc_test.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:run_for_win/core/di/injection.dart';
import 'package:run_for_win/core/l10n/app_localizations.dart';
import 'package:run_for_win/core/widgets/pressable.dart';
import 'package:run_for_win/features/character_editor/domain/entities/character.dart';
import 'package:run_for_win/features/character_editor/domain/repositories/character_repository.dart';
import 'package:run_for_win/features/character_editor/domain/usecases/delete_character.dart';
import 'package:run_for_win/features/character_editor/domain/usecases/get_all_characters.dart';
import 'package:run_for_win/features/character_editor/domain/usecases/save_character.dart';
import 'package:run_for_win/features/character_editor/presentation/bloc/character_editor_bloc.dart';
import 'package:run_for_win/features/character_editor/presentation/pages/character_editor_page.dart';
import 'package:run_for_win/features/economy/domain/entities/wallet.dart';
import 'package:run_for_win/features/economy/presentation/bloc/wallet_bloc.dart';
import 'package:run_for_win/features/economy/presentation/bloc/wallet_event.dart';
import 'package:run_for_win/features/economy/presentation/bloc/wallet_state.dart';

import 'support/audio_spies.dart';

class _MockWalletBloc extends MockBloc<WalletEvent, WalletState>
    implements WalletBloc {}

/// Repositorio de personajes en memoria (sin Hive).
class _MemoryCharacterRepo implements CharacterRepository {
  final _store = <Character>[];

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

/// El editor de personaje es la pantalla de «configuración» donde más se
/// toca: cada control debe responder con el clic y el efecto de pulsación.
void main() {
  late AudioSpy audio;

  setUp(() {
    audio = AudioSpy.install();
    final repo = _MemoryCharacterRepo();
    sl.registerFactory(() => CharacterEditorBloc(
          saveCharacter: SaveCharacter(repo),
          getAllCharacters: GetAllCharacters(repo),
          deleteCharacter: DeleteCharacter(repo),
        ));
  });

  tearDown(() async {
    audio.uninstall();
    await sl.reset();
  });

  Future<void> pumpEditor(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1080, 2340);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.reset);

    final wallet = _MockWalletBloc();
    whenListen(
      wallet,
      const Stream<WalletState>.empty(),
      initialState: const WalletState(
        status: WalletStatus.ready,
        wallet: Wallet(coins: 500),
      ),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: BlocProvider<WalletBloc>.value(
          value: wallet,
          child: const CharacterEditorPage(),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> tapAndSettle(WidgetTester tester, Finder finder) async {
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  testWidgets('colores y opciones son botones de pieza con clic',
      (tester) async {
    await pumpEditor(tester);

    // Muestra de color de piel.
    final swatch = find.byWidgetPredicate(
      (w) => w is Pressable && w.pressedScale < 0.9,
    );
    expect(swatch, findsNWidgets(SkinTone.values.length));
    await tapAndSettle(tester, swatch.last);
    expect(audio.restarts('click.wav'), 1);

    // Chip de opción (estilo de ojos).
    final eyes = find.text(L10n.t('eye_${EyeStyle.values.last.name}'));
    expect(find.ancestor(of: eyes, matching: find.byType(Pressable)),
        findsOneWidget);
    await tapAndSettle(tester, eyes);
    expect(audio.restarts('click.wav'), 2);
  });

  testWidgets('las pestañas y el interruptor de capa también suenan',
      (tester) async {
    await pumpEditor(tester);

    await tapAndSettle(tester, find.text(L10n.t('tab_torso')));
    expect(audio.restarts('click.wav'), 1);

    await tapAndSettle(tester, find.byType(Switch));
    expect(audio.restarts('click.wav'), 2);
  });

  testWidgets('los botones de guardar tienen el efecto de pulsación',
      (tester) async {
    await pumpEditor(tester);

    final save = find.byIcon(Icons.save_rounded);
    expect(find.ancestor(of: save, matching: find.byType(Pressable)),
        findsOneWidget);
    await tapAndSettle(tester, save);

    expect(audio.restarts('click.wav'), 1);
    // La acción sí se ejecutó: sin nombre, el editor pide uno.
    expect(find.text(L10n.t('editor_needs_name')), findsOneWidget);

    await tester.pump(const Duration(seconds: 3)); // se cierra el aviso
    await tester.pumpAndSettle();
  });
}
