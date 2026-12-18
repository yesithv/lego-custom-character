# Run for Win — Comprehensive Flutter Game Audit

> **Audit date:** 2026-12-18 · **Repository:** `yesithv/lego-custom-character` · **Branch / commit:** `main` @ `8eb63da`
> **Companion file:** [`RUN_FOR_WIN_TEST_MATRIX.md`](./RUN_FOR_WIN_TEST_MATRIX.md) (validation matrix; finding IDs `F-nnn` below are cross-referenced there)
> **Nature of this audit:** read-only. No application source, configuration, asset, dependency, workflow or lock file was modified; nothing was committed, pushed or released. Only these two Markdown files were added to the repository root.

## Evidence legend (used throughout)

| Tag | Meaning |
|---|---|
| **[CMD]** | Output of a command actually executed in this audit (logs kept outside the repo). |
| **[EXEC]** | Behaviour reproduced by a probe test actually executed in a **scratch copy outside the repository** (see Appendix A). |
| **[INSP]** | Source-code inspection only (file:line cited). Not executed. |
| **[CALC]** | Value derived arithmetically from constants in the code; not measured at runtime. |
| **[DOC]** | Claim made by the repository's own documentation; not independently verified. |
| **[NV]** | **NOT VERIFIED** — could not be checked in this environment (no internet, no device, no iOS toolchain, no build, no profiler). |

Finding classes: CONFIRMED DEFECT · POTENTIAL DEFECT · MISSING VALIDATION · ARCHITECTURAL RISK · SECURITY RISK · PERFORMANCE RISK · USABILITY ISSUE · STORE PUBLICATION BLOCKER · IMPROVEMENT OPPORTUNITY.
Severity: Critical / High / Medium / Low (not inflated). Effort: **S** ≤ 0.5 day, **M** 1–3 days, **L** > 3 days (rough, single developer).

---

## 1. Executive summary

**Overall assessment.** Run for Win is a well-organised, unusually well-documented hobby project. The static baseline is healthy: `flutter analyze` reports **0 issues** and all **184 existing tests pass** [CMD]. The architecture (Clean-Architecture-per-feature, BLoC, GetIt, Flame) is consistent and proportionate. The distance to a **publishable mobile product** is not mainly engineering polish; it is (a) **store/legal/administrative readiness** (no `ios/` project, no release keystore, draft privacy/kids documents, an acknowledged IP/trade-dress risk, missing listing assets), (b) **hardening of the real-money path** (IAP error handling, idempotency, restore), and (c) a **handful of gameplay/economy logic defects** that were reproduced by execution.

**Counts (40 findings; details in §21).**

| Class | Count |
|---|---:|
| CONFIRMED DEFECT (executed or deterministic from source) | **8** |
| POTENTIAL DEFECT | 10 |
| ARCHITECTURAL RISK | 2 |
| PERFORMANCE RISK | 2 |
| SECURITY RISK | 2 |
| STORE PUBLICATION BLOCKER | 5 |
| MISSING VALIDATION (as findings) | 4 |
| USABILITY ISSUE | 4 |
| IMPROVEMENT OPPORTUNITY | 3 |
| **Total** | **40** |

Severity distribution: Critical **0**, High **6**, Medium **14**, Low **20**.
No *Critical* finding was found: nothing prevents essential gameplay on the code paths examined, and the local-only economy limits the blast radius of integrity issues.

**Critical-path findings worth reading first**

1. **F-001 (Medium, [EXEC])** — Tapping *Play again* within 500 ms of Game Over freezes the new run and records the abandoned run as `0` coins.
2. **F-003 (Medium, [EXEC])** — The play-streak logic is wrong in both directions: a **second run on the same day resets the streak to 1** (4 → 1), while a **47-hour gap does not break it** (5 → 6). The streak gates the VIP chest (`runStreak >= 3`), so players who play several runs per day can essentially never earn it, while players skipping days can.
3. **F-005 / F-010 / F-011 / F-012 (Medium, [EXEC]/[INSP])** — Real-money path: IAP stream errors are swallowed and `buy()` hangs; consumable grants are not idempotent per transaction; paid cosmetic bundle grants are not re-applied on restore; the store UI can stay busy forever.
4. **F-009 (High, [INSP])** — The parental gate is a 3-option multiplication of numbers 3–9, unlimited attempts, while the product declares a **6–8 age band** — it is plausibly solvable (or guessable at 1/3) by the target players.
5. **F-024…F-028 (High/Medium blockers)** — No `ios/` project; no upload keystore and a silent debug-signing fallback; privacy/kids documents are drafts; IP/trade-dress redesign unresolved; store art and IAP products not created.
6. **F-033 (High)** — 48 of 122 `lib/` Dart files are never loaded by any test (all pages, `main.dart`, DI, router, the IAP adapter, all Hive data sources, the whole analytics feature).

**Final readiness assessment** (evidence-based; no numeric scores)

| Target | Assessment | Basis |
|---|---|---|
| **Web (GitHub Pages demo)** | **PARTIALLY READY** | CI analyzes, tests and builds; deploy gated to `main`. Runtime behaviour, audio autoplay, browser matrix **[NV]**. PWA manifest has no icons (F-008); `/ranking/*` deep link throws (F-006). |
| **Android (app)** | **PARTIALLY READY** | Native project, IAP adapter, icons, portrait lock exist [INSP]. No keystore; release build/AAB **never verified** (Android licences not accepted on this machine [CMD]); runtime **[NV]**. |
| **iOS (app)** | **NOT READY** | No `ios/` directory at all [INSP]. |
| **Google Play (store)** | **NOT READY** | Own checklist: 31 unchecked / 13 checked items [CMD]; hard blockers listed in repo docs; requirements currency **[NV]** (offline). |
| **Apple App Store (store)** | **NOT READY** | No iOS project, no Apple account/config evidence; requirements **[NV]**. |

Publication is realistic for **Android first**, after the blockers in the section **"What Must Be Fixed Before Publishing Run for Win"** (just before §28) are closed.

---

## 2. Audit scope and methodology

**Scope.** All accessible repository components: `pubspec.*`, `analysis_options.yaml`, `lib/` (122 Dart files), `test/` (26 files), `assets/` (24 audio files), `android/`, `web/`, `.github/workflows/`, `tool/`, `docs/`, `.claude/launch.json`. Not present: `ios/`, `integration_test/`.

**Constraints chosen for this audit (by the project owner):**
- **Execution depth:** static inspection + `flutter analyze` + format check + `flutter test` (+ coverage) only. **No** web build, **no** APK/AAB build, **no** emulator/device/browser run, **no** profiling.
- **Internet:** not used by the auditor. Therefore current Google Play / Apple requirements, `pub outdated` and dependency advisories are **[NV]**. Anything recalled from memory is explicitly labelled *"unverified recollection — re-check against official documentation"*. (Note: `flutter doctor` performs its own reachability checks as part of its normal output; that is not auditor research.)
- **Web reference:** the repository's own build only (no live-site comparison).

**Method.**
1. Baseline commands and project inventory (lead auditor).
2. Four read-only exploration passes (engine/gameplay; economy/IAP/security; UI/state/accessibility; platform/CI/store/tests).
3. **Every finding in this report was re-verified by the lead auditor** against source (file:line) or by execution. Several preliminary observations were **corrected or dropped** (see box below).
4. **Reproduction probes** were executed in a scratch copy of the project *outside* the repository (`flutter test` against fakes/mocks of the real classes) to upgrade suspicions to **[EXEC]** evidence or to refute them (Appendix A).
5. Synthesis into the register (§21), roadmap (§24) and the companion test matrix.

> **Preliminary observations corrected or dropped during verification**
> - *"Obstacle tunnelling at large `dt`"* — **refuted for obstacles**: they are resolved once, flag-based, when `depth ≥ 1.0` (`collision_system.dart:12-55`). Only *pickups* use a depth window (kept as low-severity F-015).
> - *"Double charge on continue via rapid taps"* — **mitigated**: the continue overlay has a `_busy` guard (`runner_overlays.dart:116,129-137`).
> - *"JDK 11 vs Java 17 mismatch"* — **dropped**: `flutter doctor` shows Flutter uses Android Studio's JBR **21** [CMD]; the PATH `java` (11) is not what Gradle runs under Flutter.
> - *"`.github/modernize/` ships in the repo"* — **dropped**: not tracked (`git ls-files` returns none) [CMD].
> - *"Parental gate coverage unclear"* — **resolved**: the only real-money call site (`store_page.dart:86`) is preceded by `ParentalGate.show` (`:79`) [INSP].
> - *"No lifecycle handling"* — **refined**: Flame pauses the engine when backgrounded by default (`flame_game.dart:321-345`, Flame 1.38.0 in the pub cache) [INSP]; what is missing is **audio** handling (F-014).
> - Per-file test counts from a text search were wrong for three BLoC test files; exact counts below come from the JSON test reporter [CMD].

**What this audit cannot claim.** Runtime correctness on any device/browser, frame rate, memory, battery, store acceptance, legal adequacy (IP, COPPA), or current store policy.

---

## 3. Environment and execution evidence

| # | Command (run from repo root) | Result | Evidence |
|---|---|---|---|
| 1 | `flutter --version` / `dart --version` | Flutter **3.44.8** (stable, rev `058e0af2c2`, 2026-07-23), Dart **3.12.2**, DevTools 2.57.0 | [CMD] |
| 2 | `flutter doctor -v` | Flutter ✓; Windows ✓; **Android toolchain ! — SDK 36.1.0, build-tools 36.1.0, JBR 21.0.9, "Some Android licenses not accepted"**; Chrome ✓; Visual Studio ✗ (not needed); devices: Windows, Chrome, Edge | [CMD] |
| 3 | `flutter pub get --offline --enforce-lockfile` | `Got dependencies!` (7 packages have newer, constraint-incompatible versions); **`git status` clean afterwards** | [CMD] |
| 4 | `flutter pub deps --no-dev --style=compact` | OK (production tree captured) | [CMD] |
| 5 | `flutter analyze --no-pub` | **No issues found** (13.1 s) | [CMD] |
| 6 | `dart format --output=none --set-exit-if-changed .` | **exit 1 — 67 of 149 files would be reformatted** (`Formatted 149 files (67 changed)`); nothing was written (`--output=none`) | [CMD] |
| 7 | `flutter test --no-pub --coverage --coverage-path <outside repo>` | **184 tests, all passed**, ~17 s | [CMD] |
| 8 | `flutter test --reporter json` (per-file counts) | 26 files; **184 executed, 0 skipped, 0 failed** | [CMD] |
| 9 | lcov analysis (script over the coverage file) | 74 of 122 `lib/` files loaded; **76.1 % line coverage of loaded files (5,742/7,544)**; 48 files never loaded | [CMD] |
| 10 | Probe tests in scratch copy (Appendix A) | **10 probes: 9 desired-behaviour assertions failed (defects confirmed; one of them, IAP-1, under simulated redelivery), 1 informational probe passed** | [EXEC] |
| 11 | Secret scan over 232 tracked files (regex for private keys, cloud tokens, `password/secret/api_key = "…"`) | **No matches**; `android/key.properties` and keystores are not tracked | [CMD] |
| 12 | Final `git status --short` | **Empty** before the two reports were written | [CMD] |

**Not executed (and why):** `flutter pub outdated` (needs network), `flutter build web/apk/appbundle` (out of agreed depth; Android licences also not accepted), any run on device/emulator/browser, DevTools/Instruments profiling, Playwright, store consoles.

**Environment limitations.** Windows host: **no Xcode/macOS → no iOS validation possible**. No physical Android device or emulator was used. Android SDK is installed but its licences are not accepted, so a release build would fail until `flutter doctor --android-licenses` is run (F-029).

---

## 4. Project inventory

### 4.1 Technology stack (verified, not assumed)

| Item | Finding | Evidence |
|---|---|---|
| Language / SDK | Dart 3.12.2, Flutter 3.44.8. `pubspec.yaml` declares `sdk: '>=3.0.0 <4.0.0'` but the lock requires `dart >=3.12.0`, `flutter >=3.44.0` | `pubspec.yaml:8`, `pubspec.lock:877-879` (F-007) |
| Rendering / engine | **Flame 1.38.0** (resolved; `pubspec.yaml:23` says `^1.18.0`; docs say 1.18) with a custom **pseudo-3D depth model** and `CustomPainter`-style `render()` in components; UI in Flutter widgets with Flame `GameWidget` overlays | `pubspec.lock`, `brix_run_game.dart:37-39,247` | 
| State management | **flutter_bloc 9.1.1** (Wallet, Mission, Ranking at app root; CharacterEditor per route) + widget-local state; game state lives in the Flame game object and `RunnerPage` | `main.dart:36-42`, `injection.dart` |
| DI | **get_it 9.2.1** service locator (also called directly from widgets: `sl<StoreRepository>()`, `sl<AnalyticsService>()`) | `injection.dart`, `runner_page.dart:90,158,244…` |
| Navigation | **go_router 17.3.0**, 13 routes; `extra` payloads for `/pre-run`, `/runner`, `/ranking/:worldId` | `app_router.dart:20-135` |
| Persistence | **Hive 2.2.3** (hand-written adapters, typeIds 0–5, 7 boxes: `characters`, `wallet`, `missions`, `scores`, `entitlements`, `analytics_events`, `analytics_meta`) | `injection.dart:44-61` |
| External services | **Google Play Billing / StoreKit via `in_app_purchase` 3.3.0** (mobile only; web uses a stub). **No HTTP client, sockets, `dart:io`, `url_launcher` or third-party SDK anywhere in `lib/`** [INSP, grep] | `injection.dart`, grep |
| Audio | `audioplayers` 6.8.1; 8 WAV effects + 16 MP3 tracks (11.06 MB total) | `audio_service.dart`, assets |
| Native integrations | Plugins: `audioplayers_android`, `in_app_purchase_android`/`_storekit`. Android activity `MainActivity.kt`; no custom native code | `android/` |
| Platforms in repo | `android/` ✓, `web/` ✓, **`ios/` ✗**, `integration_test/` ✗ | [INSP] |
| Build / deploy | GitHub Actions: `test` (analyze + test), `build` (web), `deploy` (gh-pages, `main` push only) | `.github/workflows/deploy-web.yml` |
| Android toolchain | AGP **9.0.1**, Kotlin **2.3.20**, Gradle **9.1.0**, Java/Kotlin target 17; `compileSdk=36`, `minSdk=24`, `targetSdk=36`, NDK `28.2.13676358` (Flutter 3.44.8 defaults, read from the SDK's `FlutterExtension.kt`) | `settings.gradle.kts:22-23`, `gradle-wrapper.properties:5`, `build.gradle.kts:25-38` |

### 4.2 Dependency inventory (lock: 111 packages — 13 direct main, 4 direct dev, 94 transitive)

| Direct (main) | Resolved | Direct (dev) | Resolved |
|---|---|---|---|
| flutter, flutter_localizations | SDK | flutter_test | SDK |
| flutter_bloc | 9.1.1 (bloc 9.2.1) | flutter_lints | 6.0.0 |
| equatable | 2.1.0 | bloc_test | 10.0.0 |
| flame | 1.38.0 | mocktail | 1.0.5 |
| hive / hive_flutter | 2.2.3 / 1.1.0 | | |
| go_router | 17.3.0 | | |
| audioplayers (+android) | 6.8.1 (5.3.0) | | |
| uuid | 4.6.0 | | |
| get_it | 9.2.1 | | |
| in_app_purchase (+android, +storekit) | 3.3.0 (0.5.2, 0.4.11) | | |
| cupertino_icons | (resolved in lock) | | |

`flutter pub get` reported 7 packages with newer incompatible versions (`jni_flutter`, `meta`, `package_config`, `platform`, `pub_semver`, `vm_service`, `yaml`) — all transitive/tooling [CMD]. **Outdated/advisory status for direct deps: [NV] (offline).** *Unverified recollection:* Hive 2.2.3 is the last release of the original `hive` package (a community fork exists) — re-check maintenance status before relying on it long term.

### 4.3 Size and structure

- `lib/`: **122 Dart files, ≈27,371 non-blank lines** [CMD]. Largest: `character_preview.dart` 3,121; `runner_overlays.dart` 1,646; `app_strings.dart` 1,369; `character_editor_page.dart` 1,140; `obstacle_component.dart` 1,010.
- `test/`: 26 files / 184 tests. `assets/`: 24 audio files (8 WAV = 0.23 MB, 16 MP3 = 10.83 MB). `docs/`: 19 Markdown files (Spanish).
- Features: `analytics`, `character_editor`, `economy`, `home`, `missions`, `monetization`, `ranking`, `runner`, plus `core/` (DI, router, l10n, theme, audio, orientation, test mode).

### 4.4 Execution flow

`main()` → `lockPortraitOrientation()` → `initDependencies()` (Hive init, adapters, 7 boxes opened sequentially, GetIt registrations) → `AnalyticsService.startSession()` → `AudioService.preload()` (not awaited) → `runApp(BrixRunApp)` → `MultiBlocProvider(Wallet, Mission, Ranking)` → `MaterialApp.router` + `PortraitGate` → **Home → (Gallery/Editor/Presets) → Worlds → Pre-run → Runner (Flame game + overlays) → Game-over / Victory / Continue → Ranking/Wallet** (`main.dart:18-65`, `app_router.dart`).

### 4.5 Initial technical risks (all carried into §21)

No `ios/`; no release keystore + debug-signing fallback; draft legal documents; IP/trade-dress risk acknowledged in docs; IAP error handling and idempotency; no startup failure recovery or global error handler; untested pages/IAP/Hive; thin accessibility support; unenforced formatting in CI.

---

## 5. Flutter and Dart architecture

### 5.1 Project architecture

- **Structure.** Clean-Architecture-per-feature (`domain/ data/ presentation/`), with repository interfaces, use cases (economy, character editor) and Equatable entities [INSP]. Service boundaries for external systems (`StoreRepository`, `AnalyticsService`, `ScoreRepository`) are behind interfaces with stub/local implementations, so going from stub → real is a one-line DI change (`injection.dart`).
- **Appropriateness.** For ~27 k lines with a money path and a game engine, the layering is **proportionate**, and consistently applied. **No re-architecture is recommended.** Targeted corrections only (below).
- **Cohesion / coupling observations.**
  - Widgets call the service locator directly (`sl<…>()` in pages) rather than receiving dependencies; acceptable for this size, but it makes widget tests need the real container or overrides (a reason pages are untested — F-033).
  - The paid-bundle grant is **split** between repository (entitlements) and UI (`UnlockPartEvent`, `EarnCoinsEvent` dispatched in `store_page.dart:105-112`), which is the root of F-011. Moving "apply purchase" into one use case would fix the coupling.
  - Game logic is split into `systems/` (`SpawnSystem`, `CollisionSystem`, `BossFightController`, `TutorialDirector`) as `part` files of `BrixRunGame` — good testability progress documented by the prior audit (`docs/AUDITORIA-PERFORMANCE-2026-08.md`).
- **Testability.** Domain/data and game-loop logic are testable (and tested). Presentation pages and the IAP adapter are not (see §19).

### 5.2 Widget architecture

- Disposal is handled where checked: editor text controller (`character_editor_page.dart:194-203`), home timer (`home_page.dart:312-324`), runner listener/game (`runner_page.dart:271-277`), overlay `AnimationController`s (`runner_overlays.dart:582-657`) [INSP].
- HUD isolation is good: a `ValueNotifier<HudData>` with value equality + `RepaintBoundary` (`runner_hud.dart:17-24`) — the prior audit's per-frame rebuild fix is present [INSP].
- **Large widgets/painters:** `character_preview.dart` (3,121 lines), `runner_overlays.dart` (1,646), `character_editor_page.dart` (1,140). Mixed responsibilities and high review cost (F-035). Rebuild/repaint cost under editor edits **[NV]** (F-038).
- `GestureDetector` wraps the whole `GameWidget` (`runner_page.dart:389-391`); overlay buttons consume their own taps; outside them taps reach the game gesture handlers.

### 5.3 State management

- **BLoC handlers use the default concurrent transformer** (`on<E>(handler)` with no `transformer:`) — e.g. `wallet_bloc.dart:28-34`. Combined with read-modify-write persistence (`wallet_repository_impl.dart:17-83,134-150`) this is a latent lost-update risk (F-019). The roulette UI has a `_spinning` guard (`daily_roulette_page.dart:81,102`), which mitigates the most obvious case.
- **Game state is not a single state machine.** `GamePhase {running, bossIntro, bossFight, bossDefeated, victory}` plus independent flags (`isAlive`, `awaitingContinue`, `continuesUsed`, power-up flags, page-level `_isPaused`, `_showChest`) [INSP]. Invalid combinations are possible in principle; the confirmed one is F-001 (restart vs. delayed game-over callback).
- **State restoration:** none (a run is lost on process death); acceptable for an endless runner, but should be a conscious decision. Run state is not persisted, so app kill mid-run loses unbanked coins (the page banks coins at the continue offer and at completion only).

### 5.4 Dart code quality

- **Static analysis:** 0 issues under `flutter_lints` [CMD]; the analyzer reports deprecated-API use as diagnostics, so **no deprecated API usage is flagged** by the default analysis.
- **Format:** 67/149 files differ from `dart format` output [CMD] — formatting is not enforced (F-034).
- **Null-safety hazards:** a few `!`/`late` uses (`boss_fight_controller.dart:48`, `late PlayerComponent _player` at `brix_run_game.dart:174`) assigned before use in the observed flow; mount/restart ordering untested (MISSING VALIDATION in matrix, STATE-011).
- **Async/Timers:** `Future.delayed` (`brix_run_game.dart:693`) is never cancelled on `restart()` (F-001). `onError: (_) {}` on the purchase stream (`in_app_purchase_store_repository.dart:55-58`) (F-005). Audio errors are swallowed by design (`audio_service.dart:53-58,93-104`) — acceptable.
- **Hard-coded constants:** numerous magic numbers (collision thresholds `0.87/1.11/1.16`, swipe thresholds, durations) — documented in `docs/JUGABILIDAD.md`, but not centralised (F-035).
- **Dead / vestigial code:** `adsRemoved` + `ProductKind.removeAds` despite the "no ads" product decision (`entitlements_model.dart:12-13`, `_grant` in the IAP adapter) (F-036).
- **Hive adapters** read non-nullable fields with hard casts (`wallet_model.g.dart:16-23`, e.g. `fields[0] as int`); adding a new non-null field breaks reads of old data unless a default is added manually (F-020).
- **Comment/doc drift:** `main.dart:54` says unsupported locales fall back to Spanish; the code falls back to English (`app_localizations.dart:48-60`). `docs/JUGABILIDAD.md:173` still says an unshielded hit ends the run, but the code first offers a paid continue (`brix_run_game.dart:611-651`).

---

## 6. Functional inventory

Built from the router, features and engine (13 routes; 8 feature modules). "Automated coverage" is from the executed suite/coverage [CMD]; "Probe" = executed in scratch.

| ID | Feature | Implementing files | Automated coverage today |
|---|---|---|---|
| FUNC-001 | Character create/edit/save/delete (skin, eyes, hair/helmet, torso, legs, shoes, accessories, 8 slots) | `character_editor/**` | BLoC (6 tests) + painters (17); **pages untested** |
| FUNC-002 | Preset characters (collections) | `preset_characters.dart`, `preset_gallery_page.dart` | catalog tests (5); page untested |
| FUNC-003 | Gallery / selection → `/worlds?character=` | `character_gallery_page.dart`, `app_router.dart:54-56` | none |
| FUNC-004 | World selection (8 worlds, 2 unlocked, unlock by accumulated coins) | `world_selection_page.dart`, `world_config.dart` | config tests (9); page untested |
| FUNC-005 | Pre-run: track/music choice | `pre_run_page.dart`, `world_music.dart`, `music_catalog.dart` | music catalog (6+7); page untested |
| FUNC-006 | Endless runner: 3 lanes, jump, slide, pseudo-3D, zones, scenery | `brix_run_game.dart`, `components/**`, `systems/**` | game loop (9), position (7), HUD (4) |
| FUNC-007 | Obstacles/coins/power-ups (shield 10 s, magnet 5 s, boost 4 s), score + streak multiplier (×2/×3/×5 at 10/25/50) | `spawn_system.dart`, `collision_system.dart`, `brix_run_game.dart:469-472,611-` | partial (game_loop) |
| FUNC-008 | Boss fights (3 hearts, attacks, dash every 5th dodge, victory 200 coins/2,500 score) | `boss_fight_controller.dart` | boss tests (9+4) |
| FUNC-009 | Continue after death (coins 100/250, then gems 20 doubling to 320) | `continue_cost.dart`, `runner_page.dart:211-259`, `runner_overlays.dart:92-260` | continue tests (7+6+4+2) |
| FUNC-010 | First-run tutorial | `tutorial_director.dart`, `tutorial_prefs.dart` | none dedicated |
| FUNC-011 | Daily roulette (once/day) | `daily_roulette_page.dart`, `claim_daily_roulette.dart` | repository (11), button (3); **page untested** |
| FUNC-012 | Chests (common/VIP) and rarity-based prizes | `open_chest.dart`, `reward_pools.dart` | reward pools (9) |
| FUNC-013 | Part unlock with coins | `unlock_part.dart`, `part_catalog.dart` | wallet bloc/repo |
| FUNC-014 | Wallet page (earned/spent/balance) | `wallet_page.dart` | **none** |
| FUNC-015 | Missions (3 active, rotating; reward coins + 1 gem) | `missions/**` | BLoC (4) + card (3); datasource untested |
| FUNC-016 | Ranking per world (local, top 20, dedupe) | `ranking/**` | BLoC (4); repository/page untested |
| FUNC-017 | Store: starter bundle, VIP monthly/yearly, gems small/medium/large; parental gate; restore | `store_page.dart`, `in_app_purchase_store_repository.dart`, `stub_store_repository.dart` | **stub only (12)**; real adapter + page untested |
| FUNC-018 | Gem store (redeem gems for exclusive cosmetics/coin packs) | `gem_store_page.dart` | none |
| FUNC-019 | VIP perks (25 gems/day, coins ×1.5) | `vip_perks.dart`, repos | stub tests |
| FUNC-020 | Localization: en/es/pt/de/ru/fr, device detection, English fallback | `core/l10n/**`, `main.dart:62-63` | 13 tests |
| FUNC-021 | Portrait lock; web "rotate your phone" gate | `portrait_lock.dart`, `web/index.html` | 8 tests |
| FUNC-022 | Local first-party analytics (sessions, D1/D7, events) + debug page | `analytics/**` | **none (0 % — never loaded)** |
| FUNC-023 | Test mode (hidden 10 s long-press; inert in release unless `BRIX_TESTMODE`) | `test_mode.dart`, `home_page.dart:119-123` | none |

---

## 7. Game mechanics and game loop

### 7.1 Engine and loop (verified)

- `BrixRunGame extends FlameGame with ChangeNotifier, KeyboardEvents` (`brix_run_game.dart:39`) [INSP]. Flame drives `update(dt)`/`render`. `update(dt)` (`brix_run_game.dart:343-415`) advances elapsed time, distance, speed ramp, spawn timers, power-up timers, boss phase, then `CollisionSystem.check()` and `_publishHud()`.
- **Delta-time:** motion and timers are `dt`-based (distance `+= speed*dt`; component depth `+= depthRate*dt`, `depthRate = 0.42·(speed/220)`) → **frame-rate independent in principle** [INSP]. Spawn/speed timers **reset to 0 after firing** (overshoot discarded), so a long frame does not catch up missed spawns (cadence lags; harmless). **No `dt` clamp** exists in `update` (F-015, Low).
- **Collision model:** pseudo-3D depth (`0` horizon → `1.0` player plane). **Obstacles** are resolved **once**, when `depth ≥ 1.0`, by lane + jump/slide/boost state (`collision_system.dart:18-55`) — immune to large-`dt` skipping. **Coins/power-ups** use a window `[0.87, 1.11]` (width 0.24): crossed in **571 ms at start speed and ≈140 ms at max speed** [CALC, confirmed numerically by probe GAME-4 [EXEC]]; a single frame hitch ≥ 140 ms at max speed could skip a pickup.
- **Input:** keyboard (arrows/WASD/space; `KeyDownEvent` only, ignored when paused/dead — `brix_run_game.dart:516-541`); touch: swipe by **displacement ≥ 24 px** with velocity fallback, plus tap zones (left third/right third = lane, centre top = jump, centre bottom = slide) — `runner_page.dart:285-354`. Touch handlers check only `_isPaused` (`:300,345`).
- **Lifecycle:** Flame pauses the engine on `paused/detached/hidden` by default and resumes on `resumed` (`flame_game.dart:321-345`) [INSP]. **No `WidgetsBindingObserver`/`AppLifecycleListener` exists anywhere in `lib/`** [INSP, grep], so **music is not paused on background** (F-014; runtime **[NV]**).
- **Cleanup:** spawned objects remove themselves after depth 1.30 (obstacle/coin/powerup/boss-attack); active lists register in `onMount`/`onRemove` — no unbounded growth demonstrated [INSP].

### 7.2 States and transitions

| State / flag | Set by | Notes |
|---|---|---|
| `GamePhase.running → bossIntro → bossFight → bossDefeated → victory` | `BossFightController` (`boss_fight_controller.dart:12-36,146-164`) | victory callback delayed 400 ms |
| `awaitingContinue` | `_enterContinueOffer` (`brix_run_game.dart:641-651`) | engine paused, `isAlive` still true |
| `isAlive=false` | `_gameOver()` (`:688-697`) | overlay shown at once; `pauseEngine()` + `onRunComplete(coins)` after 500 ms |
| `restart()` | UI (`Play again`) | resets everything, **does not cancel the pending 500 ms callback** → **F-001 [EXEC]** |
| `continueRun()` | UI after payment | guarded by `awaitingContinue`; revive in lane 1 with 1.5 s shield |
| `_isPaused` (page) | pause button / orientation gate | touch input ignored while true |

### 7.3 Confirmed or probable engine/loop findings

**F-001** (restart vs delayed game-over), **F-002** (`jumpCount` counts attempts and counts while dead), **F-015** (no dt clamp, pickup window), **F-016** (continue spend not confirmed), **F-014** (audio vs lifecycle), **F-037** (spawn fairness unverified). See §21.

---

## 8. Gameplay assessment

**Measurable facts** (derived from constants; **[CALC]** unless stated):

| Aspect | Value | Source |
|---|---|---|
| Speed | starts 220 px/s, **+12 every 5 s, capped at 900** → reaches the cap after ≈ **283 s** (4 min 43 s) of continuous play | `brix_run_game.dart:353-358` |
| Time for an obstacle to travel horizon→player | `1/depthRate` ≈ **2.38 s at start → 0.58 s at 900 px/s** (reaction window shrinks ~4×) | `:263` |
| Obstacle spawn interval | `clamp(2.2 − effectiveSpeed/900, 0.65, 2.2)` → ≈ **1.96 s at start**; with speed 900 + zone bonus 160 the minimum reachable is ≈ **1.02 s**; the **0.65 s floor is unreachable** with current constants (dead lower bound) | `:359-366`, `:297-301` |
| Zone bonus | +60 (200–600 m), +160 (≥600 m) — **affects spawn interval only**, not movement speed (`_movementSpeed` ignores it, `:260`) | `:291-301` |
| Multiple obstacles | only in the *Caos* zone: 20 % chance of a second obstacle in a different lane | `spawn_system.dart:22-28` |
| Pickups | coin every 0.9 s; power-up every 12 s; scenery 0.55 s | `:353-387` |
| Score | `meters + coins×5 + obstacleStreak×2`, then multiplier; boss bonus added | `:469-472` |
| Continue price | coins 100, 250, then gems 20 doubling to 320 | `continue_cost.dart:23-59` |

**Assessment (clearly separating measurable from subjective).**

- *Objective & controls:* clear in code (tutorial exists; 3-lane runner is a familiar genre). First-run discoverability **[NV]** (needs playtest).
- *Difficulty curve (measurable):* a single linear ramp that **plateaus at ≈4 m 43 s**; afterwards only the zone (at 600 m) changes spawn density. Whether this is "too easy / repetitive" is **subjective until telemetry exists** → proposed acceptance criteria in the matrix (GAME-011): e.g. median first-death time within a target band for new players; ≥ 70 % of sessions > 60 s.
- *Fairness (measurable, unverified):* obstacle lanes are uniformly random (`spawn_system.dart:13`) with no explicit guarantee that a reachable safe action exists between consecutive spawns at max speed (0.58 s travel, ≥1.02 s spacing). Because jump clears all non-overhead obstacle types and slide clears barrier/overhead, **most patterns are avoidable**; whether *every* seeded sequence is avoidable should be proven by a simulation test (GAME-010, F-037).
- *Reward/progression:* coins, roulette, chests, missions, 8 worlds (2 unlocked), VIP — rich. Economy **exploit paths** found: jump-mission inflation (F-002), streak leak to VIP chest (F-003).
- *Feedback:* hit sound, screen shake, score pop-ups, shield-break effect, haptics (`runner_page.dart` heavy impact), HUD. **No persistent sound settings** (music on/off exists only on the pre-run page and is not persisted; `muteAll` is a dev flag) (F-040).
- *Frustration points to validate:* continue offer pricing for under-13s (a paid-continue prompt right after death is a common store-review sensitivity in kids' apps — **[NV]**, check current Families/Kids policy before launch).

---

## 9. Code quality assessment

| Dimension | Result | Evidence |
|---|---|---|
| Static analysis | **Clean (0 issues)** with `flutter_lints` 6.0.0; `analysis_options.yaml` has no custom rules | [CMD] |
| Formatting | **Not enforced**; 67/149 files differ from `dart format` | [CMD] (F-034) |
| Tests | 184 pass; strong on domain/engine/painters, absent on pages/IAP/Hive/router | [CMD] (F-033) |
| Complexity / size | Three files > 1,300 lines; painter 3,121 lines | [CMD] (F-035) |
| Duplication | Repeated `children.whereType<…>().toList().forEach(remove)` blocks in `continueRun`/`restart`; repeated read-modify-write in repositories | [INSP] |
| Error handling | No global handlers (`runZonedGuarded`, `FlutterError.onError`, `PlatformDispatcher.onError` — none in `lib/`); no startup recovery around Hive init; purchase stream errors swallowed | [INSP] (F-013, F-005) |
| Input validation | Wallet repository trusts callers (negative amounts) | [EXEC] (F-004) |
| Documentation | Extensive (19 docs). Drift: Flame version, locale-fallback comment, death flow (`JUGABILIDAD.md:173`), `COMPRAS_REALES` claims | [INSP] (F-035) |
| Hive evolution | Hand-written adapters, hard casts, no schema version/migration | [INSP] (F-020) |

## 10. Security assessment

Scope: OWASP MASVS (v2 categories) applied to an **offline, single-player, kids-audience** Flutter app with real-money IAP and **no backend** (a project decision recorded in `README.md` and `docs/ESTADO-PROYECTO.md`). **No backend is recommended** for the MVP: nothing in the game genuinely requires trusted server-side functionality except paid-entitlement integrity, which is an accepted, documented trade-off (F-022).

### 10.1 What was checked and what was found

| Area | Result | Evidence |
|---|---|---|
| Hard-coded secrets / API keys | **None found** in 232 tracked files (regex scan); `android/key.properties` and `*.jks` are git-ignored and not tracked | [CMD]; `.gitignore:46` |
| Network communication | **No HTTP/socket/`dart:io`/`url_launcher` use in `lib/`**; the only outbound traffic is the platform store via `in_app_purchase` | [INSP, grep] |
| Android manifest | Declares only `com.android.vending.BILLING` (`:5`); launcher activity exported (expected); **no `allowBackup`/`dataExtractionRules`/cleartext settings** specified → merged-manifest/backup behaviour **[NV]** | `AndroidManifest.xml:1-30` (F-023) |
| Local storage | **Hive boxes unencrypted**; wallet, entitlements (gems, VIP, owned products), scores and analytics are user-editable on a rooted/desktop-browser device | `injection.dart:44-61` (F-022) |
| Economy input validation | Wallet repository accepts negative `amount`/`cost`; zero-cost unlocks are caller-trusted (IAP/gem flows send `cost: 0`) | [EXEC] `wallet_repository_impl.dart:31-33,134-137`; `store_page.dart:108`, `gem_store_page.dart:99` (F-004) |
| IAP trust boundary | Entitlements granted **client-side on store callback**; no server receipt validation; consumable grants not idempotent per transaction; VIP expiry never tracked | `in_app_purchase_store_repository.dart:20-35,172-178,217-246`; [EXEC] PROBE-IAP-1 (F-010, F-022) |
| Parental gate | Multiplication of 3–9 × 3–9, 3 answer options (guess probability 1/3), wrong answer regenerates, **no attempt limit/lockout**; target band declared **6–8** | `parental_gate.dart:52-71`; `FORMULARIOS-TIENDAS.md:24,43` (F-009) |
| Test-mode backdoor | Gated by `!kReleaseMode \|\| --dart-define=BRIX_TESTMODE` (`test_mode.dart:36-41`); hidden 10 s long-press; no URL/query activation found. Risk = a release built with the define | [INSP] (SEC-001/002) |
| Debug route | `/debug/analytics` has **no release gate**; reachable by URL on web builds (shows local analytics only) | `app_router.dart:88` (F-018) |
| Analytics / privacy | First-party, **local only** (`LocalAnalyticsService`); event name + time + string params; no device ID/PII observed; **no retention cap** (append-only) | `local_analytics_service.dart`, `analytics_local_datasource.dart:38` (F-021) |
| Sensitive logging | No `print`/`debugPrint` of purchase/user data found by the analyzer-clean code; full log audit of release behaviour **[NV]** | [INSP] |
| Web | No CSP / security headers (cannot be set on GitHub Pages; host-level) ; inline `<script>` for orientation lock; no external scripts/fonts/CDN | `web/index.html` |
| Dependencies | Advisory/outdated status **[NV]** (offline). 7 transitive packages have newer versions [CMD] | §4.2 |

### 10.2 Local data manipulation — is it a meaningful integrity risk?

- **For other players: no.** Rankings are per device (`ScoreLocalRepository`), there is no online leaderboard, trading, or shared economy.
- **For the business: moderate.** A tampered device can mint gems/coins and own premium cosmetics without paying, and a cancelled/expired VIP stays VIP forever (README acknowledges both). Expected loss is bounded by the audience (children, mostly non-technical) and by the fact that the local file editing path is non-trivial on a non-rooted phone. **Recommendation:** accept for MVP; revisit if consumable gems become a significant revenue line or online features are added. Cheap hardening with real value: **idempotent consumable grants** (F-010), **input validation** (F-004), and an explicit **VIP-expiry policy** (F-022).

### 10.3 MASVS mapping

| MASVS area | Status | Findings |
|---|---|---|
| STORAGE | Weak by design (unencrypted local state; Android backup policy unspecified) | F-022, F-023 |
| CRYPTO | Not applicable (no crypto used) | — |
| AUTH | No accounts; parental gate is the only "authentication" and is weak for the target age | F-009 |
| NETWORK | No app network code; platform store only | — (hosting headers for web are deployment-level) |
| PLATFORM | Exported launcher only; permissions minimal; debug route and test-mode exposure | F-018, SEC-001/002 |
| CODE | Missing input validation; non-idempotent grants; swallowed stream errors | F-004, F-005, F-010 |
| RESILIENCE | No tamper resistance, no receipt validation (accepted) | F-022 |
| PRIVACY | Local analytics only; privacy policy/Data Safety are drafts that must match shipped behaviour (incl. IAP, Android backup) | F-026, F-023 |

### 10.4 Children's privacy (COPPA / Play Families / Apple Kids) — scope note

The product targets **<13** (declared 6–8 band). Legal conclusions are out of scope and **[NV]**; technical facts relevant to the assessment: no ads, no third-party SDKs, no network use by app code, local-only analytics, parental gate before purchases. Items that still need human/legal review are listed in §16–17 and F-026/F-027.

---

## 11. Performance assessment

**No performance was measured** (agreed scope). Everything below is **static review** or **[CALC]**; every claim needs the measurements in the matrix (PERF-001…PERF-013).

### 11.1 Positive indicators (carried over from the repository's prior audit and re-observed in code)

- HUD updates through a discrete `ValueNotifier<HudData>` + `RepaintBoundary` (no per-frame widget rebuild) — `runner_hud.dart:17-24`, `hud_data.dart`.
- Collision uses typed active lists maintained in `onMount/onRemove` (no per-frame `whereType().toList()`), `Paint` objects reused in coins, memoised colour maths — [INSP]; and SFX are preloaded at startup (`main.dart:28`).
- `dt`-driven simulation (frame-rate independent in principle) → behaviour should be equivalent on 60/90/120 Hz (to be proven by PERF-009).

### 11.2 Risks (not measured)

| ID | Risk | Evidence | Class |
|---|---|---|---|
| F-038 | `character_preview.dart` is a single 3,121-line painter; cost per repaint during editor interaction is unknown | file size; `shouldRepaint` at `:3206` | PERFORMANCE RISK |
| F-021 | `analytics_events` box is append-only without a cap; Hive loads a box's contents into memory when opened (*unverified recollection*), so startup time/RAM grow with usage | `analytics_local_datasource.dart:38`; `injection.dart:60` | PERFORMANCE RISK |
| — | Seven Hive boxes are opened sequentially with `await` before first frame (`injection.dart:55-61`); could be parallelised if startup proves slow (measure first) | [INSP] | IMPROVEMENT |
| — | 16 MP3 tracks (10.83 MB) decoded/streamed by `audioplayers`; memory and background-playback behaviour on low-end devices **[NV]** | assets | — |
| F-015 | No `dt` clamp; a hitch ≥ ~140 ms at max speed can skip pickup windows | §7.1 | POTENTIAL DEFECT |

### 11.3 Measurement plan (budgets: 16.7 ms @ 60 Hz, 8.3 ms @ 120 Hz; use profile mode, not debug)

Startup (cold, release); normal run; boss fight; 50 consecutive restarts (memory slope); 30-minute session (memory/CPU/thermal, analytics-box growth); background/resume; small/large screens; a low-end Android device; battery over 30 minutes. Acceptance criteria are in the matrix (PERF-001…013). **Until then, no performance statement is a measurement.**

---

## 12. UX/UI and accessibility assessment

**Facts [INSP]:**

- **Accessibility semantics are sparse:** across the whole of `lib/`, `Semantics(`, `semanticLabel`, `tooltip:` and `ExcludeSemantics` occur **10 times in 4 files** (`runner_overlays.dart` 4, `analytics_debug_page.dart` 2, `character_gallery_page.dart` 2, `character_editor_page.dart` 2). There is **no** use of `MediaQuery.textScaler`/`textScaleFactor`, `disableAnimations`, or `accessibleNavigation` anywhere (grep) (F-030).
- **Game controls are gesture-only** (`GestureDetector` over the `GameWidget`); only keyboard controls exist as an alternative (web/desktop). No switch/assistive alternative, no screen-reader path through the runner HUD/overlays beyond one labelled control (`runner_overlays.dart:1680-1698`).
- **Emoji used as UI icons/labels** (currency icons `Text('🪙')`/`Text('💎')` in e.g. `world_selection_page.dart:653`, `home_page.dart:651`, `wallet_page.dart:236-242`, `store_page.dart:246`; world emoji from config): not localised, inconsistent screen-reader output (F-032).
- **Touch targets:** theme sets 48×48 minimum for buttons (`app_theme.dart:23-30`); custom icon controls and overlay buttons not individually verified **[NV]**.
- **Orientation:** portrait lock on native; on web the `PortraitGate` covers the app when mobile web is landscape (`portrait_lock.dart:25-103`). Tablets/foldables **[NV]**; the gallery grid uses a fixed 2 columns and `childAspectRatio: 0.54` (`character_gallery_page.dart:105-106`) → narrow-phone / large-text overflow risk (F-031).
- **Back navigation:** several pages use `goNamed('home')` instead of popping (`character_gallery_page.dart:54`, `ranking_page.dart:108`, daily roulette); no `PopScope` in runner pages → system Back during a run is not explicitly handled (behaviour **[NV]**).
- **Loading/empty/error states:** present for the gallery (loading `character_gallery_page.dart:85`, empty `:89`, delete confirmation dialog `:164-166`); the store has pending/failure messages but **no timeout or error state if the purchase stream errors** (F-005/F-012).
- **Audio controls:** per-run music on/off on the pre-run page only (`pre_run_page.dart:39,180-188`), not persisted; no SFX volume/mute for players (`muteAll` is a developer flag, `audio_service.dart:15`) (F-040).
- **Localisation:** 6 languages with English fallback (tests check key coverage); no plural/number/date formatting layer; string-length overflow for German/Russian **[NV]**.
- **Web viewport** forbids zoom: `maximum-scale=1.0, user-scalable=no` (`web/index.html:17-18`) — conflicts with WCAG 2.2 *1.4.4 Resize Text* intent (formal applicability to a game canvas is debatable → recommended improvement, F-030).
- **Colour contrast / colour-only information:** not measured (**[NV]**); hearts, power-up timers and mission progress should be checked (A11Y-003/006).

**Formal vs recommended.** No store *formally* gates on WCAG; Apple/Google accessibility guidance is recommendation-level for games. For a kids' product, text scaling, labelled controls and a persistent mute are **recommended improvements**, not blockers.

---

## 13. Web compatibility

| Item | Finding | Class |
|---|---|---|
| Build/deploy | CI builds with `--base-href /lego-custom-character/` and deploys `build/web` to `gh-pages` (orphan branch each time → no history; rollback = redeploy an earlier commit) | [INSP] |
| `index.html` | `<base href="$FLUTTER_BASE_HREF">`, `flutter_bootstrap.js`, inline orientation-lock script (errors swallowed) | [INSP] |
| PWA manifest | **`"icons": []`** → installability/splash incomplete | **CONFIRMED DEFECT F-008** |
| Deep links | `/ranking/:worldId` without `extra` throws (`app_router.dart:122-126`); `/pre-run`,`/runner` redirect home (`:24-28`); `errorBuilder` only covers unknown routes | **CONFIRMED DEFECT F-006** (web-reachable only) |
| Debug route | `/debug/analytics` reachable | F-018 |
| Audio | autoplay policy / first-gesture start with `audioplayers` on web **[NV]** | MISSING VALIDATION F-039 |
| IAP | stub store with "simulated purchases" disclosure on web only (README) — no real charge on web | [DOC] |
| Persistence | Hive on web (IndexedDB — *unverified recollection*); behaviour in private mode/quota **[NV]** | MISSING VALIDATION F-039 |
| Browsers | Chrome / Edge / Firefox / Safari: **none run**. Safari/iOS web constraints (audio, orientation lock) are the highest risk **[NV]** | — |
| Security headers | None (GitHub Pages limitation; *unverified recollection*) | IMPROVEMENT |

---

## 14. Android readiness

| Requirement | Status | Evidence / note |
|---|---|---|
| Native project | **READY** | `android/` present, generated and configured |
| Application ID | **READY** | `com.iron_coding.runforwin` (`build.gradle.kts:24,36`; irreversible after publishing) |
| Versioning | **PARTIALLY READY** | from `pubspec.yaml:5` `1.0.0+1`; bump process documented, no automation |
| compile/min/target SDK | **READY (technical)** | 36 / 24 / 36 from Flutter 3.44.8 defaults [INSP of SDK source]. **Whether 36 satisfies Play's *current* target-API rule is [NV]** (offline) |
| AGP / Gradle / Kotlin / Java | **READY** | 9.0.1 / 9.1.0 / 2.3.20 / 17 target; Flutter uses JBR 21 [CMD] |
| Permissions | **READY (declared)** | `BILLING` only; merged manifest (plugins) **[NV]** |
| Signing | **NOT READY** | no `key.properties`; `release` falls back to **debug keys** (`build.gradle.kts:46-63`); debug-signed artifact is unusable for Play (F-025) |
| Release build / AAB | **NOT VERIFIED** | never built (checklist item unchecked); Android licences not accepted on this machine [CMD] (F-029) |
| R8/ProGuard | **NOT VERIFIED** | no custom rules; shrink behaviour with Flame/Hive/IAP un-smoke-tested |
| Icons / splash | **PARTIALLY READY** | adaptive + 5 densities exist [INSP]; monochrome/themed icon, Android 12+ splash API **[NV]** |
| Orientation | **READY** | portrait lock (`AndroidManifest.xml:14`); tablets/foldables/resizeable window **[NV]** |
| Back navigation / lifecycle / audio | **NOT VERIFIED** | no `PopScope`; audio not paused on background (F-014) |
| Edge-to-edge (target 36) | **NOT VERIFIED** | no explicit handling inspected |
| Backup / data extraction | **NOT VERIFIED** | not specified in manifest (F-023) |
| ABIs / 64-bit | **NOT VERIFIED** | Flutter defaults assumed |
| Storage | **READY** | app-private Hive files only |

**Confirmed blockers:** keystore + signing, verified AAB. **Potential blockers:** kids/IAP policy compliance (§16). **Required validations:** ANDROID-001…015.

---

## 15. iOS readiness

| Requirement | Status | Note |
|---|---|---|
| Xcode project (Runner), `Info.plist`, bundle id, Podfile/SPM, deployment target | **NOT READY** | **`ios/` does not exist** [INSP]; docs defer iOS (`CHECKLIST-PUBLICACION.md:8,51`) |
| Icons, launch screen, orientation, safe areas, iPad decision | **NOT READY** | nothing to inspect |
| IAP capability / StoreKit config, products in App Store Connect | **NOT READY** | `in_app_purchase_storekit` resolves, but no project/products |
| Privacy manifest (`PrivacyInfo.xcprivacy`), usage descriptions, entitlements | **NOT READY** | *unverified recollection:* Apple requires privacy manifests for certain APIs/SDKs — verify |
| Signing / provisioning / TestFlight | **NOT READY** | needs Apple Developer account + macOS |
| Build verification | **NOT VERIFIED** | host is Windows; **no iOS build claimed or possible here** |
| Audio session / background behaviour | **NOT VERIFIED** | |

**Blocker:** an `ios/` project must be generated (`flutter create --platforms=ios .`) and configured on macOS. **Limitation:** no Xcode/macOS/device in this audit.

---

## 16. Google Play readiness (classification per prompt §14.3)

All "requirement currency" statements are **[NV] (offline)**; items marked *R* are unverified recollections to confirm in official docs.

| Requirement | Class | Technical / Account / Legal / Admin | Evidence |
|---|---|---|---|
| Application identity & package name | READY | Technical | `build.gradle.kts:36` |
| Versioning scheme | PARTIALLY READY | Technical | `pubspec.yaml:5` |
| Target API level | NOT VERIFIED | Technical | 36 [INSP]; Play's current minimum *R* must be checked |
| Android App Bundle | NOT VERIFIED | Technical | never built; `flutter build appbundle` documented |
| Upload keystore & signing | **NOT READY** | Technical | F-025; checklist §2 unchecked |
| Play Billing integration | PARTIALLY READY | Technical | adapter exists; defects F-005/F-010/F-011/F-012; products not created (checklist §4) |
| Subscription setup/disclosures (VIP monthly/yearly) | NOT READY | Technical+Admin | group/prices not configured; expiry unhandled (F-022) |
| Developer account (fee), tax & banking | NOT READY | Account/Admin | checklist §1 |
| Closed-testing requirement for new personal accounts *R* | NOT VERIFIED | Account | verify current rule |
| Privacy policy on public URL | **NOT READY** | Legal/Admin | draft (`POLITICA-DE-PRIVACIDAD.md`); F-026 |
| Data Safety form | NOT READY | Legal/Admin | "no data collected" proposal vs IAP/local analytics/Android backup must be reconciled (F-026) |
| Content rating (IARC) | NOT READY | Admin | proposal only (`FORMULARIOS-TIENDAS.md:50-71`) |
| Designed for Families / child-directed compliance *R* | **NOT READY / NOT VERIFIED** | Legal | opt-in proposed; parental gate strength (F-009); no ads/SDKs is a plus |
| Advertising declaration | READY | Technical | no ads, no ad SDK |
| Permissions | READY | Technical | `BILLING` only [INSP]; merged manifest NV |
| Store listing (descriptions ES/EN, screenshots ≥2, feature graphic 1024×500, 512² icon) | PARTIALLY READY | Admin/Art | icon exists; screenshots/graphic missing (F-028) |
| IP / trade dress (minifigure look) | **NOT READY** | Legal | repo's own hard blocker (F-027) |
| Device compatibility / pre-launch report | NOT VERIFIED | Technical | ANDROID-004, -014 |
| Release process (internal track → production) | NOT READY | Admin | checklist §7-8 |

**Technical blockers:** F-025, F-029 (and fixes for F-005/F-010/F-011/F-012 recommended before charging money). **Store-compliance blockers:** F-026, F-027, F-028 (+ F-009 risk). **Not guaranteed:** store approval cannot be assured; kids' apps receive extra scrutiny (the repo's own checklist says so).

---

## 17. Apple App Store readiness

| Requirement | Class | Type | Note |
|---|---|---|---|
| Bundle identifier, project, signing, provisioning | NOT READY | Technical/Account | no `ios/` (F-024) |
| Apple Developer Program account | NOT READY | Account/Admin | `CHECKLIST-PUBLICACION.md:32` |
| App Store Connect record, versioning, TestFlight | NOT READY | Admin | |
| App icons (1024²), launch screen, screenshots | NOT READY | Art | only a 512² Play icon exists |
| IAP/subscription products (StoreKit) | NOT READY | Technical/Admin | |
| App Privacy ("nutrition label") & privacy policy URL | NOT READY | Legal | draft proposal `FORMULARIOS-TIENDAS.md:30-43` |
| Age rating / **Kids category** rules (parental gate, no third-party analytics/ads) *R* | NOT VERIFIED | Legal | parental gate weakness F-009; no third-party SDKs is favourable |
| Privacy manifest / required-reason APIs *R* | NOT VERIFIED | Technical | |
| Review Guidelines (IAP 3.1.x, Kids 1.3/5.1.4) *R* | NOT VERIFIED | Legal | |
| Release build | NOT VERIFIED | Technical | no macOS/Xcode |

---

## 18. Cross-platform compatibility

Compatibility is **not claimed from source inspection alone**. What *was* verified is limited to static facts:

| Platform | Verified (static) | Not verified |
|---|---|---|
| Web | CI builds and deploys; manifest/base-href/orientation script reviewed; stub store on web; `kIsWeb` store switch | any browser run; audio policy; Safari; storage; performance |
| Android | project/manifest/Gradle reviewed; Flutter SDK defaults read; Android SDK present on host | any device/emulator; Android 7–16 spread; densities; refresh rates; foldables; R8; Billing |
| iOS | **absence of project** | everything |

The compatibility test matrix (browsers, Android versions/densities/refresh rates, iPhone/iPad) is in the companion file (§15–18 there). **Environments actually tested: none beyond the host Flutter test runner** (headless widget/unit tests on Windows).

---

## 19. Existing test coverage

### 19.1 Executed suite [CMD]

**26 files · 184 tests · 0 failed · 0 skipped** (counts from the JSON reporter):
`boss_fight` 9 · `boss_render` 4 · `character_editor_bloc` 6 · `character_preview_render` 17 · `continue_cost` 7 · `continue_economy` 6 · `continue_flow` 4 · `continue_wallet` 2 · `game_loop` 9 · `hud_data` 4 · `localization` 13 · `mission_bloc` 4 · `mission_card` 3 · `music_track` 6 · `player_position` 7 · `portrait_orientation` 8 · `preset_characters` 5 · `ranking_bloc` 4 · `reward_pools` 9 · `roulette_button` 3 · `stub_store_repository` 12 · `wallet_bloc` 11 · `wallet_repository` 11 · `widget_test` 4 · `world_config` 9 · `world_music` 7.

### 19.2 Coverage (lcov, lines) [CMD]

| Area | Lines found | Hit | Coverage | Files (never loaded) |
|---|---:|---:|---:|---|
| `character_editor` | 3,157 | 2,937 | 93.0 % | 19 (5) |
| `features/home` | 103 | 103 | 100 % | 2 (1) |
| `ranking` | 39 | 33 | 84.6 % | 9 (5) |
| `economy` | 300 | 225 | 75.0 % | 22 (6) |
| `missions` | 112 | 74 | 66.1 % | 8 (3) |
| `monetization` | 129 | 81 | 62.8 % | 13 (5) |
| `runner` | 3,522 | 2,185 | 62.0 % | 28 (7) |
| `core` | 182 | 104 | 57.1 % | 13 (8) |
| `analytics` | 0 | 0 | **0 % (never loaded)** | 8 (8) |
| **Overall (loaded files)** | **7,544** | **5,742** | **76.1 %** | **122 (48)** |

**Caveats:** coverage only counts *loaded* files; the 48 unloaded files (including a few abstract interfaces with no executable lines) are effectively 0 %. Line coverage ≠ assertion quality (e.g. `character_editor` is high because of painter render tests, while its **pages** are never loaded).

### 19.3 Never loaded by any test (high-value gaps)

`main.dart`, `injection.dart`, `app_router.dart`, `app_theme.dart`, **all pages** (home, editor, gallery, presets, worlds, pre-run, runner, HUD, overlays, roulette, wallet, store, gems, ranking), `in_app_purchase_store_repository.dart`, `parental_gate.dart`, **all Hive data sources/repositories** for characters, missions, scores, the whole **analytics** feature, `tutorial_prefs.dart`, `run_session.dart`.

### 19.4 Quality notes

Tests are deterministic as far as observed (no real network, `AudioService.muteAll = true`); game tests mount a real `GameWidget` and pump fake time. No `integration_test/`, no golden tests, no lifecycle tests, no property-based tests. The three BLoC suites and the stub store are good patterns to extend to the real IAP adapter (via `mocktail`, as done in the probes).

---

## 20. Missing validations (summary — full list with IDs in the test matrix)

| Area | Missing validation (matrix IDs) |
|---|---|
| Money path | IAP real-adapter behaviour: stream error, replay, pending, restore with wallet re-grant, throw in `buy` (UNIT-008…012, INT-006/007, ANDROID-011, LIFE-006) |
| Persistence | Hive adapter round-trip and missing-field tolerance; open-failure recovery; box growth (UNIT-015/016/020, INT-002/003) |
| Game logic | Run-end races, restart during delays, jump counting, streak, dt spikes, spawn fairness, boss/continue transitions (STATE-001…011, GAME-001…017, COLL-001…006) |
| UI | Every page (widget tests), router edge cases, text-scale/small-screen layouts, locales (WIDGET-001…024) |
| Lifecycle | Background audio, screen lock, call interruption, kill mid-write/purchase (LIFE-001…010) |
| Security | Test-mode inertness in store artifact, debug route, merged manifest, signing verification, backup policy, dependency advisories (SEC-001…016) |
| Performance | All of PERF-001…013 (none measured) |
| Accessibility | TalkBack/VoiceOver, 200 % text, contrast, reduced motion (A11Y-001…010) |
| Platforms | Android device matrix, iOS (blocked), browser matrix (ANDROID/IOS/WEB-*) |
| Store | Policy forms, assets, products, legal review (STORE-001…013) |

## 21. Defect and risk register

Legend for **Evidence**: [EXEC] executed probe (Appendix A) · [INSP] source inspection · [CMD] tool output · [DOC] repo documentation · [NV] not verified. "Tests" refer to IDs in `RUN_FOR_WIN_TEST_MATRIX.md`.

### 21.1 Index

| ID | Title | Class | Sev | Conf | Platform | Effort | Tests |
|---|---|---|---|---|---|---|---|
| F-001 | Restart inside the 500 ms game-over delay freezes the new run and zeroes the old run's record | CONFIRMED DEFECT | Medium | High [EXEC] | All | S | STATE-007/008, WIDGET-007, INT-005, E2E-010 |
| F-002 | `jumpCount` counts attempts (also while dead); feeds missions | CONFIRMED DEFECT | Low | High [EXEC] | All | S | GAME-012, INPUT-005, UNIT-018 |
| F-003 | Play-streak logic wrong both ways (same-day run resets; 47 h gap keeps); gates VIP chest | CONFIRMED DEFECT | Medium | High [EXEC] | All | S | UNIT-004/005/006, LIFE-010 |
| F-004 | Wallet repository accepts negative amounts/costs | CONFIRMED DEFECT | Low | High [EXEC] | All | S | UNIT-001/002/003/013 |
| F-005 | IAP `purchaseStream` errors swallowed → `buy()` never completes | CONFIRMED DEFECT | Medium | High [EXEC] | Android/iOS | S | UNIT-009, WIDGET-001, ANDROID-011 |
| F-006 | `/ranking/:worldId` casts a null `extra` (web refresh/deep link) | CONFIRMED DEFECT | Low | High [INSP] | Web | S | WIDGET-021, WEB-005 |
| F-007 | `pubspec.yaml` SDK constraint (`>=3.0.0`) ≠ effective minimum (`>=3.12.0`, Flutter `>=3.44.0`) | CONFIRMED DEFECT | Low | High [CMD] | All | S | INT-013 |
| F-008 | Web manifest has `"icons": []` | CONFIRMED DEFECT | Low | High [INSP] | Web | S | WEB-006 |
| F-009 | Parental gate: 3–9 × 3–9, 1/3 guessable, no lockout, vs declared 6–8 audience | POTENTIAL DEFECT | **High** | Medium [INSP] | Android/iOS | S | WIDGET-003, SEC-007, STORE-004 |
| F-010 | Consumable grants not idempotent per transaction | POTENTIAL DEFECT | Medium | High (behaviour) [EXEC] | Android/iOS | S | UNIT-008, LIFE-006 |
| F-011 | Paid cosmetic-bundle wallet grants split UI/repo; not re-applied on restore | POTENTIAL DEFECT | Medium | Medium [INSP] | Android/iOS | M | UNIT-011, INT-006/007 |
| F-012 | Store UI can stay busy if `buy()` throws; restore reports success before stream applies | POTENTIAL DEFECT | Medium | Medium [INSP] | Android/iOS | S | WIDGET-001/002, UNIT-012 |
| F-013 | No startup-failure recovery / no global error handlers | ARCHITECTURAL RISK | Medium | High (absence) [INSP] | All | M | INT-002, UNIT-016 |
| F-014 | Music not paused when app is backgrounded | POTENTIAL DEFECT | Medium | Medium [INSP] | Android | S | LIFE-002, E2E-006 |
| F-015 | No `dt` clamp; pickup window ≈140 ms at max speed | POTENTIAL DEFECT | Low | Medium [CALC/EXEC] | All | S | GAME-014, COLL-005 |
| F-016 | Continue (coins) proceeds without confirming the spend | POTENTIAL DEFECT | Low | Medium [INSP] | All | S | GAME-009, WIDGET-006 |
| F-017 | Gem redemption/bundle grants are multi-step and non-atomic | POTENTIAL DEFECT | Low | Medium [INSP] | All | M | WIDGET-005, LIFE-007 |
| F-018 | `/debug/analytics` reachable in release web builds | POTENTIAL DEFECT | Low | High [INSP] | Web | S | SEC-003, WIDGET-024 |
| F-019 | BLoC handlers concurrent by default over read-modify-write repositories | POTENTIAL DEFECT | Low | Medium [INSP] | All | S | UNIT-023 |
| F-020 | Hive adapters: hard casts, no schema version/migration | ARCHITECTURAL RISK | Low | High [INSP] | All | M | UNIT-015, INT-003 |
| F-021 | Analytics box unbounded | PERFORMANCE RISK | Low | Medium [INSP] | All | S | UNIT-019, PERF-006/011 |
| F-022 | Unencrypted local economy; client-side IAP trust; VIP expiry untracked | SECURITY RISK | Medium | High [INSP/DOC] | All | L (optional) | SEC-004/006, UNIT-014 |
| F-023 | Android backup / data-extraction policy unspecified | SECURITY RISK | Low | Medium [INSP] | Android | S | SEC-011/013, ANDROID-015 |
| F-024 | No `ios/` project | STORE PUBLICATION BLOCKER | **High** | High [INSP] | iOS | L | IOS-001…010 |
| F-025 | No upload keystore; release silently signs with debug keys | STORE PUBLICATION BLOCKER | **High** | High [INSP] | Android | S | SEC-012, ANDROID-002 |
| F-026 | Privacy policy / Data Safety / IARC / Families docs are drafts; policy URL missing | STORE PUBLICATION BLOCKER | **High** | High [DOC] | Both stores | M | STORE-001…004, SEC-016 |
| F-027 | IP / trade-dress redesign unresolved (repo's own blocker) | STORE PUBLICATION BLOCKER | **High** | Medium [DOC] | Both stores | L | STORE-010 |
| F-028 | Listing art and IAP products/accounts not created | STORE PUBLICATION BLOCKER | Medium | High [DOC] | Both stores | M | STORE-005/006/011 |
| F-029 | Release build/AAB never verified; Android licences not accepted | MISSING VALIDATION | Medium | High [CMD] | Android | S | ANDROID-001/012 |
| F-030 | Accessibility coverage minimal (semantics, text scale, reduced motion, zoom, gesture-only) | USABILITY ISSUE | Medium | High (absence) [INSP] | All | M | A11Y-001…009, WIDGET-017/020 |
| F-031 | Responsive layout unverified (fixed gallery grid, tablets, small phones) | USABILITY ISSUE | Low | Medium [INSP] | All | M | WIDGET-018/019 |
| F-032 | Localisation gaps: emoji-as-label, no plural/number formatting, overflow unverified | USABILITY ISSUE | Low | Medium [INSP] | All | S | WIDGET-019, A11Y-001 |
| F-033 | Test gaps: 48/122 lib files never loaded (IAP, Hive, all pages, router, analytics) | MISSING VALIDATION | **High** | High [CMD] | All | L | §20 strategy |
| F-034 | CI gaps: no format check (67/149 files), no Android build, stale branch triggers, unpinned Flutter, broad permissions | IMPROVEMENT OPPORTUNITY | Medium | High [CMD/INSP] | CI | S–M | §23 pipeline |
| F-035 | Technical debt: giant files, magic numbers, doc drift (Flame 1.18 vs 1.38, stale comments) | IMPROVEMENT OPPORTUNITY | Low | High [INSP] | All | M | — |
| F-036 | Vestigial `adsRemoved`/`removeAds` despite no-ads decision | IMPROVEMENT OPPORTUNITY | Low | High [INSP] | All | S | — |
| F-037 | Spawn fairness (safe-path guarantee) and difficulty curve unverified | MISSING VALIDATION | Medium | Medium | All | M | GAME-010/011 |
| F-038 | Character-preview painter (3,121 lines) repaint cost unknown | PERFORMANCE RISK | Low | Low [NV] | All | M | PERF-004 |
| F-039 | Web: audio autoplay, browser matrix, storage behaviour unverified | MISSING VALIDATION | Low | Medium [NV] | Web | S | WEB-002/004/011 |
| F-040 | No persistent/global sound settings (music toggle per run only) | USABILITY ISSUE | Low | High [INSP] | All | S | A11Y-010, WIDGET-025 |

### 21.2 Finding cards

#### F-001 — Restart inside the 500 ms game-over delay freezes the new run and zeroes the old run's record
`CONFIRMED DEFECT` · **Medium** · Confidence High · All platforms · `BrixRunGame`, `RunnerPage`
- **Evidence:** `brix_run_game.dart:688-697` (`_gameOver` adds the overlay immediately, then `Future.delayed(500 ms)` → `pauseEngine()` + `onRunComplete(coins)`); `:699-747` (`restart()` never cancels or guards it); "Play again" is rendered with the overlay (`runner_overlays.dart:1604-1630`). **[EXEC] PROBE-GAME-1:** `hitObstacle → declineContinue → restart → +700 ms` ⇒ `paused=true isAlive=true completions=[0]`.
- **Repro / Expected / Actual:** die, decline continue, tap *Play again* within 0.5 s. Expected: new run keeps running and the abandoned run is recorded once with its own coins/score. Actual: engine paused under a visible HUD (frozen run); `onRunComplete` fires with the **new, zeroed** state, so the previous run's coins/missions/ranking are recorded as 0 (`runner_page.dart:162-207`).
- **Impact:** core-loop freeze and lost progress for fast tappers (likely for children). The same unguarded-delay pattern exists for victory (400 ms, `boss_fight_controller.dart:146-164`) **[INSP, not probed]**.
- **Root-cause hypothesis:** uncancellable delayed callback + no run-generation token.
- **Remediation (S):** keep a `runId`; ignore the callback if it changed (or use a cancellable Flame timer); report completion with a snapshot of the finished run.
- **Regression tests:** STATE-007, STATE-008, WIDGET-007, INT-005, E2E-010.

#### F-002 — `jumpCount` counts attempts, including while dead/awaiting continue
`CONFIRMED DEFECT` · Low · High · All · `BrixRunGame`, missions
- **Evidence:** `brix_run_game.dart:486-490,505-509` (`_player.jump()` may no-op, `jumpCount++` still runs when `isAlive`); `PlayerComponent.jump()` returns early unless running (`player_component.dart:84-88`). **[EXEC] PROBE-GAME-2:** 10 rapid swipe-ups ⇒ `jumpCount = 10` (1 real jump). **PROBE-GAME-3:** while the continue offer is shown (engine paused, player dead) two taps ⇒ `0 → 2`.
- **Impact:** `jumpCount` feeds `AdvanceMissionsEvent(jumps: …)` (`runner_page.dart:176`) and the end-of-run stats (`runner_overlays.dart:1258`) → jump missions (coins + 1 gem) can be completed by tapping.
- **Root cause:** counter incremented by the caller, not by the successful state transition (compare `slide()` which returns `bool`).
- **Remediation (S):** make `jump()` return `bool`; count only started jumps; ignore input when `awaitingContinue`.
- **Tests:** GAME-012, INPUT-005, UNIT-018.

#### F-003 — Play-streak logic is wrong in both directions
`CONFIRMED DEFECT` · **Medium** · High · All · `WalletRepositoryImpl.recordRunCompletion`
- **Evidence:** `wallet_repository_impl.dart:112-126`: `isConsecutive = last != null && now.difference(last).inDays <= 1 && (now.day != last.day || now.month != last.month)`; `newStreak = isConsecutive ? streak+1 : 1`. `wallet.dart:42`: `earnVipChest => runStreak >= 3`. **[EXEC] PROBE-ECO-4:** `lastPlay = 2 s ago` (same day), streak 4 ⇒ **1**. **PROBE-ECO-3:** `lastPlay = 47 h ago` (a whole calendar day skipped), streak 5 ⇒ **6**. Existing tests cover only "yesterday", "5 days" and "first run" (`wallet_repository_test.dart:102-125`).
- **Impact:** a second run on the same day destroys the streak, so frequent players practically never reach the 3-day VIP-chest threshold; players who skip a day can keep it. Reward-economy and retention mechanic misbehave.
- **Root cause:** 24-hour blocks (`inDays`) mixed with a day-of-month inequality instead of comparing calendar dates.
- **Remediation (S):** compare date-only values: diff 0 ⇒ keep, 1 ⇒ +1, else ⇒ 1.
- **Tests:** UNIT-004, UNIT-005, UNIT-006, LIFE-010, FUNC-012.

#### F-004 — Wallet repository accepts negative amounts and costs
`CONFIRMED DEFECT` (latent) · Low · High · All · `WalletRepositoryImpl`
- **Evidence:** `wallet_repository_impl.dart:20-25,31-38,134-147` (no `amount > 0` / catalogue checks). **[EXEC] PROBE-ECO-1:** `spendCoins(-500)` on 100 coins ⇒ **600**. **PROBE-ECO-2:** `unlockPart('premium_x', -1000)` ⇒ success, **1100** coins. Callers pass `cost: 0` for paid grants (`store_page.dart:108`, `gem_store_page.dart:99`).
- **Impact:** no UI path currently supplies negatives, so it is a defence-in-depth defect: any future bug/tamper vector mints currency; paid-part grants rely on caller discipline.
- **Remediation (S):** reject `amount <= 0` (except an explicit `grantFree` API), validate part ids against the catalogue.
- **Tests:** UNIT-001, UNIT-002, UNIT-003, UNIT-013.

#### F-005 — IAP purchase-stream errors are swallowed; `buy()` never completes
`CONFIRMED DEFECT` · **Medium** · High · Android/iOS · `InAppPurchaseStoreRepository`, `StorePage`
- **Evidence:** `in_app_purchase_store_repository.dart:55-58` (`onError: (_) {}`), `:148` (completer stored), `:150-157` (awaits platform call then returns the completer's future). **[EXEC] PROBE-IAP-2:** after `addError`, `buy()` still incomplete after 1 s. `store_page.dart:84-86` awaits it with no timeout.
- **Impact:** after a billing-service error the store UI stays in `_busy` and cannot purchase until the page is re-opened — lost revenue and a confusing state. (Whether the platform emits such errors in practice is **[NV]**; the code gives no recovery if it does.)
- **Remediation (S):** complete pending completers with a failure on stream error; add a timeout; `try/finally` around `_busy`.
- **Tests:** UNIT-009, WIDGET-001, ANDROID-011.

#### F-006 — `/ranking/:worldId` casts a null `extra`
`CONFIRMED DEFECT` · Low · High · Web · `app_router.dart`
- **Evidence:** `app_router.dart:122-126` (`state.extra as Map<String, dynamic>`), redirect protects only `/pre-run` and `/runner` (`:24-28`); `errorBuilder` (`:23`) handles unmatched routes, not builder exceptions *(recollection of go_router semantics — verify)*. A cast of `null` to a non-nullable type always throws.
- **Impact:** browser refresh/direct URL to a ranking page produces an error screen on the web demo. Mobile apps do not restore routes, so native impact is nil. `/worlds?character=<invalid>` is passed unvalidated (`:54-56`).
- **Remediation (S):** add `/ranking` to the redirect list or provide defaults.
- **Tests:** WIDGET-021, WEB-005.

#### F-007 — Declared SDK constraint does not match the effective minimum
`CONFIRMED DEFECT` (metadata) · Low · High · All · `pubspec.yaml`
- **Evidence:** `pubspec.yaml:8` `>=3.0.0 <4.0.0`; `pubspec.lock:877-879` `dart >=3.12.0`, `flutter >=3.44.0` [CMD]. README states "verified with 3.44.8".
- **Impact:** a contributor on an older SDK gets an unclear resolution failure; CI uses `channel: stable` so it passes.
- **Remediation (S):** set `environment` to the real minimum; pin Flutter in CI (see F-034).
- **Tests:** INT-013.

#### F-008 — Web manifest declares no icons
`CONFIRMED DEFECT` · Low · High · Web · `web/manifest.json`
- **Evidence:** `"icons": []`. **Impact:** PWA install prompt/splash incomplete. **Remediation (S):** add 192/512 maskable icons (the 512² Play icon exists in `docs/publicacion/`). **Tests:** WEB-006.

#### F-009 — Parental gate is weak for the declared 6–8 audience
`POTENTIAL DEFECT` / store-compliance risk · **High** · Confidence Medium · Android/iOS · `ParentalGate`
- **Evidence:** `parental_gate.dart:52-71`: `a,b ∈ 3..9`, three options (`while (options.length < 3)`), wrong answer regenerates the question, no attempt counter/lockout. `FORMULARIOS-TIENDAS.md:24,43`: target band 6–8. Gate is invoked before the only real-money call (`store_page.dart:79-86`) [INSP].
- **Impact:** a 6–8-year-old can plausibly solve single-digit multiplication or guess (1/3 per try, unlimited). Whether this satisfies Apple Kids / Google Families rules is **[NV]** (offline), but kids-store review commonly scrutinises gate strength *(unverified recollection)*. Real purchases also require the platform's own purchase authentication.
- **Remediation (S):** adult-level challenge (e.g. spell-out/read instruction or hold-and-slide pattern), attempt limit + cooldown, no guessable multiple-choice; keep platform parental controls guidance.
- **Tests:** WIDGET-003, SEC-007, STORE-004.

#### F-010 — Consumable grants are not idempotent per transaction
`POTENTIAL DEFECT` · Medium · High (behaviour) · Android/iOS · `InAppPurchaseStoreRepository._grant`
- **Evidence:** `:172-178` grants on every `purchased`/`restored` event and then `completePurchase`; `_grant` adds gems unconditionally (`:217-246`); no transaction ledger. **[EXEC] PROBE-IAP-1:** the same `purchaseID` delivered twice ⇒ gems **400** (one purchase = 200).
- **Trigger (not verified):** redelivery of an un-completed purchase (e.g. process killed between the local save and `completePurchase`). *Unverified recollection:* the plugin redelivers uncompleted purchases at start-up.
- **Impact:** extra free gems on rare replays (player-favourable). **Remediation (S):** persist processed `purchaseID`s (bounded set) and skip duplicates. **Tests:** UNIT-008, LIFE-006.

#### F-011 — Paid cosmetic-bundle wallet grants are split across UI/repo and not re-applied on restore
`POTENTIAL DEFECT` · Medium · Medium · Android/iOS · `StorePage`, IAP repository
- **Evidence:** repository records ownership (+150 gems once) (`:217-246`); accessories/coins are granted afterwards by the **page** (`store_page.dart:105-112`: `UnlockPartEvent(cost: 0)`, `EarnCoinsEvent`). `_restore` only refreshes entitlements (`store_page.dart:126-131`). `buy` refuses re-purchase of an owned non-consumable (`:119-128`).
- **Impact:** if the app dies after the entitlement save but before the UI dispatch, or local data is lost and the user taps *Restore*, the bundle shows as **owned** but the exclusive skin/coins are **not re-granted** and cannot be re-bought → paid content missing. Likelihood depends on backup/restore behaviour (F-023) **[NV]**; escalates to High if backup is disabled.
- **Remediation (M):** one `ApplyPurchase` use case that updates entitlements **and** wallet idempotently, and is re-run on restore; or derive owned parts from entitlements.
- **Tests:** UNIT-011, INT-006, INT-007.

#### F-012 — Store UI can remain busy; restore reports success prematurely
`POTENTIAL DEFECT` · Medium · Medium · Android/iOS · `StorePage`, IAP repository
- **Evidence:** `store_page.dart:84-86` (`setState(_busy=true); await _store.buy(...)` with no `try/finally`), `:126-131` `_restore` shows "restored" right after `restorePurchases()`, which returns before the stream applies items (`in_app_purchase_store_repository.dart:161-166`).
- **Impact:** an exception from `queryProductDetails`/`buyConsumable` leaves purchases blocked until re-entry; users may be told purchases were restored when nothing changed yet. **Remediation (S):** `try/finally`; await the restore stream (with timeout) before messaging. **Tests:** WIDGET-001/002, UNIT-012.

#### F-013 — No startup-failure recovery and no global error handlers
`ARCHITECTURAL RISK` · Medium · High (absence) · All · `main.dart`, `injection.dart`
- **Evidence:** `main.dart:18-29` awaits `initDependencies()` before `runApp` with no try/catch; `injection.dart:44-61` opens seven boxes with no failure path; no `runZonedGuarded`/`FlutterError.onError`/`PlatformDispatcher.onError` in `lib/`.
- **Impact:** a corrupt/locked Hive box or IO error prevents the app from starting (blank screen) with no recovery path, and uncaught async errors are invisible in production. **Remediation (M):** wrap init in try/catch → recovery screen (retry / back-up-and-reset a single box), add error handlers (log locally; no network). **Tests:** INT-002, UNIT-016.

#### F-014 — Music is not paused when the app is backgrounded
`POTENTIAL DEFECT` · Medium · Medium · Android (iOS n/a) · `AudioService`, `RunnerPage`
- **Evidence:** no lifecycle observer in `lib/` (grep); `FlameGame` pauses the **engine** on background (`flame_game.dart:321-345`), but `AudioService.pauseMusic()` is only called from pause/continue/landscape handlers (`runner_page.dart:211-259,360-370`).
- **Impact:** background music may keep playing after the user leaves the app (runtime **[NV]**). **Remediation (S):** `AppLifecycleListener` → pause/resume music (respecting user pause/continue states). **Tests:** LIFE-002, E2E-006, ANDROID-010.

#### F-015 — No `dt` clamp; pickup collection window is short at max speed
`POTENTIAL DEFECT` · Low · Medium · All · `BrixRunGame`, `CollisionSystem`
- **Evidence:** `update(double dt)` passes `dt` through (`brix_run_game.dart:343`); pickups use the window `[0.87, 1.11]` (`collision_system.dart:61-87`). **[EXEC/CALC] PROBE-GAME-4:** window crossed in 571 ms at start speed and ≈140 ms at 900 px/s. Obstacles are unaffected (flag-based).
- **Impact:** a ≥140 ms hitch at max speed can skip a coin/power-up. **Remediation (S):** clamp `dt` (e.g. ≤ 50 ms) or sweep-test pickups. **Tests:** GAME-014, COLL-005, PERF-002.

#### F-016 — Continue with coins proceeds without confirming the spend
`POTENTIAL DEFECT` · Low · Medium · All · `RunnerPage._payAndContinue`
- **Evidence:** `runner_page.dart:237-259`: for coins it checks `state.wallet.coins`, **dispatches** `SpendCoinsEvent` (not awaited) and immediately calls `continueRun()`; `WalletRepositoryImpl.spendCoins` silently returns unchanged on insufficient funds (`:33`). The overlay `_busy` guard prevents repeat taps (`runner_overlays.dart:129-137`).
- **Impact:** if bloc state is stale the revive is granted without a charge (edge case). **Remediation (S):** await the spend result (as for gems). **Tests:** GAME-009, WIDGET-006.

#### F-017 — Multi-step grants are non-atomic
`POTENTIAL DEFECT` · Low · Medium · All · `GemStorePage`, `StorePage`
- **Evidence:** `gem_store_page.dart:84` (`spendGems` persisted first), then wallet events are dispatched at `:96,99`. **Impact:** process death in between loses gems without delivering the item. **Remediation (M):** one use case / ordered write with compensation. **Tests:** WIDGET-005, LIFE-007.

#### F-018 — Debug analytics route reachable in release web
`POTENTIAL DEFECT` · Low · High · Web · `app_router.dart:88`
- **Evidence:** route has no release gate; web URLs are user-editable. **Impact:** shows only the visitor's local analytics. **Remediation (S):** gate by `kDebugMode || TestMode.isAvailable`. **Tests:** SEC-003, WIDGET-024.

#### F-019 — Concurrent BLoC handlers over read-modify-write repositories
`POTENTIAL DEFECT` · Low · Medium · All · `WalletBloc`, repositories
- **Evidence:** `wallet_bloc.dart:28-34` (no `transformer`), `wallet_repository_impl.dart:17-83,134-150` (read → compute → save). The roulette page guards double taps (`daily_roulette_page.dart:81,102`). **Impact:** overlapping events can lose updates. **Remediation (S):** `transformer: sequential()` on the wallet bloc. **Tests:** UNIT-023.

#### F-020 — Hive adapters are brittle for schema evolution
`ARCHITECTURAL RISK` · Low · High · All · `*.g.dart`
- **Evidence:** `wallet_model.g.dart:16-23` hard-casts (`fields[0] as int`); no schema version/migration; README documents hand-written adapters. **Impact:** adding a non-nullable field breaks reads of old data unless defaulted manually. **Remediation (M):** `?? default` reads + a tiny schema-version box + round-trip tests. **Tests:** UNIT-015, INT-003.

#### F-021 — Analytics event box is unbounded
`PERFORMANCE RISK` · Low · Medium · All · `AnalyticsLocalDatasource`
- **Evidence:** `analytics_local_datasource.dart:38` append-only; no retention. **Impact:** startup time/RAM grow with usage *(Hive loads boxes into memory — unverified recollection)*. **Remediation (S):** cap (e.g. last N events/30 days). **Tests:** UNIT-019, PERF-006, PERF-011.

#### F-022 — Local economy is unencrypted; IAP trust is client-side; VIP expiry untracked
`SECURITY RISK` · Medium · High · All · persistence/IAP
- **Evidence:** `injection.dart:44-61`; `in_app_purchase_store_repository.dart:20-35`; README "Limitaciones asumidas" [DOC]. **Impact/assessment:** §10.2 — acceptable for MVP; revenue leakage rather than player harm. **Remediation (L, optional):** only if monetisation grows (receipt validation / subscription status). Minimum: document VIP policy, add idempotency (F-010). **Tests:** SEC-004, SEC-006, UNIT-014.

#### F-023 — Android backup / data-extraction policy unspecified
`SECURITY RISK` · Low · Medium · Android · `AndroidManifest.xml`
- **Evidence:** `<application>` sets only `label/name/icon` (`:6-9`); no `allowBackup`, `dataExtractionRules`, `fullBackupContent`. **Impact:** default backup behaviour applies to Hive files (also influences F-011 and the privacy statement) — merged manifest **[NV]**. **Remediation (S):** decide and declare explicitly. **Tests:** SEC-011, SEC-013, ANDROID-015.

#### F-024 — No iOS project
`STORE PUBLICATION BLOCKER` (App Store) · **High** · High · iOS
- **Evidence:** no `ios/` directory; docs defer iOS (`CHECKLIST-PUBLICACION.md:8,51`). **Remediation (L):** generate/configure on macOS, IAP, privacy manifest, icons, signing, TestFlight. **Tests:** IOS-001…010.

#### F-025 — No upload keystore; release can silently use debug keys
`STORE PUBLICATION BLOCKER` · **High** · High · Android · `build.gradle.kts`
- **Evidence:** `:16-18,46-63` — if `android/key.properties` is absent, `release` uses `signingConfigs.getByName("debug")`; `key.properties` is absent on disk [CMD]; checklist item unchecked. **Impact:** a debug-signed bundle is not uploadable to Play *(unverified recollection)* and a silent fallback hides the mistake. **Remediation (S):** create/back up the upload key; make release builds **fail** without `key.properties` (CI + local). **Tests:** SEC-012, ANDROID-002.

#### F-026 — Privacy / Data Safety / IARC / Families material is draft-only
`STORE PUBLICATION BLOCKER` · **High** · High · Both stores
- **Evidence:** `POLITICA-DE-PRIVACIDAD.md` marked draft; `FORMULARIOS-TIENDAS.md` proposes "no data collected" while the app ships IAP, local analytics and (default) Android backup; checklist §5 unchecked. **Impact:** inaccurate Data Safety/Privacy answers are a rejection/removal risk *(unverified recollection)*. **Remediation (M):** legal review, publish policy URL, reconcile answers with actual behaviour. **Tests:** STORE-001…004, SEC-016.

#### F-027 — IP / trade-dress redesign unresolved
`STORE PUBLICATION BLOCKER` · **High** · Medium · Both stores
- **Evidence:** `CHECKLIST-PUBLICACION.md:11-14` lists it as the first "hard blocker" (painters: `character_preview.dart`, `coin_component.dart`, `background_component.dart`, `obstacle_component.dart`, `scenery_component.dart`, `appearance_colors.dart`). The auditor cannot assess legal exposure **[NV]**. **Remediation (L):** design review + legal advice before any store submission. **Tests:** STORE-010.

#### F-028 — Store listing art, IAP products and accounts not set up
`STORE PUBLICATION BLOCKER` (administrative) · Medium · High · Both stores
- **Evidence:** checklist §1, §4, §6 (screenshots ≥2, 1024×500 graphic, products with exact IDs, developer accounts). **Remediation (M).** **Tests:** STORE-005/006/011.

#### F-029 — Android release build never verified; licences not accepted
`MISSING VALIDATION` · Medium · High · Android
- **Evidence:** `flutter doctor -v`: "Some Android licenses not accepted" [CMD]; checklist `flutter build appbundle --release verified` unchecked. **Remediation (S):** `flutter doctor --android-licenses`, build AAB, run ANDROID-001/012. **Tests:** ANDROID-001/012.

#### F-030 — Accessibility coverage is minimal
`USABILITY ISSUE` · Medium · High (absence) · All
- **Evidence:** §12 (10 semantics hits in 4 files; no text-scaler / reduced-motion / accessible-navigation handling; gesture-only runner; `user-scalable=no` on web). Formal store requirement: none known (recommendation-level) **[NV]**. **Remediation (M):** label controls/overlays, honour `MediaQuery.disableAnimations` and text scale, allow zoom on web, add pause/continue accessible actions. **Tests:** A11Y-001…009, WIDGET-017/020.

#### F-031 — Responsive layout unverified
`USABILITY ISSUE` · Low · Medium · All — fixed gallery grid (`character_gallery_page.dart:105-106`), 3-column presets (`preset_gallery_page.dart:92`), portrait lock on tablets. **Tests:** WIDGET-018/019, ANDROID-006.

#### F-032 — Localisation gaps
`USABILITY ISSUE` · Low · Medium · All — emoji used as labels/currency icons, no plural/number/date formatting layer, German/Russian overflow unverified. **Tests:** WIDGET-019, A11Y-001.

#### F-033 — Test gaps (high-value code never loaded by tests)
`MISSING VALIDATION` · **High** · High · All
- **Evidence:** lcov: 48/122 files never loaded; `analytics` 0 %; IAP adapter, Hive data sources, router, DI, all pages (§19.3). Two of the defects above (F-005, F-010) live in untested code. **Remediation (L, incremental):** start with IAP adapter (mocktail), wallet/streak, router, page smoke tests, then 3–5 integration tests. **Tests:** §20 strategy.

#### F-034 — CI gaps
`IMPROVEMENT OPPORTUNITY` · Medium · High
- **Evidence:** `deploy-web.yml`: analyze+test+web only; no format check (**67/149** files differ [CMD]); no Android/iOS build; triggers include stale branches `claude/flutter-hello-world-6u87go`, `claude/subway-surfers-style-game-ntbisd` (`:7-8`); `channel: stable` unpinned (`:34,56`); workflow-wide `contents: write` (`:14-15`); no coverage/advisory step. **Remediation (S–M):** §23. 

#### F-035 — Technical debt and documentation drift
`IMPROVEMENT OPPORTUNITY` · Low · High — see §22 (giant files; magic numbers; Flame documented as 1.18 but 1.38.0 resolved; `main.dart:54` comment says Spanish fallback; `JUGABILIDAD.md:173` outdated death flow; dead lower bound of the spawn clamp).

#### F-036 — Vestigial no-ads remnants
`IMPROVEMENT OPPORTUNITY` · Low · High — `adsRemoved` field (`entitlements_model.dart:12-13`) and `ProductKind.removeAds` branch in `_grant`; harmless but contradicts the "no ads, ever" decision and complicates Data Safety answers. **Remediation (S).**

#### F-037 — Spawn fairness and difficulty curve unverified
`MISSING VALIDATION` · Medium · Medium — random lane per spawn (`spawn_system.dart:13`), second obstacle only in *Caos* (`:22-28`), travel time 0.58 s at max speed [CALC]; zone bonus affects spawn spacing only (`brix_run_game.dart:359-366` vs `:260`). **Remediation (M):** seeded simulation proving a reachable action; telemetry-driven tuning. **Tests:** GAME-010/011.

#### F-038 — Character-preview painter cost unknown
`PERFORMANCE RISK` · Low · Low — 3,121-line painter (`character_preview.dart`, `shouldRepaint` at `:3206`); measure before refactoring. **Tests:** PERF-004.

#### F-039 — Web behaviour unverified
`MISSING VALIDATION` · Low · Medium — audio autoplay with `audioplayers`, Safari, IndexedDB persistence/quota, service-worker updates. **Tests:** WEB-002/004/009/011.

#### F-040 — No persistent/global sound settings
`USABILITY ISSUE` · Low · High — music on/off only on the pre-run page and not persisted (`pre_run_page.dart:39,180-188`); no SFX mute/volume for players (`audio_service.dart:15` is a dev flag). **Remediation (S):** settings flag in Hive. **Tests:** A11Y-010, WIDGET-025.

## 22. Technical debt

| # | Debt item | Evidence | Impact | Urgency |
|---|---|---|---|---|
| TD-1 | Untested money path & pages (IAP adapter, Hive data sources, router, all pages, analytics) | §19.3, F-033 | **High** | Before charging real money |
| TD-2 | CI lacks format/Android build/pinned SDK; 67/149 files unformatted | F-034 | Medium | Soon |
| TD-3 | Release signing silently falls back to debug keys | F-025 | High (process) | Before first release build |
| TD-4 | Hive adapters without defaults/schema version | F-020 | Medium | Before the first persisted-schema change |
| TD-5 | Run state spread across flags (`isAlive`, `awaitingContinue`, `_isPaused`, phase) + unguarded delayed callbacks | F-001, §7.2 | Medium | After F-001 fix |
| TD-6 | Giant files: `character_preview.dart` 3,121; `runner_overlays.dart` 1,646; `app_strings.dart` 1,369; `character_editor_page.dart` 1,140 | §4.3 | Medium (review cost, merge conflicts) | Later (measure F-038 first) |
| TD-7 | Magic numbers (collision windows, swipe thresholds, durations, speed ramp) | §9 | Low–Medium | Later; centralise with doc references |
| TD-8 | Service locator calls inside widgets | `runner_page.dart:90,158,244…`, `store_page.dart:32-33` | Low–Medium | When adding page tests |
| TD-9 | Documentation drift (Flame 1.18 vs 1.38.0; fallback comment; death flow; "no network" wording vs IAP) | F-035 | Low | Quick fix |
| TD-10 | Vestigial `adsRemoved`/`removeAds` | F-036 | Low | Quick fix |
| TD-11 | Declared SDK range vs lock | F-007 | Low | Now |
| TD-12 | Concurrent BLoC handlers over read-modify-write repos | F-019 | Low | Now (one-line) |
| TD-13 | Hive 2.x maintenance status *(unverified recollection)* | §4.2 | Unknown | Re-check before v2; no action now |
| TD-14 | Hand-maintained 1,369-line `app_strings.dart` (6 languages) | `app_strings.dart` | Low | Only if translation workflow becomes painful |

---

## 23. CI/CD assessment

**Current state** (`.github/workflows/deploy-web.yml`) [INSP]: jobs `test` (analyze + test), `build` (web release with `--base-href`), `deploy` (needs both; `main` push only; `peaceiris/actions-gh-pages@v4`, `force_orphan: true`). Good: deploy is gated by analysis and tests; concurrency group prevents overlap.

**Gaps**

| Gap | Risk | Finding |
|---|---|---|
| No `dart format --set-exit-if-changed` | style drift (67/149 files already differ) | F-034 |
| No Android build/lint step; no AAB/signing verification | Android regressions and signing mistakes surface only at release time | F-025, F-029, F-034 |
| `channel: stable` (unpinned Flutter) | stable moves; builds not reproducible; `pubspec` SDK range does not reflect reality | F-007, F-034 |
| Triggers on stale `claude/*` branches; `build` duplicated from `test` | wasted runs / confusion | F-034 |
| Workflow-level `contents: write` for all jobs | broader token than needed on PRs | F-034 |
| `force_orphan` gh-pages | no history; rollback = redeploy an earlier commit | §13 |
| No coverage/secret/advisory steps; no iOS build | invisible regressions | F-033 |
| Versioning manual (`1.0.0+1`) | forgetting to bump `+N` blocks Play uploads | §14 |

**Recommended lightweight pipeline** (adapt; do not add infrastructure beyond GitHub Actions):

```yaml
name: ci
on:
  pull_request:
  push: { branches: [main] }
permissions: { contents: read }

jobs:
  verify:                       # every PR + main
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v4
      - uses: subosito/flutter-action@v2
        with: { flutter-version: '3.44.8', cache: true }     # pin; bump deliberately
      - run: flutter pub get --enforce-lockfile
      - run: dart format --output=none --set-exit-if-changed .
      - run: flutter analyze
      - run: flutter test --coverage
      - run: "! grep -rn 'BRIX_TESTMODE=tru[e]' .github tool"   # fail if a release script enables test mode (SEC-002)

  android:                      # debug build proves Gradle/AGP/plugins still work (no secrets needed)
    needs: verify
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v4
      - uses: actions/setup-java@v4
        with: { distribution: temurin, java-version: '17' }
      - uses: subosito/flutter-action@v2
        with: { flutter-version: '3.44.8', cache: true }
      - run: flutter build apk --debug

  release-android:              # tag push only; secrets: keystore + passwords
    if: startsWith(github.ref, 'refs/tags/v')
    needs: android
    runs-on: ubuntu-latest
    steps:
      # checkout, Java 17, Flutter, decode keystore to android/key.properties + .jks from secrets
      - run: flutter build appbundle --release          # must FAIL if key.properties is missing (F-025)
      - run: jarsigner -verify -verbose build/app/outputs/bundle/release/app-release.aab   # confirm non-debug cert
      # upload artifact only; publish to an internal track manually

  web:                          # existing build + deploy (permissions: contents: write only here, deploy job only on main)

  ios:                          # add when ios/ exists
    runs-on: macos-latest
    steps: [ ... , run: flutter build ios --no-codesign ]
```

*Notes:* keep the existing web deploy; move `contents: write` to the deploy job only; delete the stale branch triggers; adding a Gradle-side check that **fails release builds without `key.properties`** is the single most valuable safeguard (F-025). `flutter-version: '3.44.8'` is the locally verified version [CMD]; any other pin must be validated first.

---

## 24. Prioritized improvement roadmap

Sizing: effort S ≤ 0.5 day, M 1–3 days, L > 3 days; complexity Low/Med/High. **No Critical defect was found; P0 therefore contains the items that gate any release or involve children + real money.**

### P0 — Release-gating items

| ID | Objective | Justification | Expected benefit | Cx / Effort | Dependencies | Acceptance criteria | Regression tests |
|---|---|---|---|---|---|---|---|
| R-01 | Create upload keystore; make release build **fail** without `key.properties` | F-025: silent debug-signing | Impossible to ship an unusable/debug-signed bundle | Low / S | none | `flutter build appbundle --release` fails without key, succeeds with; `jarsigner -verify` shows upload cert | SEC-012, ANDROID-002 |
| R-02 | Replace the arithmetic parental gate with an adult-level, attempt-limited gate | F-009 (6–8 audience, real money) | Reduces accidental/child purchases; kids-review risk | Low / S | none | no multiple-choice guessing; ≥3 wrong attempts ⇒ cooldown; widget tests pass | WIDGET-003, SEC-007, STORE-004 |
| R-03 | Startup recovery + global error handlers | F-013 | App never dead-ends at launch; production errors observable locally | Med / M | none | corrupted box ⇒ recovery screen, other boxes untouched; uncaught error logged | INT-002, UNIT-016 |

### P1 — Reliability and correctness

| ID | Objective | Justification | Benefit | Cx / Effort | Deps | Acceptance criteria | Tests |
|---|---|---|---|---|---|---|---|
| R-04 | Fix run-end/restart race (run-id guard) | F-001 [EXEC] | No frozen runs; correct run records | Low / S | — | PROBE-GAME-1 passes: `paused=false`, completions contain the abandoned run once | STATE-007/008, WIDGET-007, INT-005 |
| R-05 | Correct streak logic with date-only comparison | F-003 [EXEC] | Streak/VIP chest behave as designed | Low / S | — | same-day keeps; next-day +1; ≥2-day gap resets (probes ECO-3/4 pass) | UNIT-004/005/006 |
| R-06 | IAP hardening: stream-error completion + timeout, idempotent grants by `purchaseID`, `try/finally` in store UI, restore awaits stream, single `ApplyPurchase` use case incl. wallet grants | F-005, F-010, F-011, F-012 | Money path robust before charging | Med / M | R-12 (tests) | probes IAP-1/IAP-2 pass; restore after data wipe re-applies bundle parts | UNIT-008…012, INT-006/007 |
| R-07 | Validate wallet inputs; `sequential()` on `WalletBloc` | F-004, F-019 | Defence-in-depth; no lost updates | Low / S | — | probes ECO-1/2 pass; concurrent event test passes | UNIT-001/002/003/013/023 |
| R-08 | Count only real jumps; ignore input while awaiting continue | F-002 | Mission integrity | Low / S | — | probes GAME-2/3 pass | GAME-012, INPUT-005 |
| R-09 | Pause/resume music with app lifecycle | F-014 | No background audio | Low / S | — | audio silent in background, resumes only if it was playing | LIFE-002 |
| R-10 | Router guards: `/ranking`, `?character=`, gate debug route | F-006, F-018 | No error screens on web refresh | Low / S | — | refresh on any route lands on a valid screen | WIDGET-021/023/024 |
| R-11 | Clamp `dt`; sweep-test pickups | F-015 | Frame-hitch robustness | Low / S | — | simulated 200 ms frame never skips a pickup/obstacle | GAME-014, COLL-005 |

### P2 — Architecture and maintainability

| ID | Objective | Justification | Benefit | Cx / Effort | Deps | Acceptance criteria | Tests |
|---|---|---|---|---|---|---|---|
| R-12 | Close test gaps in order: IAP adapter (mocktail), wallet/streak, router, page smoke tests, 3–5 integration tests | F-033 | Regression safety on the money path | Med / L (incremental) | — | every `lib/` area has ≥1 loaded test; IAP adapter ≥ 80 % lines | §20 strategy |
| R-13 | CI pipeline per §23; run `dart format` once; pin Flutter; fix SDK range | F-034, F-007 | Reproducible, safer builds | Low / S–M | R-01 | CI red on unformatted code, failing analyzer/tests, missing key | INT-013 |
| R-14 | Hive: defaults on reads, schema-version box, analytics cap | F-020, F-021 | Safe upgrades; bounded storage | Med / M | R-12 | old-fixture round-trip passes; events ≤ cap | UNIT-015/019, INT-003 |
| R-15 | Split giant files / centralise constants (after measuring F-038) | F-035 | Reviewability | Med / M–L | R-12 | no behaviour change (existing 184 tests + goldens) | existing suite |
| R-16 | Explicit run state machine | TD-5 | Prevent invalid transitions | Med / M | R-04 | table-driven transition tests | STATE-001…011 |

### P3 — Gameplay and UX

| ID | Objective | Justification | Benefit | Cx / Effort | Deps | Acceptance criteria | Tests |
|---|---|---|---|---|---|---|---|
| R-17 | Accessibility & settings package (labels, text scale, reduced motion, web zoom, persistent audio settings) | F-030, F-040, F-032 | Wider audience; fewer complaints | Med / M | — | TalkBack/VoiceOver reach all controls; 200 % text no overflow; settings persist | A11Y-001…010, WIDGET-017/020/025 |
| R-18 | Spawn-fairness simulation + difficulty telemetry; tune curve | F-037 | Evidence-based balance | Med / M | R-14 | 10 000 seeded spawns ⇒ always a reachable action; target death-time band met | GAME-010/011 |
| R-19 | Responsive layouts for small phones/tablets | F-031 | No overflow | Med / M | R-12 | no overflow at 320×568 / 800×1280 / 200 % text | WIDGET-018/019 |

### P4 — Mobile publication readiness

| ID | Objective | Justification | Benefit | Cx / Effort | Deps | Acceptance criteria | Tests |
|---|---|---|---|---|---|---|---|
| R-20 | Android release prep: licences, signed AAB, merged-manifest review (permissions/backup), R8 smoke, internal-track upload with licence testers | F-029, F-023 | Verified, installable release | Low–Med / M | R-01, R-06 | AAB installs; purchase/pending/cancel/refund/restore verified | ANDROID-001…015 |
| R-21 | Compliance package: privacy policy URL, Data Safety, IARC, Families/Kids answers reconciled with behaviour; legal review | F-026, F-009 | Store acceptance prerequisites | Med / M | R-02 | forms match shipped behaviour; policy URL live | STORE-001…004, SEC-016 |
| R-22 | IP/trade-dress review & redesign decision | F-027 | Removes the repo's own top blocker | High / L | — | written sign-off by qualified reviewer | STORE-010 |
| R-23 | Listing assets and IAP products (exact IDs), subscription group | F-028 | Complete store record | Low / M | R-21 | screenshots, 1024×500 graphic, products active | STORE-005/006 |
| R-24 | iOS project and App Store path (macOS, Apple account) | F-024 | iOS publishable | High / L | R-06, R-21 | `flutter build ios` + TestFlight build passes IOS-001…010 | IOS-* |
| R-25 | PWA icons/web polish | F-008, F-039 | Better demo | Low / S | — | manifest icons present; browser smoke passes | WEB-* |

### P5 — Future evolution (optional)

Receipt validation / subscription-status service **only if** gem revenue or fraud justifies a backend (F-022); cloud save or sync; additional worlds/bosses and daily challenges; replay/ghost runs; managed localisation workflow (ARB) if languages grow; remote-config for balance tuning; online leaderboards (would re-open children's-privacy obligations — weigh carefully).

---

## 25. Quick wins (each ≈ ≤ 0.5 day)

1. Make release signing **fail closed** without `key.properties` (F-025).
2. `try/finally` around `_busy` in `StorePage._buy`; complete pending purchases on stream error (F-005, F-012).
3. Count only started jumps (F-002); fix streak (F-003); reject non-positive wallet amounts (F-004).
4. `transformer: sequential()` for `WalletBloc` (F-019).
5. Add `/ranking` to the router redirect; gate `/debug/analytics` (F-006, F-018).
6. Fill `web/manifest.json` icons (F-008).
7. Set the real `environment` SDK range; pin Flutter in CI; delete stale branch triggers; narrow workflow permissions (F-007, F-034).
8. Run `dart format .` once and add the CI check (F-034).
9. `flutter doctor --android-licenses`, then build a signed AAB locally (F-029).
10. Persist a global sound setting (F-040).
11. Cap analytics events (F-021).
12. Fix doc/comment drift: Flame version, `main.dart:54`, `JUGABILIDAD.md:173` (F-035).
13. Remove `adsRemoved`/`removeAds` remnants (F-036).

---

## 26. Long-term improvement opportunities

- Explicit run **state machine** with table-driven tests (R-16) and a replayable seeded RNG for deterministic bug reports.
- Telemetry-informed difficulty tuning using the existing local analytics (opt-in export for QA only; never transmit by default).
- Golden/visual regression tests for the painters (the project is paint-heavy).
- Dependency injection into widgets (constructor/`RepositoryProvider`) to simplify page tests.
- If monetisation grows: server-side receipt validation + subscription lifecycle; otherwise keep the offline-first design — it is a strength for a kids' product.
- Contributor automation: `pre-commit` format/analyze, PR template that mirrors the matrix' regression checklist.

---

## 27. Evidence and execution summary

| Category | Detail |
|---|---|
| Commands executed | `flutter --version`, `dart --version`, `flutter doctor -v`, `flutter pub get --offline --enforce-lockfile`, `flutter pub deps --no-dev --style=compact`, `flutter analyze --no-pub`, `dart format --output=none --set-exit-if-changed .`, `flutter test --coverage` (×2: expanded + JSON reporters) — all from repo root; outputs stored **outside** the repo |
| Results | analyze: 0 issues · format: 67/149 files differ · tests: 184 passed / 0 failed / 0 skipped · coverage: 76.1 % of loaded lines, 48/122 files never loaded |
| Probe tests (scratch copy) | 10 run: **PROBE-ECO-1, ECO-2, ECO-3, ECO-4, IAP-1, IAP-2, GAME-1, GAME-2, GAME-3 — assertions of desired behaviour FAILED (defects confirmed)**; **PROBE-GAME-4 passed (informational)** |
| Source inspection | all areas in §2, with file:line citations; preliminary-agent claims re-verified (corrections in §2) |
| Not executed | `pub outdated`, any build (web/APK/AAB/iOS), device/emulator/browser runs, DevTools/Instruments, Playwright, store consoles, online policy verification |
| Repo integrity | `git status --short` was **empty** after all tool runs; the only additions are the two reports; scratch copy and logs live outside the repo |
| Environment | Windows 11 24H2; Flutter 3.44.8 / Dart 3.12.2; Android SDK 36.1 (licences not accepted); Chrome/Edge present; no macOS/Xcode |

**Reproducing the probes:** copy the project (excluding `.git`, `build`, `.dart_tool`) to a temp folder, run `flutter pub get --offline`, add the Appendix A tests under `test/`, run `flutter test test/audit_probe_test.dart`. Do **not** add them to this repository unless the fixes in P1 are applied (they assert desired behaviour and will fail today by design).

---

## What Must Be Fixed Before Publishing Run for Win

### A. Mandatory technical blockers

| # | Item | Finding | Why it blocks |
|---|---|---|---|
| 1 | Create upload keystore; make release builds fail without it; verify a **signed** AAB | F-025, F-029 | A debug-signed/unverified artifact cannot be published; the build has never been verified |
| 2 | Harden the **real-money path**: stream-error handling, idempotent grants, restore re-applying bundle contents, store UI `try/finally` | F-005, F-010, F-011, F-012 | Charging real money with known failure modes (stuck UI, duplicate/missing grants) is not acceptable for a kids' product |
| 3 | Stronger **parental gate** | F-009 | Real purchases in an app aimed at 6–8-year-olds |
| 4 | Startup failure recovery + error handlers | F-013 | A storage fault otherwise bricks launch |
| 5 | Fix the **run-end race** (frozen run, zeroed record) | F-001 | Core loop correctness for fast-tapping children |
| 6 | Verify on **real Android devices** (smoke, purchases with licence testers, background/resume, audio) | F-014, F-029, ANDROID-* | No runtime evidence exists yet |

### B. Store-compliance blockers (technical + legal + administrative)

| # | Item | Finding |
|---|---|---|
| 1 | Final **privacy policy** on a public URL; **Data Safety** answers reconciled with IAP, local analytics and backup behaviour; **IARC** rating; **Families/Kids** answers — all reviewed by a qualified person | F-026 |
| 2 | **IP / trade-dress** redesign and sign-off (the repository's own #1 hard blocker) | F-027 |
| 3 | Developer account(s), tax/banking, **IAP products with exact IDs**, subscription group, store listing assets (≥2 screenshots, 1024×500 graphic), support contact | F-028 |
| 4 | **iOS only:** generate/configure `ios/`, Apple account, App Store Connect, privacy manifest, TestFlight | F-024 |
| 5 | Re-verify **current** store requirements (target API level, Families/Kids rules, testing requirements for new accounts) against official documentation — not possible offline | all store items marked [NV] |

### C. Recommended quality improvements (not blockers)

R-05, R-07, R-08, R-09, R-10, R-11 (small correctness fixes); R-12/R-13/R-14 (tests, CI, Hive hardening); R-17 (accessibility + persistent audio settings); R-18/R-19 (balance, responsive layouts); web polish (F-008, F-039).

### D. Optional enhancements

Backend receipt validation/subscription status (only if revenue justifies), cloud save, new worlds/bosses, daily challenges, file splitting/state machine refactors, managed localisation workflow, golden tests.

---

## 28. Final conclusions

**State of the project.** For an independent hobby project, Run for Win is in unusually good shape technically: coherent layering, a documented architecture, a clean analyzer run, 184 passing tests with solid coverage of the engine and domain, a safe-by-default test-mode gate, and no network/secret exposure. The findings are concentrated in three places: the **real-money path** (new, untested code), **a few game/economy logic defects** that were reproduced by execution (F-001, F-002, F-003, F-004), and the **publication process** (signing, legal/kids compliance, IP, iOS, store assets).

**Evidence-based classification of readiness** (no numeric scores):

| Target | Classification | What decides it |
|---|---|---|
| Web demo | **PARTIALLY READY** | Works in CI; runtime/browser matrix unverified; two small defects (F-006, F-008) |
| Android app | **PARTIALLY READY** | Scaffolding complete; signing, verified AAB, device validation, and money-path hardening pending |
| iOS app | **NOT READY** | No project |
| Google Play | **NOT READY** | Own checklist 31 open / 13 done; compliance, IP, assets, products, signing outstanding |
| Apple App Store | **NOT READY** | iOS project + account + compliance outstanding |

**Highest-priority recommendations:** (1) signing fail-closed + verified AAB; (2) money-path hardening with tests; (3) parental gate; (4) startup recovery; (5) run-end race and streak fixes; (6) compliance/IP/legal package; (7) device validation on Android; (8) test and CI investments (R-12, R-13).

**Completeness statement (prompt §23).** All accessible components were inspected statically. **Not inspected / NOT VERIFIED:** runtime behaviour on any platform; performance and battery; Android merged manifest and R8 behaviour; any iOS artefact (none exists); web behaviour across browsers; dependency advisories and outdated status; current Google Play/Apple policies; legal adequacy (IP, COPPA); `.github/modernize/` (untracked, outside scope); contrast ratios; the exact visual output of the 3,121-line painter; correctness of every individual `*.g.dart` adapter beyond a sampled read. Remaining work is enumerated as test cases (status *Not Run*/*Blocked*) in the companion matrix.

---

## Appendix A — Reproduction probes (scratch copy; not part of the repository)

All probes assert **desired** behaviour; a failure confirms the defect. Executed with `flutter test test/audit_probe_test.dart` in a copy of the project (Flutter 3.44.8).

| Probe | Finding | Observed output (verbatim) | Result |
|---|---|---|---|
| PROBE-ECO-1 | F-004 | `balance after spendCoins(-500): 600` (started 100) | Failed ⇒ defect |
| PROBE-ECO-2 | F-004 | `success=true balance=1100` (cost −1000) | Failed ⇒ defect |
| PROBE-ECO-3 | F-003 | `streak after 47h gap (missed a whole day): 6 (was 5)` | Failed ⇒ defect |
| PROBE-ECO-4 | F-003 | `streak after 2nd run same day: 1 (was 4)` | Failed ⇒ defect |
| PROBE-IAP-1 | F-010 | `gems after same purchaseID delivered twice: 400 (one purchase = 200)` | Failed ⇒ non-idempotent |
| PROBE-IAP-2 | F-005 | `buy() completed after stream error within 1 s: false` | Failed ⇒ defect |
| PROBE-GAME-1 | F-001 | `after restart+700ms: paused=true isAlive=true completions=[0]` | Failed ⇒ defect |
| PROBE-GAME-2 | F-002 | `jumpCount after 10 rapid swipe-ups: 10` | Failed ⇒ defect |
| PROBE-GAME-3 | F-002 | `jumpCount while dead/awaiting: 0 -> 2` | Failed ⇒ defect |
| PROBE-GAME-4 | F-015 | `depthRate@start=0.420/s pickup window=0.24 -> crossed in 571 ms (at 900px/s: 140 ms)` | Passed (informational) |

Key probe fragments (imports omitted):

```dart
// ECO-3 / ECO-4 — streak (fake in-memory WalletLocalDatasource, real WalletRepositoryImpl)
final ds = _MemWallet(WalletModel(coins: 0, unlockedParts: [], runStreak: 5, totalCoinsEarned: 0,
    lastPlayDate: DateTime.now().subtract(const Duration(hours: 47))));
final w = await WalletRepositoryImpl(ds).recordRunCompletion(10);
expect(w.runStreak, 1);                       // actual: 6

// GAME-1 — real BrixRunGame mounted in a GameWidget (same helper as test/continue_flow_test.dart)
game.coins = 7; game.hitObstacle(); game.declineContinue(); game.restart();
await tester.pump(const Duration(milliseconds: 700));
expect(game.paused, isFalse);                 // actual: true; completions == [0]

// IAP-1 / IAP-2 — real InAppPurchaseStoreRepository with a mocktail InAppPurchase and a StreamController
ctrl.add([purchase(PurchaseStatus.purchased)]); ctrl.add([purchase(PurchaseStatus.purchased)]);
expect(ds.m.gems, 200);                       // actual: 400
ctrl.addError(Exception('billing service disconnected'));   // buy() future never completes
```

---

## Appendix B — Remediation log (2026-12-18)

> The audit above is a snapshot of `main` @ `8eb63da`. Remediation was done on branch
> `claude/flutter-hello-world-6u87go`, based on `origin/main` @ `618390b`, which already included
> PR #73/#74 (performance work). Every finding was re-checked against that newer code before it was
> fixed. Verification: `flutter analyze` clean and the full `flutter test` suite green after each group.

| Finding | Status | Change (commit) | Regression tests |
|---|---|---|---|
| F-001 Restart/exit inside the game-over/victory delay | **Fixed** | Run-generation guard; restart, exit and dispose flush the finished run once, with its own data (`ccac476`). Follow-up from independent code review: no `setState` during `dispose`, and mission rewards are paid through an `AdvanceMissionsEvent.onCompleted` callback (once per run) so they are credited even if the page closes first | `continue_flow_test.dart` (3 tests), `mission_bloc_test.dart` (2 tests) |
| F-002 `jumpCount` inflated / input while awaiting continue | **Fixed** | `jump()` returns whether it started; input ignored while dead or awaiting continue (`ccac476`) | `player_position_test.dart`, `continue_flow_test.dart` |
| F-003 Streak logic | **Fixed** | Calendar-day comparison in local time (DST-safe), injectable clock (`ccac476`) | `wallet_repository_test.dart` (6 cases) |
| F-004 Negative wallet amounts | **Fixed** | `earn/spend` reject ≤ 0, `unlockPart` rejects cost < 0; `spendGems` rejects ≤ 0 (`ccac476`, `18f4ff9`) | `wallet_repository_test.dart` |
| F-016 Coin continue without confirmed charge | **Fixed** | Spend awaited against persisted wallet before revive (`ccac476`) | covered indirectly (page not unit-tested) |
| F-019 Concurrent wallet events | **Fixed** | Single sequential handler for the sealed `WalletEvent` (`ccac476`) | `wallet_bloc_test.dart` (ordering) |
| F-015 No `dt` clamp | **Fixed** | `maxFrameDt = 1/15 s` (`ccac476`) | `player_position_test.dart` (400 ms frame) |
| F-005 IAP stream errors swallowed | **Fixed** | Pending purchases fail on stream error; `buy` fails fast if the store doesn't start or throws (`18f4ff9`) | `in_app_purchase_store_repository_test.dart` |
| F-010 Non-idempotent grants | **Fixed** | `processedPurchaseIds` (Entitlements HiveField 6, bounded to 100, backward compatible) (`18f4ff9`) | same file + Hive adapter round-trip |
| F-011 Bundle contents not re-applied | **Fixed** | `ReconcileOwnedContent` at startup, after purchase and after restore (`18f4ff9`) | same file |
| F-012 Store busy / premature restore message | **Fixed** | `try`/`finally`; restore waits for the store's stream (4 s cap) (`18f4ff9`) | same file |
| F-009 Weak parental gate | **Fixed** | 3-digit number dictated in words, 0–9 keypad, 3 attempts then 60 s app-wide lock (`e0ace90`) | `parental_gate_test.dart` |
| F-013 No startup recovery / global handlers | **Fixed** | `openStorage` + `StartupErrorApp` (retry / confirmed reset of damaged boxes only) + `installErrorHandlers` (`841bc87`) | `startup_recovery_test.dart` |
| F-006 `/ranking` without `extra` | **Fixed** | `AppRouter.redirectFor` (`2ba98d0`) | `app_router_test.dart` |
| F-018 Debug route in release | **Fixed** | `/debug/*` only when `TestMode.isAvailable` (`2ba98d0`) | `app_router_test.dart` |
| F-008 PWA icons | **Fixed** | Generated by `tool/gen_icon.dart` (also fixes the icon painter's `shouldRepaint`) (`2ba98d0`) | manual (files present, manifest valid JSON) |
| F-025 Silent debug signing | **Fixed** | Release APK/AAB fail without `key.properties` unless `--android-project-arg=allowDebugSigning=true` (`12a081d`) | Logic validated in an isolated Gradle 9.3.1 project; **full Android build NOT VERIFIED** (Gradle wrapper download blocked by TLS interception (PKIX); AGP 9.0.1 / Kotlin 2.3.20 not cached) |
| F-021 Unbounded analytics box | **Already fixed upstream** | PR #73 (500-event cap with pruning) | `analytics_pruning_test.dart` |
| F-007 SDK constraint | **Deferred** | Raising the lower bound to 3.12 changes the package language version (formatter style, language features), so do it together with H (format) | — |
| F-034 CI gaps | **Deferred** | Needs the format pass first (the current state would fail a format gate) | — |
| F-014 / F-040 Audio lifecycle & settings | **Deferred** | Not in this batch | — |
| F-017 Non-atomic gem redemption | **Accepted (low)** | Local Hive op; the window is milliseconds | — |
| F-024, F-026…F-029 | **Owner actions** | iOS project, legal/compliance, IP redesign, store assets, Android licences/keystore | — |




