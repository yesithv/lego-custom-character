# Estado del proyecto y decisiones (handoff entre sesiones)

> Documento de contexto para nuevas sesiones de Claude Code. Resume las
> **decisiones firmes**, lo **construido** y lo **pendiente**. Mantenerlo al día
> al cerrar cada bloque de trabajo.

_Última actualización: rama `fix-hide-keyboard`: **el teclado ya no se queda
abierto** tras escribir el nombre del personaje (probado en móvil, nativo y web).
Nuevo `AppTextField` (`core/widgets/app_text_field.dart`): se cierra al tocar
fuera —con un solo toque, que además activa lo tocado—, con "Listo" o con su
botón ✓; tampoco reaparece al cerrar los diálogos de piezas del editor. Es la
única entrada de texto de la app y la convención es usarlo siempre en lugar de
`TextField`. Antes: rama `fix-music`: **sonido de la ruleta y clic de
botones** (ruleta que frena con música de feria, clacs sincronizados y fanfarria;
clic + vibración en todos los botones y efecto de pulsación en el editor). Antes:
rama `claude/flutter-hello-world-6u87go`: **correcciones
de la auditoría integral** (`RUN_FOR_WIN_AUDIT.md` / `RUN_FOR_WIN_TEST_MATRIX.md`,
en la raíz). Grupos A–E y G: carrera congelada al reiniciar, saltos inflados,
racha por días de calendario, importes negativos, pago de continuación, WalletBloc
en orden, paso de simulación acotado (A); compras reales robustas: errores del
stream, concesión idempotente por transacción (`processedPurchaseIds`, campo 6
de Entitlements), packs restaurados con sus accesorios (`ReconcileOwnedContent`),
Tienda nunca bloqueada (B); compuerta parental con número dictado en palabras +
teclado + bloqueo de 60 s (C); recuperación de arranque si Hive no lee los datos
y manejadores globales de errores (D); `/ranking` sin extra, ruta de depuración
cerrada en release e iconos PWA (E); la build de release falla sin keystore (G).
Antes: rama `claude/google-play-publish-checklist-t7hnhk`:
**preparación para publicar + i18n + auditoría de docs**. (1) Modo de prueba
**seguro en release**: se conserva pero queda inerte en el AAB de Play salvo
`--dart-define=BRIX_TESTMODE=true`. (2) **i18n**: idioma por defecto/reserva
ahora **inglés** (antes español); se enrutaron por l10n textos que salían en
español en crudo (selector de música, segmentos de la ruleta, badges de la
tienda). (3) Borradores legales de `docs/publicacion/` rellenados y
`docs/PUBLICACION_ANDROID.md` actualizada. (4) **Auditoría de toda la
documentación** contra el código (Hive, rutas, economía, jugabilidad, música,
i18n). Antes: rama `claude/fix-real-purchases-flow`: **puesta a punto
de compras reales** — precios localizados desde la tienda, estado "compra
pendiente" (Ask to Buy) resuelto en la UI, aviso de compras simuladas limitado a
web, y permiso `BILLING` explícito en el manifiesto. Se sincronizó
`docs/COMPRAS_REALES.md` (estaba desactualizado: decía que `android/` no
existía). Antes: rama `claude/game-economy-purchase-motivation-gjp7pt`:
**motivación de compra de gemas** (chip de gemas en Home, oferta de bienvenida,
nudge post-carrera, puente canjería→Tienda, faucet de misiones visible) +
canjería ordenada de menor a mayor y arreglo del doble-canje de cosméticos. No
cambia ningún importe de la economía: solo visibilidad y rutas de conversión.
Detalle e impacto en `docs/ECONOMIA.md`. Antes: `claude/game-pre-deployment-fixes-r1zovq`
(PR #39): revisión de economía + pantalla Billetera._

## 1. Qué es el proyecto

**Run For Win**: endless runner pseudo-3D (estilo Subway Surfers, 3 carriles,
Flutter + Flame) con un **creador de personajes de bloques** (marca **Brix**) y
peleas contra un jefe al final de cada mundo.

**Objetivo inmediato: MVP v1 en Google Play** — app **totalmente autónoma** (sin
backend, sin API, sin red) **con pagos reales** vía Google Play Billing. La web
(GitHub Pages) queda como demo/escaparate con compras simuladas. iOS, después.

## 2. Decisiones de producto (firmes)

- **Público: niños (<13)** → aplica COPPA / GDPR-K / reglas de tiendas Kids.
- **Marca:** el producto se llama **"Run For Win"**; el estilo de bloques es
  **"Brix"** (rebranded fuera de LEGO por riesgo de IP). Codename de código:
  `BrixRun` (`BrixRunApp`, `BrixRunGame`). Paquete Dart: `run_for_win`.
- **Plataformas objetivo:** **Android primero** (MVP v1 en Google Play), iOS
  después. La web queda como demo/funnel.
- **SIN backend ni API en el MVP v1** (decisión del usuario, julio 2026): la app
  es autónoma; el progreso vive en Hive local y los pagos los cobra la tienda de
  Google. `docs/BACKEND-PAGOS.md` queda **archivado como post-MVP**.
- **Monetización: solo IAP, SIN anuncios en NINGUNA plataforma** (decisión del
  usuario). Motor de ingresos: **cosméticos (IAP) + gemas + suscripción VIP**.
  → No se construye `AdService` ni anuncios recompensados.
- **Cumplimiento infantil:** compuerta parental antes de comprar; analítica
  **first-party** (sin SDK de terceros, requisito iOS Kids); **sin loot boxes con
  dinero real**; **sin pay-to-win**.

## 3. Arquitectura clave

- **Clean Architecture por features** (`domain/` · `data/` · `presentation/`),
  BLoC (`flutter_bloc ^9`), inyección con `get_it` (`core/di/injection.dart`).
- **Patrón interfaz + implementación** para todo servicio externo, resuelto por
  plataforma en `injection.dart`:
  - `StoreRepository` → **`InAppPurchaseStoreRepository` en móvil** (pagos
    reales) y `StubStoreRepository` en web (simulados, el plugin no soporta web).
  - `AnalyticsService` → `LocalAnalyticsService` (local, nunca sale del móvil).
  - `ScoreRepository` → `ScoreLocalRepository` (ranking por dispositivo).
- **Hive escrito a mano** (NO `hive_generator`/`build_runner`). `typeId` usados:
  `0` CharacterModel · `1` CharacterAppearanceModel · `2` WalletModel ·
  `3` ScoreModel · `4` EntitlementsModel · `5` AnalyticsEventModel.
  **Próximo typeId libre: `6`.** (EntitlementsModel typeId 4 añadió los **campos**
  `HiveField(5) totalGemsEarned` —los registros viejos asumen ganado = saldo
  actual— y `HiveField(6) processedPurchaseIds` —transacciones ya concedidas,
  acotada a 100; los registros viejos la leen vacía—. Añadir un campo no consume
  un typeId nuevo.)
- **Cajas Hive:** `characters`, `wallet`, `missions`, `scores`, `entitlements`,
  `analytics_events`, `analytics_meta`.
- **Rutas (`go_router`, `core/router/app_router.dart`):** `home`, `gallery`,
  `editor-new`/`editor-edit`, `presets`, `worlds` (acepta `?character=<id>`),
  `roulette`, `wallet` (`/wallet`, billetera), `store` (`/store`), `gems`
  (`/gems`), `analytics-debug` (`/debug/analytics`), `pre-run`, `runner`,
  `ranking`.

## 4. Qué está construido

### Plataforma Android (MVP v1)
- **`android/` generado y configurado**: applicationId **`com.iron_coding.runforwin`**
  (inamovible tras publicar), etiqueta "Run For Win", **orientación vertical
  fija**, compileSdk/targetSdk 36, minSdk 24.
- **Firma de release** leída de `android/key.properties` (ignorado por git, con
  plantilla `key.properties.example`); si falta, la build de release **falla**
  con instrucciones. Para probar en local sin keystore:
  `--android-project-arg=allowDebugSigning=true` (firma de depuración, no vale
  para Play).
- `versionCode`/`versionName` desde `pubspec.yaml` (`1.0.0+1`).

### Monetización y economía
- **Pagos reales cableados** (`in_app_purchase`): en móvil se registra
  `InAppPurchaseStoreRepository`; en web sigue el stub. Verificado que la build
  web sigue compilando con el adaptador importado.
  - **Precios reales localizados**: la Tienda pide los precios a la tienda al
    abrirse (`StoreRepository.loadPrices` → `queryProductDetails`) y muestra la
    moneda del usuario; el `priceLabel` del catálogo es solo respaldo.
  - **Compra pendiente (Ask to Buy)** contemplada: al llegar `pending` se
    desbloquea la UI con el aviso `iap_purchase_pending`; el beneficio se
    concede al confirmarse y se ve al recargar.
  - **Aviso "compras simuladas" solo en web** (antes salía también en móvil).
  - **Permiso `com.android.vending.BILLING`** declarado explícito en el
    manifiesto de Android.
- **Rebrand LEGO → Brix** (visible + interno: ids, paquete, assets).
- **Tienda** (`features/monetization`, `/store`) con catálogo. SKUs:
  `bundle_starter`, `vip_monthly`, `vip_yearly`, `gems_small`, `gems_medium`,
  `gems_large` — **hay que darlos de alta en Play Console con esos mismos IDs**
  (`vip_yearly` y `gems_large` son nuevos).
- **Compuerta parental** (`ParentalGate`) obligatoria antes de comprar.
- **Entitlements** en Hive (gemas, `totalGemsEarned`, `subscriptionActive`,
  poseídos, `adsRemoved` vestigial).
- **Canjería de gemas** (`/gems`): precio fijo y determinista (kid-safe). Vende
  **cosméticos exclusivos** (piezas `premium`, no comprables con monedas) y
  paquetes de monedas; entregados sobre el wallet existente.

### Retomar la carrera pagando (revive) — ver `docs/ECONOMIA.md`
- **Continuar tras morir** en las 8 pistas: al recibir un golpe mortal aparece un
  overlay "¿Seguir corriendo?" **antes** del Game Over; pagar retoma la carrera en
  el mismo punto (con invulnerabilidad breve). Coste **híbrido creciente**: 1.ª/2.ª
  con monedas (100/250 🪙), 3.ª+ con gemas (20/40/80…💎, con tope). Continuaciones
  ilimitadas mientras alcance el saldo; si no puede/ rechaza → Game Over.
  Kid-safe (moneda ganable jugando, no pay-to-win, sin azar). Sumidero nuevo de
  monedas y gemas; el gasto se refleja solo en la Billetera. Política pura en
  `features/runner/domain/entities/continue_cost.dart`; lógica en
  `brix_run_game.dart` (`continueRun`/`declineContinue`) y overlay en
  `runner_page.dart`. **No** añade typeId Hive (contador per-carrera; **6 sigue
  libre**). Eventos de analítica `continue_offer/purchase/decline`.

### Revisión de economía + Billetera (última sesión — ver `docs/ECONOMIA.md`)
- **Misiones ahora pagan de verdad**: al completarse acreditan sus monedas
  (`EarnCoinsEvent`) y regalan **+1 💎** (faucet gratuito). Antes se mostraban
  pero nunca se otorgaban.
- **Bonus de victoria 500 → 200** (freno a la inflación de monedas).
- **Cosméticos premium exclusivos** (`CatalogEntry.premium`): `capa vampiro` y
  `botas propulsión` solo por gemas; en el editor salen con 💎 → Tienda.
- **Escalera de gemas** con bonus creciente (200/1.99 · 550/4.99 · 1200/9.99) +
  **pack de bienvenida** ($2.99: skin exclusivo + 150💎 + 1000🪙) + **VIP anual**
  ($29.99). Tarjetas con etiquetas de marketing (`StoreProduct.badge`).
- **Seguimiento de gemas ganadas** (`Entitlements.totalGemsEarned`, +
  `StoreRepository.grantGems`) para el desglose de la billetera.
- **Pantalla Billetera** (`/wallet`, en `features/economy`): se abre al tocar las
  monedas en Home; muestra saldos, ganado/gastado/saldo de monedas **y** gemas,
  y logros (piezas, mundos, racha, VIP).
- **Editor**: botones de guardar/jugar más grandes, nombre limitado a 18
  caracteres, y **eliminada la etiqueta de tipo** ("Héroe/Villano").
- **Desbloqueo de mundos por acumulación**: un mundo se abre cuando
  `Wallet.totalCoinsEarned >= unlockCost` (permanente; no baja al gastar).
  Costes escalonados (galaxy 500 … robot_city 8000). Barra de progreso en la
  tarjeta. Ver `docs/MONETIZACION.md` y `docs/JUGABILIDAD.md`.

### Analítica
- **First-party, local** (`features/analytics`): `AnalyticsService.track(...)`,
  resumen de funnel + retención D1/D7, y **panel de depuración** (`/debug/analytics`,
  accesible desde la hoja del modo de prueba). Eventos: `app_open`, `run_start`,
  `run_victory`, `run_death`, `roulette_spin`, `store_open`, `gem_store_open`,
  `gem_redeem`, `parental_gate_*`, `purchase_*`.

### Herramientas de desarrollo
- **Modo de prueba** (`core/test_mode/test_mode.dart`): mantener pulsado el
  título "RUN FOR WIN" en el Home → interruptor. Desbloquea todo (ruleta,
  accesorios, mundos), hace la pista muy corta (20 m) y el jefe débil (1 corazón).

### Ritmo de partida y ajustes de juego
- **Pistas dimensionadas por duración objetivo**, no por porcentaje
  (`worldTrackMeters`: **500 … 1100 m** → de 2,2 min en la pista inicial a
  3,8 min en la última, **media ≈ 3 min**). Antes: 4-6,5 min (media 5,3).
  ⚠️ **Ojo con la aritmética al retocarlas:** la velocidad sube con el tiempo
  (220 px/s +12 cada 5 s), así que la duración **no** es proporcional a la
  distancia — el primer intento (−20 % de metros) solo quitó un 14 % de tiempo.
  Referencias con la velocidad actual: 2 min ≈ 430 m · 2,5 min ≈ 590 m ·
  3 min ≈ 775 m · 3,5 min ≈ 975 m.
- Con las pistas se reescalaron sus dos dependencias: **umbrales de zona**
  (200/600) y **objetivos de las misiones de distancia** (100/250/450), para que
  la dificultad progrese igual y las misiones sean alcanzables ya en el primer
  mundo (500 m).
- **Economía sin retocar a propósito:** se gana ~40 % menos monedas por carrera,
  pero las carreras duran ~42 % menos, así que las monedas por minuto quedan
  igual y las victorias (+500) llegan más a menudo. Los costes de desbloqueo de
  mundos siguen valiendo.
- **HUD sin contador de metros**: el avance lo comunica la barra vertical de
  progreso de la derecha; los metros se ven en el resumen final.
- **Atajo del modo de prueba endurecido**: hay que mantener pulsado el título
  10 s (antes 500 ms), sin pista visual.
- **Icono propio** generado por código (`tool/gen_icon.dart`, arte en
  `tool/app_icon_art.dart`): **mosaico cuadrado azul Brix con el busto del
  personaje por defecto del editor** (`CharacterAppearance.newCharacter`).
  Clásico en 5 densidades + adaptativo (Android 8+) + 512² para la ficha; splash
  azul Brix. En Android 8+ la forma la recorta el launcher (círculo en Pixel,
  squircle en Samsung), así que el fondo adaptativo es **transparente** y el
  mosaico va entero dentro de la zona segura (66 dp): se ve cuadrado en
  cualquier teléfono, algo más pequeño que los iconos redondos vecinos.
  Simulación en `docs/publicacion/icono-preview.png`. Si cambia el personaje por
  defecto, regenerar; `test/app_icon_test.dart` valida los PNG empaquetados.

### Música por mundo
- **2 pistas por mundo en `.mp3`** (16 en total), elegibles antes de correr:
  una enérgica (`_1`) y una tranquila (`_2`). Catálogo en
  `features/runner/domain/entities/world_music.dart`; reproducción en bucle
  (`AudioService.playMusic`). Se migró de `.wav` sintetizados a `.mp3` generados
  con **Suno** + REAPER. **Flujo de producción, ajustes de exportación y los
  prompts (v1 en uso + v2 guardados) en `docs/MUSICA.md`.**

### Sonido de la ruleta y clic de botones
- **Ruleta diaria con sonido y frenado real**: sale disparada y frena poco a
  poco; zumbido de arranque, música de feria en bucle que se apaga al frenar,
  «clac» sincronizado con cada separación que pasa bajo el puntero (cada vez
  más espaciado) y fanfarria al parar. Detalle en `docs/JUGABILIDAD.md`.
- **Clic + vibración en todos los botones** vía `UiFeedback`; en el editor de
  personaje (chips, colores, pestañas, capa, guardar) además el efecto de
  hundirse y rebotar (`Pressable`). Convención en `docs/DESARROLLO.md` (Audio).
- Sonidos **sintetizados** con `tool/gen_ui_sfx.py` (sin muestras de terceros).
- Quedan fuera a propósito: la pantalla de error de arranque y la de analítica
  de depuración.

### Pulido de juego (calidad, no monetización)
- Atajo **"▶ Jugar"** en galería + **"Guardar y jugar"** (icono bandera) en el
  editor, llevando al selector de mundos con el corredor preseleccionado.
- **Recompensas de victoria**: +200 monedas (bajó de 500 por balance de economía,
  ver `docs/ECONOMIA.md`), +2500 score, +400/embestida.
- **Efecto de derrota del jefe**: estallido de escombros + ondas + desvanecido.
- **Sacudida de pantalla** (embestida y K.O.).
- **Movimiento del jefe en pelea**: respiración, embestida al atacar, inclinación.
- **Corredor más abajo y vista despejada**: `playerBaseY` bajó de `0.81 → 0.88`
  (aplica a las 8 pistas) para dejar más recorrido visible por delante y más
  tiempo de reacción; el dock de power-ups y la barra de distancia se bajaron
  también. La colisión sigue en `depth == 1.0`, que se dibuja a la altura de
  `playerBaseY`, así que los obstáculos golpean en la nueva posición del corredor
  sin tocar la lógica de colisión. Cubierto por `test/player_position_test.dart`.
  Ver `docs/JUGABILIDAD.md`.
- **Comodines reconocibles** (escudo, imán y rayo): en pruebas en el móvil los
  niños no sabían si debían tomarlos. Ahora se ven en la pista **idénticos** a
  su casillero del tacómetro: un único `PowerupBadgePainter` con la identidad
  (color + emoji) en un solo sitio. Antes la pista pintaba círculos con otro
  azul, un 🛡 sin emoji de color y nada de emoji de lejos. Al recogerlos sale un
  aviso localizado (`🛡️ ¡ESCUDO!`, etc.) y su casillero rebota. Ver
  `docs/JUGABILIDAD.md` y `test/powerup_visual_test.dart`.
- **Orientación vertical forzada** (`core/orientation/portrait_lock.dart`): en
  nativo se bloquea con `SystemChrome` + el manifest de Android; en web la PWA
  la declara en `manifest.json` e `index.html` intenta
  `screen.orientation.lock('portrait')`. En una pestaña normal del navegador
  móvil (donde no se puede rotar por código) `PortraitGate` tapa el juego con un
  aviso de "gira tu teléfono" y pausa la partida en curso hasta volver a
  vertical. Si algún día se genera `ios/`, dejar solo las orientaciones portrait
  en `Info.plist` (`UISupportedInterfaceOrientations`).

## 5. Pendiente

### Para lanzar el MVP v1 (bloqueadores, ninguno es código de la app)
- ~~**Icono y splash propios**~~ → **hecho**: icono generado por código
  (`tool/gen_icon.dart`, 5 densidades + adaptativo + 512² para la ficha) y splash
  azul Brix. Muestra el personaje por defecto (piel media, pelo que tapa el
  stud); habrá que regenerarlo si se rediseña el _trade dress_.
- **Productos IAP dados de alta** en Play Console con los IDs del catálogo
  (los 6: `bundle_starter`, `vip_monthly`, `vip_yearly`, `gems_small`,
  `gems_medium`, `gems_large`).
- **Política de privacidad en URL pública** + Data Safety + IARC + "Diseñado
  para familias" (borradores en `docs/publicacion/`).
- **Keystore de subida** creado y `android/key.properties` rellenado.
- **Rediseño del _trade dress_** (riesgo de IP).
- ~~**Decidir qué hacer con el "modo de prueba"**~~ → **resuelto**: se conserva
  pero queda **inerte en release** (`TestMode.isAvailable` es `false` salvo con
  `--dart-define=BRIX_TESTMODE=true`). En debug/profile funciona igual; el AAB de
  Play no permite activarlo. Ver `core/test_mode/test_mode.dart` y el README.
- **Verificar `flutter build appbundle --release` en local** (este entorno remoto
  no tiene Android SDK: `dl.google.com` está bloqueado por la política de red).
  En la máquina Windows del usuario la build tampoco se pudo verificar todavía:
  Gradle no logra descargar su distribución por la inspección TLS de la red
  (error PKIX de Java) y faltan en caché AGP 9.0.1 / Kotlin 2.3.20.
- **Pendiente de la auditoría (no hecho aún):** F-007 (rango de SDK en
  `pubspec.yaml`: subirlo cambia la versión de lenguaje y el estilo de
  `dart format`, hacerlo junto con el formateo), F-034 (CI: ya **fija Flutter
  3.44.8** en `deploy-web.yml`; faltan `dart format` y build de Android),
  F-014/F-040 (música en segundo plano y ajustes de sonido persistentes), F-017
  (canje de gemas no atómico, riesgo bajo), F-024 (`ios/`), F-026–F-028 (legal,
  IP y fichas: no es código).
- **Subir de Flutter ≥ 3.47** exige migrar los imports de
  `package:flutter/material.dart` a `material_ui` (y `Global*Localizations` a
  `material_ui`/`cupertino_ui`): esa versión los marca como obsoletos y
  `flutter analyze` falla con ~59 avisos. Hacerlo en una rama propia y luego
  cambiar `FLUTTER_VERSION` en el workflow.

### Post-MVP (no bloquea)
- **Pase de temporada** (cosméticos estacionales).
- **Cosméticos _legendary_ comprables con monedas** (techo a la progresión gratis).
- **Backend** (validación de recibos, vencimiento de suscripción, ranking global,
  analítica agregada) → `docs/BACKEND-PAGOS.md`, archivado.

### v2 (planificado, no tocar en el MVP)
- **API de validación de pagos** (hoy el MVP es autónomo; cobra Google Play).
  Diseño en `docs/BACKEND-PAGOS.md`.
- **Volver a 4 pistas de música por mundo** (añadir `_3` y `_4`; hoy hay 2). Los
  **16 prompts nuevos ya están guardados** en `docs/MUSICA.md` §6, junto con los
  pasos de código (ampliar `world_music.dart` y ajustar `world_music_test.dart`
  de 2 a 4).

_Hecho recientemente:_ producto "Quitar anuncios" retirado del catálogo (ya no
hay anuncios; `adsRemoved` se conserva por estabilidad de esquema). **Beneficios
VIP reales** implementados (`features/monetization/domain/entities/vip_perks.dart`):
**gemas diarias** reclamables en la Tienda (`claimVipDaily`, +25 💎/día) y
**multiplicador de monedas ×1.5** en carrera (`BrixRunGame.coinMultiplier`, leído
vía `StoreRepository.entitlementsSync()`).

## 6. Acciones del usuario (no-código)

- Publicar en **Google Play** y **dar de alta los productos** (mismos SKUs que en
  `store_product.dart`). App Store, más adelante (`ios/` aún no existe).
- **Política de privacidad** + formularios de Data Safety / categoría Kids.
- **Rediseño visual del _trade dress_** (minifigura, studs, acabado plástico) —
  es el riesgo de IP real. Painters afectados: `character_preview.dart`,
  `coin_component.dart`, `background_component.dart`, `obstacle_component.dart`,
  `scenery_component.dart`, `appearance_colors.dart`.
- ~~Backend para validar recibos~~ → **descartado en el MVP v1**. El diseño
  queda archivado en `docs/BACKEND-PAGOS.md` por si se retoma.

## 7. Notas operativas

- **Algunas sesiones remotas no traen toolchain Flutter/Dart** (se puede
  instalar el SDK: `storage.googleapis.com` está permitido). **El Android SDK NO
  se puede instalar** ahí: `dl.google.com` está bloqueado → la build de Android
  se verifica siempre en local. Objetivo: `analyze` en 0 issues.
- El proyecto **tiene `analysis_options.yaml`** con el set recomendado de
  `flutter_lints` (rama de auditoría de performance). Objetivo firme:
  mantener `flutter analyze` en **0 issues**. El CI lo verifica en cada push/PR
  (job `test`: `flutter analyze` + `flutter test`).
- **Rama de desarrollo:** las correcciones pre-despliegue y la economía se
  mergearon a `main` (PR #39). La documentación se actualiza en
  `claude/docs-economia-billetera` (PR → `main`).
- **No tocar** el nombre del repo/URLs `/lego-custom-character/` (GitHub Pages)
  sin renombrar el repo en GitHub.
- Docs relacionadas: `ECONOMIA.md` (balance económico completo), `MONETIZACION.md`,
  `BACKEND-PAGOS.md`, `JUGABILIDAD.md`, `ARQUITECTURA.md`, `DESARROLLO.md`.
  Documentación de tiendas (política de
  privacidad, términos, ficha, formularios, checklist) en **`docs/publicacion/`**
  (borradores con marcadores `[...]` por rellenar).
