import 'package:audioplayers/audioplayers.dart';

/// El reproductor de la **música de fondo** (una pista en bucle), detrás de
/// interfaz.
///
/// Es el hermano de `SfxPlayer`: con la música tras una interfaz se puede
/// probar la política de [AudioService] —cuándo empieza, cuándo se corta, qué
/// volumen aplica con el silencio o la atenuación de la ruleta— sin invocar
/// canales de plataforma.
abstract class MusicPlayer {
  /// Empieza a reproducir [assetPath] (relativo a `assets/`) en bucle, a
  /// [volume] (0..1).
  Future<void> playLoop(String assetPath, {required double volume});

  /// Cambia el volumen en caliente, sin cortar la pista.
  Future<void> setVolume(double volume);

  Future<void> pause();

  Future<void> resume();

  Future<void> stop();

  /// Suelta los recursos nativos. El reproductor no se vuelve a usar.
  Future<void> dispose();
}

/// Implementación sobre `audioplayers`.
class AudioplayersMusicPlayer implements MusicPlayer {
  final AudioPlayer _player;

  AudioplayersMusicPlayer([AudioPlayer? player])
      : _player = player ?? AudioPlayer();

  @override
  Future<void> playLoop(String assetPath, {required double volume}) async {
    await _player.setReleaseMode(ReleaseMode.loop);
    await _player.setVolume(volume);
    await _player.play(AssetSource(assetPath));
  }

  @override
  Future<void> setVolume(double volume) => _player.setVolume(volume);

  @override
  Future<void> pause() => _player.pause();

  @override
  Future<void> resume() => _player.resume();

  @override
  Future<void> stop() => _player.stop();

  @override
  Future<void> dispose() => _player.dispose();
}
