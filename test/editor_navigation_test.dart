import 'package:bloc_test/bloc_test.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:run_for_win/core/di/injection.dart';
import 'package:run_for_win/core/l10n/app_localizations.dart';
import 'package:run_for_win/core/l10n/app_strings.dart';
import 'package:run_for_win/features/character_editor/domain/entities/character.dart';
import 'package:run_for_win/features/character_editor/domain/repositories/character_repository.dart';
import 'package:run_for_win/features/character_editor/domain/usecases/delete_character.dart';
import 'package:run_for_win/features/character_editor/domain/usecases/get_all_characters.dart';
import 'package:run_for_win/features/character_editor/domain/usecases/save_character.dart';
import 'package:run_for_win/features/character_editor/presentation/bloc/character_editor_bloc.dart';
import 'package:run_for_win/features/character_editor/presentation/pages/character_editor_page.dart';
import 'package:run_for_win/features/character_editor/presentation/widgets/editor_navigation.dart';
import 'package:run_for_win/features/economy/presentation/bloc/wallet_bloc.dart';
import 'package:run_for_win/features/economy/presentation/bloc/wallet_event.dart';
import 'package:run_for_win/features/economy/presentation/bloc/wallet_state.dart';

/// Texto en español de una clave (el arnés fija el idioma a `es`). Usa el mismo
/// resolvedor que la app, que busca en todas las tablas de traducción.
String _es(String key) => AppLocalizations(const Locale('es')).tr(key);

Widget _app(Widget home) => MaterialApp(
      locale: const Locale('es'),
      localizationsDelegates: const [
        AppLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      supportedLocales: AppLocalizations.supportedLocales,
      home: home,
    );

/// Estilo con el que se pinta de verdad un [Text] (incluye lo heredado de
/// `DefaultTextStyle`, p. ej. el que aplica el `TabBar` a sus pestañas).
TextStyle _renderedStyle(WidgetTester tester, Finder text) => tester
    .widget<RichText>(find.descendant(of: text, matching: find.byType(RichText)))
    .text
    .style!;

/// Repositorio de personajes en memoria (sin Hive).
class _MemoryCharacterRepo implements CharacterRepository {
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

class _MockWalletBloc extends MockBloc<WalletEvent, WalletState>
    implements WalletBloc {}

void main() {
  group('EditorCategory (H1)', () {
    test('cada categoría tiene su etiqueta traducida en todos los idiomas', () {
      for (final category in EditorCategory.values) {
        for (final lang in kSupportedLanguages) {
          expect(kStrings[category.labelKey]?[lang], isNotEmpty,
              reason: '${category.name} no tiene texto en "$lang"');
        }
      }
    });

    test('cada categoría se distingue por un icono propio', () {
      final icons = EditorCategory.values.map((c) => c.icon).toSet();
      expect(icons, hasLength(EditorCategory.values.length));
    });
  });

  group('EditorCategoryTabBar (H1)', () {
    Widget harness() => _app(
          const DefaultTabController(
            length: 5,
            child: Scaffold(
              body: EditorCategoryTabBar(categories: EditorCategory.values),
            ),
          ),
        );

    testWidgets('muestra icono y texto de cada categoría', (tester) async {
      await tester.pumpWidget(harness());

      for (final category in EditorCategory.values) {
        expect(find.byIcon(category.icon), findsOneWidget);
        expect(find.text(_es(category.labelKey)), findsOneWidget);
      }
    });

    testWidgets('la categoría activa se resalta y cambia al tocar otra',
        (tester) async {
      await tester.pumpWidget(harness());
      final head = find.text(_es('tab_head'));
      final torso = find.text(_es('tab_torso'));

      expect(_renderedStyle(tester, head).fontWeight, FontWeight.w900);
      expect(_renderedStyle(tester, torso).fontWeight, FontWeight.w700);
      expect(_renderedStyle(tester, head).color,
          isNot(_renderedStyle(tester, torso).color));

      await tester.tap(torso);
      await tester.pumpAndSettle();

      final controller =
          DefaultTabController.of(tester.element(find.byType(TabBar)));
      expect(controller.index, EditorCategory.torso.index);
      expect(_renderedStyle(tester, torso).fontWeight, FontWeight.w900);
      expect(_renderedStyle(tester, head).fontWeight, FontWeight.w700);
      // Mismo tamaño en ambos estados: el texto no "salta" al cambiar.
      expect(_renderedStyle(tester, torso).fontSize,
          _renderedStyle(tester, head).fontSize);
    });
  });

  group('EditorSection (H2)', () {
    testWidgets('el título se anuncia como encabezado al lector de pantalla',
        (tester) async {
      final semantics = tester.ensureSemantics();
      await tester.pumpWidget(
        _app(const Scaffold(body: EditorSectionHeader(title: 'Ojos'))),
      );

      expect(
        tester.getSemantics(find.text('Ojos')),
        isSemantics(label: 'Ojos', isHeader: true),
      );
      semantics.dispose();
    });

    testWidgets('el control opcional va a la derecha del título',
        (tester) async {
      await tester.pumpWidget(_app(Scaffold(
        body: EditorSectionHeader(
          title: 'Capa',
          trailing: Switch(value: false, onChanged: (_) {}),
        ),
      )));

      expect(
        tester.getTopLeft(find.byType(Switch)).dx,
        greaterThanOrEqualTo(tester.getTopRight(find.text('Capa')).dx),
      );
    });

    testWidgets('el contenido de la sección queda debajo de su encabezado',
        (tester) async {
      await tester.pumpWidget(_app(const Scaffold(
        body: EditorSection(title: 'Boca', child: Text('opciones')),
      )));

      expect(
        tester.getTopLeft(find.text('opciones')).dy,
        greaterThan(tester.getBottomLeft(find.text('Boca')).dy),
      );
    });
  });

  group('CharacterEditorPage · jerarquía de navegación', () {
    late _MockWalletBloc wallet;

    setUp(() {
      final repo = _MemoryCharacterRepo();
      sl.registerFactory(
        () => CharacterEditorBloc(
          saveCharacter: SaveCharacter(repo),
          getAllCharacters: GetAllCharacters(repo),
          deleteCharacter: DeleteCharacter(repo),
        ),
      );
      wallet = _MockWalletBloc();
      whenListen(wallet, const Stream<WalletState>.empty(),
          initialState: const WalletState());
    });

    tearDown(() => sl.reset());

    /// Monta el editor (personaje nuevo) en un lienzo de teléfono vertical.
    Future<void> pumpEditor(WidgetTester tester) async {
      tester.view.physicalSize = const Size(390 * 3, 844 * 3);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(_app(
        BlocProvider<WalletBloc>.value(
          value: wallet,
          child: const CharacterEditorPage(),
        ),
      ));
      await tester.pumpAndSettle();
    }

    Finder section(String key) =>
        find.widgetWithText(EditorSection, _es(key));

    /// Abre una categoría. La barra se desliza (en un teléfono no caben las
    /// cinco con texto grande), así que primero se trae la pestaña a la vista.
    Future<void> openCategory(WidgetTester tester, EditorCategory c) async {
      final tab = find.text(_es(c.labelKey));
      await tester.ensureVisible(tab);
      await tester.pumpAndSettle();
      await tester.tap(tab);
      await tester.pumpAndSettle();
    }

    testWidgets('las categorías son la navegación H1 y Cabeza abre sus H2',
        (tester) async {
      final semantics = tester.ensureSemantics();
      await pumpEditor(tester);

      expect(find.byType(EditorCategoryTabBar), findsOneWidget);
      for (final category in EditorCategory.values) {
        expect(find.text(_es(category.labelKey)), findsOneWidget);
      }

      const headSections = [
        'sec_skin',
        'sec_eyes',
        'sec_eyebrows',
        'sec_mouth',
        'sec_facial_extra',
      ];
      expect(find.byType(EditorSection), findsNWidgets(headSections.length));
      for (final key in headSections) {
        expect(section(key), findsOneWidget);
        expect(
          tester.getSemantics(find.text(_es(key))),
          isSemantics(isHeader: true),
          reason: '"${_es(key)}" debe ser un encabezado H2',
        );
      }
      semantics.dispose();
    });

    testWidgets('el tamaño del texto respeta H1 > H2 > opción',
        (tester) async {
      await pumpEditor(tester);

      final h1 = _renderedStyle(tester, find.text(_es('tab_head'))).fontSize!;
      final h2 = _renderedStyle(tester, find.text(_es('sec_eyes'))).fontSize!;
      final option = _renderedStyle(
        tester,
        find.text(_es('eye_${EyeStyle.values.first.name}')).first,
      ).fontSize!;

      expect(h1, greaterThan(h2));
      expect(h2, greaterThan(option));
    });

    testWidgets('al navegar a Torso se ven sus secciones y la capa funciona',
        (tester) async {
      await pumpEditor(tester);

      await openCategory(tester, EditorCategory.torso);

      expect(section('sec_torso_design'), findsOneWidget);
      expect(section('sec_cape'), findsOneWidget);
      expect(section('sec_gloves'), findsOneWidget);
      expect(section('sec_skin'), findsNothing);

      // El interruptor de la capa vive en la línea de su encabezado H2.
      final capeSwitch = find.descendant(
        of: find.widgetWithText(EditorSectionHeader, _es('sec_cape')),
        matching: find.byType(Switch),
      );
      expect(tester.widget<Switch>(capeSwitch).value, isFalse);

      await tester.ensureVisible(capeSwitch);
      await tester.pumpAndSettle();
      await tester.tap(capeSwitch);
      await tester.pumpAndSettle();

      expect(tester.widget<Switch>(capeSwitch).value, isTrue);
    });

    testWidgets('cada ranura de Accesorios es una sección H2', (tester) async {
      await pumpEditor(tester);

      await openCategory(tester, EditorCategory.accessories);

      expect(section('slot_rightHand'), findsOneWidget);
      expect(section('slot_leftHand'), findsOneWidget);
    });
  });
}
