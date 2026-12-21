import 'package:run_for_win/core/services/audio_service.dart';
import 'package:run_for_win/core/services/music_player.dart';
import 'package:run_for_win/core/services/sfx_player.dart';

/// Efecto de mentira: anota qué clip preparó y cuántas veces sonó.
class SpySfxPlayer implements SfxPlayer {
  SpySfxPlayer(this._log) {
    _log.add(this);
  }

  final List<SpySfxPlayer> _log;
  String? preparedAsset;
  int restarts = 0;

  @override
  Future<void> prepare(String assetPath) async => preparedAsset = assetPath;

  @override
  Future<void> restart() async => restarts++;

  @override
  Future<void> release() async {}
}

/// Música de mentira: anota la pista, los volúmenes pedidos y si se paró.
class SpyMusicPlayer implements MusicPlayer {
  String? asset;
  final volumes = <double>[];
  bool paused = false;
  bool stopped = false;
  bool disposed = false;

  @override
  Future<void> playLoop(String assetPath, {required double volume}) async {
    asset = assetPath;
    volumes.add(volume);
  }

  @override
  Future<void> setVolume(double volume) async => volumes.add(volume);

  @override
  Future<void> pause() async => paused = true;

  @override
  Future<void> resume() async => paused = false;

  @override
  Future<void> stop() async => stopped = true;

  @override
  Future<void> dispose() async => disposed = true;
}

/// Enciende [AudioService] con dobles en lugar de audioplayers, para que un
/// test pueda comprobar **qué sonó** sin canales de plataforma.
///
/// ```dart
/// late AudioSpy audio;
/// setUp(() => audio = AudioSpy.install());
/// tearDown(() => audio.uninstall());
/// ```
class AudioSpy {
  AudioSpy._();

  final sfx = <SpySfxPlayer>[];
  final music = <SpyMusicPlayer>[];

  static AudioSpy install() {
    final spy = AudioSpy._();
    AudioService.instance
      ..resetForTesting()
      ..muteAll = false
      ..musicMuted = false
      ..sfxPlayerFactory = (() => SpySfxPlayer(spy.sfx))
      ..musicPlayerFactory = () {
        final player = SpyMusicPlayer();
        spy.music.add(player);
        return player;
      };
    return spy;
  }

  /// Veces que sonó [asset] (p. ej. `click.wav`), sumando todo su pool.
  int restarts(String asset) => sfx
      .where((p) => p.preparedAsset == 'audio/$asset')
      .fold(0, (sum, p) => sum + p.restarts);

  /// Deja [AudioService] como lo espera el resto de tests: todo cortado.
  ///
  /// Es síncrono a propósito (ver [AudioService.resetForTesting]): se puede
  /// llamar desde un `tearDown` de `testWidgets` sin colgarlo.
  void uninstall() {
    AudioService.instance
      ..resetForTesting()
      ..muteAll = true
      ..musicMuted = false
      ..sfxPlayerFactory = AudioplayersSfxPlayer.new
      ..musicPlayerFactory = AudioplayersMusicPlayer.new;
  }
}
