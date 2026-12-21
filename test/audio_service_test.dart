import 'package:flutter_test/flutter_test.dart';
import 'package:run_for_win/core/services/audio_service.dart';
import 'package:run_for_win/core/services/music_player.dart';
import 'package:run_for_win/core/services/sfx_player.dart';

import 'support/audio_spies.dart';

/// Reproductor de mentira que **anota lo que le piden**. Lo que se está fijando
/// aquí es que cada clip se prepare UNA sola vez y que reproducir sea solo
/// relanzarlo: preparar en cada disparo era el micro-tirón de los efectos.
class _SpyPlayer implements SfxPlayer {
  static final List<_SpyPlayer> created = [];

  _SpyPlayer() {
    created.add(this);
  }

  String? preparedAsset;
  int prepares = 0;
  int restarts = 0;
  int releases = 0;

  @override
  Future<void> prepare(String assetPath) async {
    prepares++;
    preparedAsset = assetPath;
  }

  @override
  Future<void> restart() async => restarts++;

  @override
  Future<void> release() async => releases++;
}

/// Un reproductor que revienta al prepararse, para comprobar que un efecto roto
/// no se lleva por delante al resto.
class _BrokenPlayer implements SfxPlayer {
  @override
  Future<void> prepare(String assetPath) async =>
      throw StateError('sin códec');
  @override
  Future<void> restart() async {}
  @override
  Future<void> release() async {}
}

void main() {
  late AudioService audio;

  /// Reproductores de música creados en cada test, en orden.
  final musicPlayers = <SpyMusicPlayer>[];

  setUp(() {
    _SpyPlayer.created.clear();
    musicPlayers.clear();
    audio = AudioService.instance;
    audio.muteAll = false;
    audio.musicMuted = false;
    audio.sfxPlayerFactory = _SpyPlayer.new;
    audio.musicPlayerFactory = () {
      final player = SpyMusicPlayer();
      musicPlayers.add(player);
      return player;
    };
  });

  tearDown(() async {
    await audio.stopMusic();
    await audio.dispose();
    audio.muteAll = true;
    audio.musicMuted = false;
    audio.sfxPlayerFactory = AudioplayersSfxPlayer.new;
    audio.musicPlayerFactory = AudioplayersMusicPlayer.new;
  });

  List<_SpyPlayer> forAsset(String name) => _SpyPlayer.created
      .where((p) => p.preparedAsset == 'audio/$name')
      .toList();

  group('Precarga', () {
    test('deja todos los efectos preparados antes de la partida', () async {
      await audio.preload();

      expect(_SpyPlayer.created, isNotEmpty);
      for (final p in _SpyPlayer.created) {
        expect(p.prepares, 1, reason: 'cada clip se prepara una sola vez');
        expect(p.preparedAsset, startsWith('audio/'));
        expect(p.restarts, 0, reason: 'precargar no hace sonar nada');
      }
    });

    test('las monedas llevan más copias que los sonidos de menú', () async {
      await audio.preload();
      // Con el imán, las monedas llegan en ráfaga y deben poder solaparse;
      // la ruleta no se solapa nunca consigo misma.
      expect(forAsset('coin.wav').length,
          greaterThan(forAsset('roulette_spin.wav').length));
    });

    test('un efecto que falla al prepararse no aborta los demás', () async {
      var n = 0;
      // El tercer reproductor construido revienta.
      audio.sfxPlayerFactory = () => (n++ == 2) ? _BrokenPlayer() : _SpyPlayer();

      await audio.preload();

      expect(_SpyPlayer.created.length, greaterThan(3),
          reason: 'la precarga continuó tras el fallo');
    });
  });

  group('Reproducir no vuelve a preparar', () {
    test('el clip ya preparado solo se relanza', () async {
      await audio.preload();
      final jump = forAsset('jump.wav');

      audio.playJump();
      await pumpEventQueue();

      expect(jump.map((p) => p.restarts).reduce((a, b) => a + b), 1);
      for (final p in jump) {
        expect(p.prepares, 1, reason: 'sonar no puede volver a preparar');
      }
    });

    test('repetir el efecto no dispara ninguna preparación más', () async {
      await audio.preload();
      final coin = forAsset('coin.wav');

      for (var i = 0; i < 12; i++) {
        audio.playCoin();
      }
      await pumpEventQueue();

      expect(coin.map((p) => p.restarts).reduce((a, b) => a + b), 12);
      for (final p in coin) {
        expect(p.prepares, 1);
      }
    });

    test('las reproducciones rotan entre las copias del pool', () async {
      await audio.preload();
      final coin = forAsset('coin.wav');
      expect(coin.length, greaterThan(1));

      // Una reproducción por copia: cada una debe haber sonado exactamente vez.
      for (var i = 0; i < coin.length; i++) {
        audio.playCoin();
        await pumpEventQueue();
      }
      for (final p in coin) {
        expect(p.restarts, 1, reason: 'sin rotación, una sola copia sonaría');
      }
    });
  });

  group('Sin precarga previa', () {
    test('el primer disparo arma el pool y suena igual', () async {
      audio.playHit();
      await pumpEventQueue();

      final hit = forAsset('hit.wav');
      expect(hit, isNotEmpty);
      expect(hit.map((p) => p.restarts).reduce((a, b) => a + b), 1);
    });

    test('dos disparos seguidos no construyen el pool dos veces', () async {
      // Sin guardar el `Future` del pool en curso, la segunda llamada llegaría
      // antes de que la primera terminase y crearía reproductores de más.
      audio.playHit();
      audio.playHit();
      await pumpEventQueue();

      expect(forAsset('hit.wav').every((p) => p.prepares == 1), isTrue);
      expect(forAsset('hit.wav').length, lessThanOrEqualTo(2));
    });
  });

  group('Corte global de audio', () {
    test('con muteAll no se crea ni se toca ningún reproductor', () async {
      audio.muteAll = true;
      await audio.preload();
      audio.playCoin();
      await pumpEventQueue();

      expect(_SpyPlayer.created, isEmpty);
    });
  });

  group('Liberación', () {
    test('dispose suelta todos los reproductores', () async {
      await audio.preload();
      final all = List.of(_SpyPlayer.created);

      await audio.dispose();

      expect(all.every((p) => p.releases == 1), isTrue);
    });
  });

  group('Sonidos de la interfaz y de la ruleta', () {
    int restartsOf(String name) =>
        forAsset(name).fold(0, (sum, p) => sum + p.restarts);

    test('se precargan con el resto para sonar sin latencia', () async {
      await audio.preload();
      for (final name in const [
        'click.wav',
        'roulette_tick.wav',
        'roulette_spin.wav',
        'roulette_win.wav',
      ]) {
        expect(forAsset(name), isNotEmpty, reason: '$name sin precargar');
      }
    });

    test('cada método hace sonar su propio clip', () async {
      await audio.preload();
      final cases = <String, void Function()>{
        'click.wav': audio.playClick,
        'roulette_tick.wav': audio.playRouletteTick,
        'roulette_spin.wav': audio.playRouletteSpin,
        'roulette_win.wav': audio.playRouletteWin,
      };
      for (final entry in cases.entries) {
        entry.value();
        await pumpEventQueue();
        expect(restartsOf(entry.key), 1, reason: entry.key);
      }
    });

    test('clics y clacs seguidos se solapan sin cortarse', () async {
      // Toques rápidos (teclado parental) o la rueda lanzada: dos copias.
      await audio.preload();
      expect(forAsset('click.wav').length, greaterThan(1));
      expect(forAsset('roulette_tick.wav').length, greaterThan(1));
    });
  });

  group('Música de fondo', () {
    test('suena la pista pedida, en bucle y a volumen normal', () async {
      await audio.playMusic('music/roulette_loop.wav');

      expect(musicPlayers, hasLength(1));
      final music = musicPlayers.single;
      expect(music.asset, 'audio/music/roulette_loop.wav');
      expect(music.volumes.single, greaterThan(0));
    });

    test('se atenúa en caliente sin cortar la pista', () async {
      await audio.playMusic('music/roulette_loop.wav');
      final music = musicPlayers.single;
      final normal = music.volumes.single;

      audio.setMusicVolumeScale(0.5);
      await pumpEventQueue();

      expect(music.volumes.last, closeTo(normal * 0.5, 1e-9));
      expect(music.stopped, isFalse);
    });

    test('repetir la misma atenuación no vuelve a tocar el volumen', () async {
      // La ruleta la pide en cada frame: solo los cambios llegan al canal.
      await audio.playMusic('music/roulette_loop.wav');
      final music = musicPlayers.single;

      for (var i = 0; i < 30; i++) {
        audio.setMusicVolumeScale(0.6);
      }
      await pumpEventQueue();

      expect(music.volumes, hasLength(2));
    });

    test('con la música silenciada, atenuar no la hace sonar', () async {
      audio.musicMuted = true;
      await audio.playMusic('music/roulette_loop.wav');
      final music = musicPlayers.single;

      audio.setMusicVolumeScale(0.8);
      await pumpEventQueue();

      expect(music.volumes, everyElement(0.0));
    });

    test('pararla la detiene, la suelta y la siguiente pista va a tope',
        () async {
      await audio.playMusic('music/roulette_loop.wav');
      final first = musicPlayers.single;
      final normal = first.volumes.first;
      audio.setMusicVolumeScale(0.35);

      await audio.stopMusic();
      expect(first.stopped, isTrue);
      expect(first.disposed, isTrue);

      // La atenuación de la ruleta no se hereda en la música del mundo.
      await audio.playMusic('music/brix_city_1.mp3');
      expect(musicPlayers.last.volumes.single, normal);
    });

    test('con muteAll no se crea ningún reproductor de música', () async {
      audio.muteAll = true;
      await audio.playMusic('music/roulette_loop.wav');
      audio.setMusicVolumeScale(0.5);

      expect(musicPlayers, isEmpty);
    });
  });
}
