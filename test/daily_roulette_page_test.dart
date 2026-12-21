import 'package:bloc_test/bloc_test.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:run_for_win/features/economy/domain/entities/reward.dart';
import 'package:run_for_win/features/economy/domain/entities/wallet.dart';
import 'package:run_for_win/features/economy/presentation/bloc/wallet_bloc.dart';
import 'package:run_for_win/features/economy/presentation/bloc/wallet_event.dart';
import 'package:run_for_win/features/economy/presentation/bloc/wallet_state.dart';
import 'package:run_for_win/features/economy/presentation/pages/daily_roulette_page.dart';

import 'support/audio_spies.dart';

class _MockWalletBloc extends MockBloc<WalletEvent, WalletState>
    implements WalletBloc {}

void main() {
  const frame = Duration(milliseconds: 16);
  const reward = CoinsReward(200);

  late AudioSpy audio;
  late _MockWalletBloc bloc;
  late List<String> haptics;

  setUp(() {
    audio = AudioSpy.install();
    bloc = _MockWalletBloc();
  });
  tearDown(() => audio.uninstall());

  /// Monta la ruleta y simula la respuesta del wallet al reclamar el giro
  /// diario: `claiming` → `ready` con el premio, que es lo que lanza la rueda.
  Future<void> pumpAndSpin(WidgetTester tester) async {
    // Pantalla de móvil en vertical (la app solo funciona en vertical). Algo
    // ancha porque la fuente de test (Ahem) pinta cada letra como un cuadrado
    // y la tarjeta del premio no cabría en 360 px como sí cabe con la real.
    tester.view.physicalSize = const Size(1080, 2340);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.reset);

    haptics = [];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'HapticFeedback.vibrate') {
          haptics.add(call.arguments as String);
        }
        return null;
      },
    );
    addTearDown(() => tester.binding.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, null));

    const ready = WalletState(
      status: WalletStatus.ready,
      wallet: Wallet(coins: 100),
    );
    whenListen(
      bloc,
      Stream.fromIterable([
        ready.copyWith(status: WalletStatus.claiming),
        WalletState(
          status: WalletStatus.ready,
          wallet: Wallet(coins: 300, lastRouletteDate: DateTime.now()),
          lastReward: reward,
        ),
      ]),
      initialState: ready,
    );

    await tester.pumpWidget(
      MaterialApp(
        home: BlocProvider<WalletBloc>.value(
          value: bloc,
          child: const DailyRoulettePage(),
        ),
      ),
    );
    await tester.pump(); // entrega los estados del wallet: arranca el giro
    await tester.pump(); // primer frame de la animación
  }

  /// Avanza [total] a ~60 fps, como un móvil: los clacs dependen de los frames.
  Future<void> runFrames(WidgetTester tester, Duration total) async {
    for (var t = Duration.zero; t < total; t += frame) {
      await tester.pump(frame);
    }
  }

  testWidgets('al lanzarla suena el arranque y empieza la música de feria',
      (tester) async {
    await pumpAndSpin(tester);

    expect(audio.restarts('roulette_spin.wav'), 1);
    expect(audio.music, hasLength(1));
    expect(audio.music.single.asset, 'audio/music/roulette_loop.wav');
    expect(audio.music.single.stopped, isFalse);

    await runFrames(tester, const Duration(seconds: 6));
  });

  testWidgets(
      'gira con clacs que se espacian, la música se apaga al frenar y '
      'al parar suena la fanfarria', (tester) async {
    await pumpAndSpin(tester);
    final music = audio.music.single;

    // Primer segundo: la rueda va lanzada, los clacs suenan a carraca.
    await runFrames(tester, const Duration(seconds: 1));
    final fastTicks = audio.restarts('roulette_tick.wav');
    expect(fastTicks, greaterThan(10));

    // Último segundo y medio de giro: casi parada, apenas uno o dos clacs.
    await runFrames(tester, const Duration(milliseconds: 2700));
    final beforeEnd = audio.restarts('roulette_tick.wav');
    await runFrames(tester, const Duration(milliseconds: 1500));
    final slowTicks = audio.restarts('roulette_tick.wav') - beforeEnd;
    expect(slowTicks, lessThan(fastTicks / 4),
        reason: 'la rueda frena: cada vez menos clacs por segundo');

    // La música solo baja (nunca sube) mientras frena, sin llegar a 0…
    final volumes = music.volumes;
    expect(volumes.length, greaterThan(2));
    for (var i = 1; i < volumes.length; i++) {
      expect(volumes[i], lessThanOrEqualTo(volumes[i - 1]));
    }
    expect(volumes.last, greaterThan(0));
    // …y la rueda frena de verdad: en el tramo lento los clacs también vibran.
    expect(haptics, contains('HapticFeedbackType.selectionClick'));

    // Parada: se corta la música y suena el premio.
    await tester.pumpAndSettle();
    expect(music.stopped, isTrue);
    expect(music.disposed, isTrue);
    expect(audio.restarts('roulette_win.wav'), 1);
    expect(haptics.last, 'HapticFeedbackType.heavyImpact');
    expect(find.text(reward.displayLabel), findsOneWidget);
  });

  testWidgets('en segundo plano la música se pausa y vuelve con la rueda',
      (tester) async {
    await pumpAndSpin(tester);
    await runFrames(tester, const Duration(seconds: 1));
    final music = audio.music.single;

    // Botón de inicio a mitad de giro: Flutter deja de pintar y la rueda se
    // congela; la música no puede seguir sonando sobre otras apps.
    for (final state in const [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(state);
    }
    await tester.pump();
    expect(music.paused, isTrue);
    expect(music.stopped, isFalse, reason: 'pausa, no corte: el giro sigue');

    for (final state in const [
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(state);
    }
    await tester.pump();
    expect(music.paused, isFalse);

    await tester.pumpAndSettle();
    expect(audio.restarts('roulette_win.wav'), 1);
  });

  testWidgets('salir con la rueda girando corta la música', (tester) async {
    await pumpAndSpin(tester);
    await runFrames(tester, const Duration(seconds: 1));
    final music = audio.music.single;

    await tester.pumpWidget(const SizedBox());
    await tester.pump();

    expect(music.stopped, isTrue);
    expect(music.disposed, isTrue);
    expect(audio.restarts('roulette_win.wav'), 0,
        reason: 'sin giro completado no hay fanfarria');
  });
}
