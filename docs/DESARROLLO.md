# Guía de desarrollo

Cómo trabajar en Run For Win (codename BrixRun): convenciones, cómo añadir features, el patrón de adapters Hive a mano y pruebas.

## Índice

- [Entorno](#entorno)
- [Comandos habituales](#comandos-habituales)
- [Convenciones de código](#convenciones-de-código)
- [Añadir una feature nueva](#añadir-una-feature-nueva)
- [Adapters de Hive a mano](#adapters-de-hive-a-mano)
- [Añadir un componente al runner](#añadir-un-componente-al-runner)
- [Audio](#audio)
- [Pruebas](#pruebas)
- [Flujo Git y despliegue](#flujo-git-y-despliegue)

---

## Entorno

- Flutter SDK (`environment.sdk: '>=3.0.0 <4.0.0'`; recomendado 3.44+ / Dart 3.12+).
- `flutter pub get` para instalar dependencias.
- Para web: Chrome. Los assets bajo `assets/sprites/**` pueden estar vacíos (los personajes y mundos se dibujan por código).

---

## Comandos habituales

```bash
flutter pub get                 # dependencias
flutter run                     # desarrollo (elige dispositivo)
flutter run -d chrome           # desarrollo web
flutter analyze                 # análisis estático (reglas por defecto del SDK; no hay analysis_options.yaml)
flutter test                    # pruebas
flutter build web --release --base-href "/lego-custom-character/"
```

---

## Convenciones de código

- **Clean Architecture por feature.** Respeta la dirección de dependencias: `presentation → domain ← data`. `domain` nunca importa Flutter, Hive ni otra capa.
- **Entidades inmutables.** Extienden `Equatable`, exponen `copyWith` y declaran `props`. No pongas lógica de persistencia en las entidades.
- **Modelos vs. entidades.** Los `*Model` (capa `data`) convierten a/desde entidad con `toEntity()` / `fromEntity()`. La UI y el dominio solo conocen entidades.
- **Un usecase = una responsabilidad**, invocable con `call()`. El BLoC recibe usecases por constructor.
- **BLoC** con el trío `Event` / `State` / `Bloc`. Estados y eventos con `Equatable`.
- **Inyección** vía `get_it` (`sl`). Registra en `initDependencies()`: `registerLazySingleton` para datasources/repos/usecases, `registerFactory` para BLoCs.
- **Idioma:** los textos visibles se traducen con el sistema i18n (`core/l10n/`), con **inglés por defecto** y detección del idioma del dispositivo. Los campos de nombre/descripción de las entidades de dominio están en español como **fuente de respaldo** (se traducen vía helpers como `worldName`, `musicName`, etc.); código y tipos en inglés/estilo Dart.
- **Campos de texto:** usa siempre `AppTextField` (`core/widgets/app_text_field.dart`), nunca `TextField` directo. En Android/iOS nativos Flutter no cierra el teclado al tocar fuera del campo, y en una app para niños eso deja el teclado tapando la pantalla; `AppTextField` lo cierra al tocar fuera (sin consumir el toque), con "Listo" y con un botón ✓ visible mientras se escribe.
- **Lints:** `flutter_lints` figura en `pubspec.yaml`, pero el proyecto **no tiene `analysis_options.yaml`** (decisión deliberada: activarlo saca ~28 avisos cosméticos que habría que limpiar aparte). Por eso `flutter analyze` corre con las reglas por defecto del SDK. Ejecútalo siempre antes de subir; objetivo: **0 issues**.

---

## Añadir una feature nueva

1. Crea `lib/features/<feature>/` con las carpetas `domain/`, `data/`, `presentation/`.
2. **Domain:** define la entidad (`Equatable` + `copyWith`), el contrato `abstract class <X>Repository` y los usecases.
3. **Data:** crea el `<X>Model` (con `toEntity`/`fromEntity`), el adapter Hive a mano si se persiste, el datasource (envuelve la `Box`) y el `<X>RepositoryImpl`.
4. **Presentation:** BLoC (`Event`/`State`/`Bloc`), páginas y widgets.
5. **Cablea** en `lib/core/di/injection.dart`: registra el adapter, abre la caja, registra datasource → repo → usecases → BLoC.
6. **Ruta**: añade el `GoRoute` en `lib/core/router/app_router.dart`. Si la ruta necesita datos efímeros (`state.extra`), añade su path a la lista de `redirect` para no romper al refrescar.
7. Si el BLoC debe vivir a nivel global, añádelo al `MultiBlocProvider` en `main.dart`; si es local a una pantalla, provéelo ahí.

---

## Adapters de Hive a mano

> **Regla del proyecto:** NO se usan `hive_generator` ni `build_runner`. Los archivos `*_model.g.dart` se escriben **a mano**. Al tocar campos persistidos, actualiza el adapter manualmente.

Patrón (ejemplo real, `score_model.dart` / `score_model.g.dart`):

**El modelo** declara `@HiveType(typeId: N)`, campos `@HiveField(i)` y las conversiones:

```dart
part 'score_model.g.dart';

@HiveType(typeId: 3)
class ScoreModel extends HiveObject {
  @HiveField(0) late String id;
  @HiveField(1) late String characterName;
  // ...
  Score toEntity() => Score(id: id, /* ... */);
  static ScoreModel fromEntity(Score s) => ScoreModel()..id = s.id /* ... */;
}
```

**El adapter** (`.g.dart`) implementa `read`/`write` respetando el orden y el número de campos:

```dart
part of 'score_model.dart';

class ScoreModelAdapter extends TypeAdapter<ScoreModel> {
  @override
  final int typeId = 3;

  @override
  ScoreModel read(BinaryReader reader) {
    final numOfFields = reader.readByte();
    final fields = <int, dynamic>{
      for (int i = 0; i < numOfFields; i++) reader.readByte(): reader.read(),
    };
    return ScoreModel()..id = fields[0] as String /* ... */;
  }

  @override
  void write(BinaryWriter writer, ScoreModel obj) {
    writer
      ..writeByte(7)          // número total de campos
      ..writeByte(0)..write(obj.id)
      ..writeByte(1)..write(obj.characterName);
      // ... un writeByte(i) + write(valor) por campo
  }

  @override
  int get hashCode => typeId.hashCode;
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ScoreModelAdapter && typeId == other.typeId;
}
```

### Checklist al añadir/quitar un campo persistido

1. Añade el campo con un `@HiveField(i)` **nuevo y único** (no reutilices índices).
2. En `write`: incrementa el contador de `writeByte(N)` y añade el par `writeByte(i) + write(valor)`.
3. En `read`: añade la asignación `..campo = fields[i] as Tipo`.
4. Actualiza `toEntity`/`fromEntity`.
5. Para tipos nunca borres ni cambies el significado de un `typeId` o `@HiveField` existente (rompe los datos guardados).

### typeIds registrados

Registrados en `initDependencies()`. Cada `typeId` debe ser único en toda la app:

| Adapter | typeId | Caja |
|---------|--------|------|
| `CharacterModelAdapter` | 0 | `characters` |
| `CharacterAppearanceModelAdapter` | 1 | (anidado en `CharacterModel`) |
| `WalletModelAdapter` | 2 | `wallet` |
| `ScoreModelAdapter` | 3 | `scores` |
| `EntitlementsModelAdapter` | 4 | `entitlements` |
| `AnalyticsEventModelAdapter` | 5 | `analytics_events` |

> **Próximo `typeId` libre: 6.** Además de las cajas de la tabla, se abren
> `missions` (JSON `String`) y `analytics_meta` (`dynamic`), que no usan adapter.

> `CharacterModel` persiste, entre otros campos, `musicTrack` (índice del enum `MusicTrack`). Al añadir campos así, actualiza el adapter a mano siguiendo el checklist de arriba.

> Las misiones **no** usan adapter: se serializan como JSON (`String`) en la caja `missions` (clave `active`).

> Verifica los `typeId` reales en cada `*_model.dart` antes de asignar uno nuevo; usa el siguiente entero libre.

### Estabilidad de enums persistidos

Hive guarda los enums por **índice**. Varios enums de dominio se persisten (`MusicTrack`, `SkinTone`, `EyeStyle`, `HelmetStyle`, `TorsoDesign`, etc.). Por eso:

- **Añade valores nuevos siempre al final** del enum (así lo indican los comentarios en `character.dart`).
- **Nunca** reordenes ni intercales valores existentes: cambiaría el significado de los datos ya guardados y corromper­ía los personajes de los usuarios.

---

## Añadir un componente al runner

Los componentes viven en `lib/features/runner/presentation/game/components/` y son `Component`/`PositionComponent` de Flame dibujados por código.

Para un objeto que aparece en el horizonte y avanza hacia el jugador:

1. Da al componente un `lane` (0–2) y un `depth` (0→1).
2. En su `update(dt)`, incrementa `depth` según `game.depthRate`.
3. Posiciónalo con `game.perspectivePos(lane, depth)` y escálalo con `game.perspectiveScale(depth)`.
4. Spawnéalo desde `BrixRunGame` (`add(MiComponente(...))`) con su propio temporizador en `update`.
5. Si debe colisionar, añádelo a `_checkDepthCollisions()` (comparación por `depth` y `lane`), no uses hitboxes de Flame.

El HUD y la pantalla de fin de partida son **overlays** de Flame (`hud`, `gameOver`); el HUD escucha al juego vía `ChangeNotifier`.

---

## Audio

`AudioService.instance` (singleton) reproduce efectos con un **pool rotatorio** de reproductores por sonido (varias copias del mismo efecto suenan solapadas sin cortarse) precargado al arrancar (`preload()`). Métodos de efecto: `playJump`, `playCoin`, `playSlide`, `playHit`, `playPowerup`, `playUnlock`, `playChestOpen`, `playShield`, `playMagnet`, `playClick` (botones), `playRouletteSpin` (arranque de la ruleta), `playRouletteTick` (clac de la lengüeta) y `playRouletteWin` (fanfarria del premio). Los efectos son ficheros `.wav` en `assets/audio/` (declarados en `pubspec.yaml`); para un sonido nuevo, añade el WAV, su entrada en el mapa `_sfx` (con cuántas copias simultáneas necesita) y un método `playX()`.

La **música de fondo** usa un reproductor propio en bucle: `playMusic(asset)` / `stopMusic()`, con volumen `0.55` (`_musicVolume`). `setMusicVolumeScale(0..1)` la atenúa en caliente sin cortarla (la usa la ruleta al frenar; cada pista nueva arranca a 1 y repetir la misma atenuación no toca el canal de plataforma). El silencio se controla con dos banderas: `musicMuted` (solo música, alternable en caliente con `toggleMusicMute()`, sin cortar la pista) y `muteAll` (silencia todo). Los MP3 de música van en `assets/audio/music/`.

Ambos reproductores están **tras interfaz** (`SfxPlayer`, `MusicPlayer`) con su implementación sobre `audioplayers`; los tests los sustituyen con `sfxPlayerFactory` / `musicPlayerFactory`.

### Respuesta al pulsar (clic + efecto)

**Todo botón de la app suena y vibra al pulsarlo**, siempre a través de `UiFeedback` (`core/services/ui_feedback.dart`), para que el clic sea igual en todas partes:

- Botones (propios o de Material): `onTap: UiFeedback.wrap(accion)`. Con `null` (deshabilitado) devuelve `null`: un botón inactivo no suena.
- Controles con valor (`Switch`, `PopupMenuButton`…): `UiFeedback.wrapValue(...)`; `TabBar`: `onTap: (_) => UiFeedback.tap()`.
- Controles hechos a mano (`Container` + `GestureDetector`: chips, muestras de color): envuélvelos en `Pressable` (`core/widgets/pressable.dart`), que además los **hunde al pulsar y rebota al soltar** y ya hace el clic.
- En un widget reutilizable que recibe `onTap`, aplica el clic **dentro** del widget (una vez), no en cada llamada, para no duplicarlo. No lo pongas en los `onTap: () {}` que solo absorben toques del fondo.

### Sonidos sintetizados

`tool/gen_ui_sfx.py` (solo stdlib, semilla fija, reproducible) genera `click.wav`, `roulette_tick.wav`, `roulette_spin.wav`, `roulette_win.wav` y la música en bucle de la ruleta `music/roulette_loop.wav` (WAV: sin el relleno de MP3 que rompería el bucle). Para retocarlos, cambia el script y ejecuta `python tool/gen_ui_sfx.py`.

## Añadir contenido de juego

- **Mundo:** añade su entrada en `world_config.dart` (`WorldColors`, incluidos colores de obstáculo), su `BossConfig` en `boss_config.dart`, y sus metadatos/estado en `world_selection_page.dart` (`WorldData`).
- **Jefe:** cada mundo mapea a un `BossConfig` (nombre, emoji, colores y pesos de ataque). El comportamiento vive en `BossComponent`/`BossAttackComponent`; los tres tipos de ataque (`projectile`, `shockwave`, `sweep`) ya están cableados a los controles.
- **Pista de música (por mundo):** la música es temática de cada mundo y se elige en la pantalla previa a correr. En el MVP v1 hay **2 pistas por mundo** (16 en total), declaradas en `worldMusicCatalog` (`runner/domain/entities/world_music.dart`), cada una con su MP3 en `assets/audio/music/<mundo>_<n>.mp3`. Los nombres/descripciones mostrados se traducen (claves `music_<id>_name`/`_desc`). El flujo de producción actual (Suno + REAPER) y los prompts están en [`MUSICA.md`](MUSICA.md); `tool/gen_music.py` es el sintetizador chiptune **anterior** (los audios ya no se generan con él). La v2 contempla volver a 4 pistas por mundo (ver `MUSICA.md`).
- **Preset:** añade un `PresetCharacter` a la lista de `preset_characters.dart` con su `collection`; aparecerá automáticamente en `/presets`.
- **Accesorio / pieza:** añade un `CatalogEntry` a `part_catalog.dart` en la ranura y rareza correctas (el coste se deriva de la rareza).

---

## Pruebas

- Framework: `flutter_test`, más `bloc_test` y `mocktail` para BLoCs y mocks.
- Las pruebas viven en `test/`. Actualmente:
  - `widget_test.dart` — smoke test de la app.
  - `boss_fight_test.dart` — máquina de fases y lógica de la pelea contra el jefe (usa `bossTriggerMeters` para forzar el trigger).
  - `boss_render_test.dart` — renderizado de jefes y sus pintores.
  - `character_preview_render_test.dart` — que todas las opciones de apariencia se dibujan.
  - `music_track_test.dart` — pista heredada `MusicTrack` (persistencia/compatibilidad).
  - `world_music_test.dart` — catálogo de música temática por mundo.
  - `preset_characters_test.dart` — personajes precargados.
  - `localization_test.dart` — detección de idioma, reserva a inglés, helpers de contenido y consistencia de las tablas de traducción (6 idiomas por clave).
  - `reward_pools_test.dart` — pools de recompensas (ruleta/cofres).
  - `roulette_button_test.dart` — botón de la ruleta diaria.
  - `roulette_spin_test.dart` — física del giro: frenado, parada en el premio, clacs que se espacian y volumen de la música.
  - `daily_roulette_page_test.dart` — giro completo en la página: arranque, música, clacs, atenuación, fanfarria y corte al salir.
  - `audio_service_test.dart` — pools de efectos y política de la música (atenuación, silencio, reinicio).
  - `pressable_test.dart` — `Pressable` y `UiFeedback` (clic, vibración, hundirse y rebotar, deshabilitado).
  - `character_editor_feedback_test.dart` — los controles del editor suenan y tienen efecto de pulsación.
  - `portrait_orientation_test.dart` — bloqueo de orientación / `PortraitGate`.
  - `app_text_field_test.dart` — `AppTextField`: el teclado se cierra al tocar fuera (sin consumir el toque), con "Listo" y con el botón ✓; no se cierra al tocar dentro.
  - `character_editor_keyboard_test.dart` — editor: tras escribir el nombre, tocar una opción cierra el teclado y la aplica; cerrar el diálogo de una pieza bloqueada no reabre el teclado.
- Ejecuta `flutter test`.
- **Audio en tests:** `test/flutter_test_config.dart` activa `AudioService.muteAll` en todos los tests (los botones hacen sonar el clic y, sin eso, cada toque intentaría crear reproductores nativos). Para comprobar **qué suena**, usa `AudioSpy.install()` / `uninstall()` de `test/support/audio_spies.dart`.
- Al probar BLoCs, mockea los usecases/repositorios con `mocktail` y usa `blocTest` para verificar la secuencia de estados emitida.
- Para probar el juego, `BrixRunGame` acepta `bossTriggerMeters` por constructor para provocar la pelea sin correr 2000 m reales.

---

## Flujo Git y despliegue

- **Nunca** push directo a `main` ni a `dev`. Crea la rama del cambio desde `dev`, súbela y abre PR con base `dev`. Cuando `dev` esté validado, PR de `dev` a `main`. El merge lo hace el usuario.
- El CI (`.github/workflows/deploy-web.yml`) hace análisis, pruebas y **build** en push a `main`/`dev` y en PRs hacia ellas; **deploy** en push a `dev` (→ `/lego-custom-character/dev/`) y a `main` (→ raíz), ambos en `gh-pages` vía `peaceiris/actions-gh-pages`.
- Los PR hacia `main` que no vengan de `dev` fallan el check "PR a main solo desde dev".
- Al mergear un PR en `dev`, `.github/workflows/borrar-ramas-mezcladas.yml` borra su rama en GitHub (nunca `dev`, `main` ni `gh-pages`). En local: `git fetch --prune` y `git branch -d <rama>`.
- Detalles de configuración de GitHub Pages en el [README](../README.md#despliegue) y en [`CLAUDE.md`](../CLAUDE.md).
