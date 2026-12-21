# Run For Win — Instrucciones de proyecto para Claude Code

## Contexto y decisiones (léelo al iniciar una sesión)

> Estado completo, arquitectura, lo construido y lo pendiente en
> **`docs/ESTADO-PROYECTO.md`**. Léelo antes de trabajar en monetización o
> economía. Resumen de decisiones **firmes**:

- **Público: niños (<13)** → COPPA / reglas Kids de las tiendas.
- **Marca:** producto **"Run For Win"**; estilo de bloques **"Brix"** (fuera de
  LEGO). Codename de código: `BrixRun`. Paquete Dart: `run_for_win`.
- **Objetivo:** publicar nativo en **iOS + Android** (la web es solo demo).
- **Monetización: solo IAP, SIN anuncios en ninguna plataforma.** Motor:
  cosméticos (IAP) + gemas + suscripción VIP. **No construir anuncios.**
- **Kids-safe:** compuerta parental antes de comprar; analítica **first-party**
  (sin SDK de terceros); sin loot boxes con dinero real; sin pay-to-win.
- **Patrón:** servicios externos detrás de interfaz + **stub** (Store, Analytics,
  Score); pasar a real = una línea en `core/di/injection.dart`.
- **Hive a mano**, `typeId` en uso 0–5, **próximo libre: 6**.

## Flujo de trabajo Git

**Nunca hacer push directo a `main` ni a `dev`.** Ramas:
rama de cambio (`fix-…` / `feat-…`) ──PR──▶ `dev` ──PR──▶ `main`

1. Crear la rama del cambio desde `dev` (p. ej. `fix-icon`, `feat-tienda`)
2. Hacer push de esa rama y crear el Pull Request con `mcp__github__create_pull_request` (base: `dev`)
3. El usuario aprueba y mergea — Claude nunca mergea de forma autónoma
4. Tras el merge en `dev`, el CI despliega el sitio de **pruebas** (`/dev/`) y
   borra la rama del cambio en GitHub (`borrar-ramas-mezcladas.yml`). La copia
   local se limpia con `git fetch --prune` + `git branch -d <rama>`.
5. Validado en `dev`, el usuario abre el PR `dev` → `main`; al mergear, el CI
   despliega el sitio **principal**. Los PR hacia `main` solo se aceptan desde `dev`.

## Ramas

- `dev` → integración y pruebas (base de los PR de cada fix/feat)
- `main` → producción (solo recibe PR desde `dev`)

## Deploy

- Push a `dev` → `https://yesithv.github.io/lego-custom-character/dev/`
- Push a `main` → `https://yesithv.github.io/lego-custom-character/` (conserva `dev/`)
- Usa `peaceiris/actions-gh-pages@v4` → rama `gh-pages`
- El check **"PR a main solo desde dev"** falla si un PR a `main` no viene de `dev`

> **Configuración requerida en GitHub (una sola vez):**
> Settings → Pages → Source → **Deploy from a branch** → rama: `gh-pages`, carpeta: `/ (root)`
> Para que el check bloquee el merge: Settings → Branches → regla de `main` →
> marcar **"PR a main solo desde dev"** como check obligatorio.
> `dev` debe tener un ruleset con **Restrict deletions** para que nunca se borre.

## Stack técnico

- Flutter 3.44+ / Dart 3.12+ con Flame 1.18.0
- BLoC pattern (`flutter_bloc ^9.x`) + Hive para persistencia local
- TypeAdapters de Hive escritos a mano — **no usar `hive_generator` ni `build_runner`**
- Audio: `audioplayers ^6.0.0`; efectos `.wav` y música `.mp3` en `assets/audio/`
- Build web: `flutter build web --release --base-href "/lego-custom-character/"`
  (sitio de pruebas: `--base-href "/lego-custom-character/dev/"`)
