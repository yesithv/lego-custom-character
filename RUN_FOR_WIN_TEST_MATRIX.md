# Run for Win — Validation and Test Matrix

> **Audit date:** 2026-12-18 · **Repository:** `yesithv/lego-custom-character` · **Commit:** `main` @ `8eb63da`
> **Companion file:** [`RUN_FOR_WIN_AUDIT.md`](./RUN_FOR_WIN_AUDIT.md) — finding IDs `F-nnn` and requirement tags below refer to it.
> **Honesty rule:** *Actual result* and *Execution status* are filled **only** for tests that were really executed in this audit. Everything else is **Not Run** (or **Blocked** when an environment prerequisite is missing). Recommended validations are not test results.

## Reading guide

| Field | Values |
|---|---|
| **Priority** | Critical / High / Medium / Low — by risk (impact × likelihood), see §3 |
| **Platform** | Cross (all) · Android · iOS · Web |
| **Test type** | Unit · Widget · Integration · E2E · Manual · Static · Perf · Security |
| **Automation** | Yes (fully automatable in CI) · Partial (needs device/emulator or manual judgement) · No |
| **Execution status** | **Passed** · **Failed** (defect/assertion failed) · **Blocked** (prerequisite missing) · **Not Run** |
| **Evidence** | `[CMD]` command output · `[EXEC]` probe run in scratch copy (Audit Appendix A) · `[INSP]` source reference · `finding F-nnn` · `existing:<file>` = already-automated test that passed in the 184-test run |

Stable ID prefixes: `UNIT WIDGET INT E2E FUNC GAME STATE COLL INPUT PERF SEC A11Y ANDROID IOS WEB LIFE STORE`.

---

## 1. Testing objectives

1. **Protect the money path** (IAP, wallet, entitlements, parental gate) before real charges are enabled.
2. **Protect core gameplay correctness**: run lifecycle, collisions, scoring, continue/boss flows, input handling, frame-rate independence.
3. **Prove persistence safety**: Hive round-trips, upgrades, startup failure handling.
4. **Establish runtime evidence** (currently none) for Android devices and web browsers; document iOS as blocked until a project exists.
5. **Verify children's-product obligations** that are testable: no network use by app code, parental gate strength, local-only analytics, test-mode inertness in release.
6. **Measure performance** against explicit budgets (16.7 ms @ 60 Hz, 8.3 ms @ 120 Hz) instead of assuming it.
7. **Make releases repeatable**: CI checks, signed-AAB verification, store checklist validations.
8. **Prevent regressions** of every defect found in the audit (each F-nnn has at least one test ID).

## 2. Test environment requirements

| Need | Minimum | Status in this audit |
|---|---|---|
| Flutter / Dart | **3.44.8 / 3.12.2** (pin in CI) | Available [CMD] |
| Unit/widget host | Windows/Linux/macOS with `flutter test` | Available — used |
| Android SDK | API 36 platform + build-tools 36.1; **licences accepted** (`flutter doctor --android-licenses`) | SDK present, **licences not accepted** [CMD] → Android builds Blocked |
| Android devices | (a) low-end: Android 7–9, 2 GB RAM, 60 Hz, HD; (b) mid: Android 12–13, 90 Hz; (c) current: Android 16 / API 36, 120 Hz; (d) one small (≈320 dp wide) and one tablet/foldable; densities mdpi→xxxhdpi; physical **and** emulator | **None** used |
| Play testing | Play Console internal track + **licence testers** | Not available |
| iOS | **macOS + Xcode**, Apple Developer account, iPhone small/large (+iPad if supported), physical device + simulator | **Unavailable (Windows host); no `ios/` project** → Blocked |
| Web | Chrome, Edge, Firefox, **Safari (macOS + iOS)**, Android Chrome; served under both `/` and `/lego-custom-character/` | Chrome/Edge present on host; **not run** |
| Tools (recommended) | `flutter_test`, `mocktail`, `bloc_test` (present); `integration_test` (SDK); Patrol *or* Maestro for native dialogs/lifecycle; Flutter DevTools (profile mode); Android Studio Profiler / `adb shell dumpsys gfxinfo`; Xcode Instruments; Playwright for web smoke; `apksigner`/`jarsigner`, `bundletool`; `gitleaks`; OSV-Scanner or `dart pub deps` + advisory feed | Only the first three available/used |
| Network | **Offline for app behaviour** (must work without network); online only for store-console and advisory checks | Audit was offline |

## 3. Test strategy

- **Pyramid.** Many fast **unit** tests (domain, repositories, game rules) → **widget** tests for every page and overlay → a few **integration** tests (`integration_test`) with fakes for IAP/time → manual/automated **E2E** on devices → performance/security/accessibility/store checks as focused suites.
- **Risk-based priority.** *Critical* = money, data loss, store rejection, launch failure. *High* = core gameplay/state correctness, platform blockers. *Medium* = noticeable but recoverable. *Low* = polish.
- **Determinism.** Seed every RNG (`BrixRunGame._rng`, wallet prize RNG, parental gate), inject a clock (`DateTime.now`) for streak/roulette/VIP tests, mute audio (`AudioService.muteAll`), fake IAP via `mocktail`.
- **Existing suite.** 184 tests / 26 files passed (§23). New cases below are **additional**; rows tagged `existing:` record scenarios already automated.
- **Traceability.** Each audit finding has ≥1 test ID (Audit §21). Probe-backed rows were executed in a scratch copy and **fail by design today** (they assert the desired behaviour).
- **Definition of done for a fix:** the matching test(s) pass, the 184-test suite stays green, `flutter analyze` is clean, and (for money/lifecycle) the device test passes.

## 4. Unit test scenarios

| ID | Description | Preconditions | Execution steps | Expected result | Actual result | Priority | Platform | Type | Automation | Status | Evidence |
|---|---|---|---|---|---|---|---|---|---|---|---|
| UNIT-001 | `spendCoins` rejects negative/zero amounts | Wallet 100 coins; in-memory datasource | `spendCoins(-500)` | Balance unchanged (100); error/ignored | **600** (balance increased) | High | Cross | Unit | Yes | **Failed** | [EXEC] PROBE-ECO-1; F-004 |
| UNIT-002 | `unlockPart` rejects negative cost and unknown part id | Wallet 100 coins | `unlockPart('premium_x', -1000)` | Rejected, coins unchanged | success=true, **1100** coins | High | Cross | Unit | Yes | **Failed** | [EXEC] PROBE-ECO-2; F-004 |
| UNIT-003 | `earnCoins` rejects negative amounts | Wallet 100 | `earnCoins(-50)` | Balance ≥ 100 (no decrease) | — | Medium | Cross | Unit | Yes | Not Run | F-004 |
| UNIT-004 | Streak resets after a missed calendar day | `lastPlayDate = now − 47 h`, streak 5 | `recordRunCompletion(10)` | streak = 1 | **6** | Medium | Cross | Unit | Yes | **Failed** | [EXEC] PROBE-ECO-3; F-003 |
| UNIT-005 | Streak +1 across consecutive calendar days incl. 23:50→00:10 and DST/timezone change | Injected clock; streak 4 | run on D, then D+1 (various times) | 5 each time | — | Medium | Cross | Unit | Yes | Not Run | F-003; existing:wallet_repository_test covers only "yesterday" |
| UNIT-006 | Second run on the same day keeps the streak | `lastPlayDate = 2 s ago`, streak 4 | `recordRunCompletion(10)` | streak = 4 | **1** | Medium | Cross | Unit | Yes | **Failed** | [EXEC] PROBE-ECO-4; F-003 |
| UNIT-007 | Roulette availability after date/timezone change and clock rewind | Injected clock; claim today | change date back/forward/tz | Matches product rule (once per calendar day); documented behaviour on rewind | — | Medium | Cross | Unit | Yes | Not Run | `wallet.dart:30-41` |
| UNIT-008 | Consumable grant is idempotent per `purchaseID` | Mock `InAppPurchase`; stream controller | deliver same `purchased` event twice | gems granted once (200) | **400** | High | Android/iOS | Unit | Yes | **Failed** | [EXEC] PROBE-IAP-1; F-010 |
| UNIT-009 | Stream error resolves/aborts pending `buy()` | Mock IAP; `buy(gems_small)` in flight | `ctrl.addError(...)` | `buy()` completes with failure ≤ timeout | still incomplete after 1 s | High | Android/iOS | Unit | Yes | **Failed** | [EXEC] PROBE-IAP-2; F-005 |
| UNIT-010 | Pending (Ask-to-Buy) → pending result; later `purchased` grants once | Mock IAP | emit `pending`, then `purchased` | UI result `pending=true`; single grant on final status | — | High | Android/iOS | Unit | Yes | Not Run | `in_app_purchase_store_repository.dart:197-213` |
| UNIT-011 | Restore re-applies cosmetic-bundle contents (parts/coins) | Entitlement `bundle_starter` absent, wallet wiped | restore → `restored` event | Bundle owned **and** wallet parts present (once) | — | High | Android/iOS | Unit | Yes | Not Run | F-011 |
| UNIT-012 | `buy()` throws (`queryProductDetails`/`buyConsumable` exception) → failure result, no stuck state | Mock IAP throws | call `buy` | Returns failed `PurchaseResult`; completer removed | — | High | Android/iOS | Unit | Yes | Not Run | F-012 |
| UNIT-013 | `spendGems`/`grantGems` validate amounts; spend cannot go negative | Entitlements 10 gems | `spendGems(-5)`, `(20)`, `grantGems(-1)` | Rejected / insufficient / ignored | — | Medium | Cross | Unit | Yes | Not Run | `in_app_purchase_store_repository.dart:73-95` |
| UNIT-014 | VIP daily claim: once per day; behaviour when subscription expires/cancels | Injected clock; VIP active | claim twice; simulate expiry | One claim/day; documented expiry policy | — | Medium | Cross | Unit | Yes | Not Run | F-022 |
| UNIT-015 | Hive adapters round-trip all models (typeIds 0–5); old-fixture read with missing new field | Hive in temp dir | write → read; read fixture lacking last field | Equal objects; no exception | — | High | Cross | Unit | Yes | Not Run | F-020; `wallet_model.g.dart:16-23` |
| UNIT-016 | Startup open-failure policy | Corrupt one box file | `initDependencies()` | Controlled failure → recovery path; other boxes intact | — | Critical | Cross | Unit | Partial | Not Run | F-013 |
| UNIT-017 | Score repository keeps top 20 per world, dedupes, orders | 30 scores | insert, query | 20 kept, deduped, sorted | — | Medium | Cross | Unit | Yes | Not Run | `score_local_repository.dart:13-48` |
| UNIT-018 | Mission progress with `jumps` metric ignores non-jumps | Game stub reporting counted jumps | complete run with spam taps | progress equals real jumps | — | Medium | Cross | Unit | Yes | Not Run | F-002 |
| UNIT-019 | Analytics event retention cap | 10 000 events | append, read | ≤ cap retained | — | Low | Cross | Unit | Yes | Not Run | F-021 |
| UNIT-020 | Analytics service never throws and never blocks the game | Datasource throws | `track()` | No exception; game unaffected | — | Low | Cross | Unit | Yes | Not Run | `local_analytics_service.dart:13-48` |
| UNIT-021 | Test mode inert when `isAvailable == false`; `toggle()`/`isOn=` no-op | Build without flag | set/toggle | `isOn` stays false | — | High | Cross | Unit | Partial | Not Run | `test_mode.dart:36-52`; see SEC-001 |
| UNIT-022 | Continue-cost sequence 100/250 coins then 20…320 gems | — | `continueOfferFor(0..6)` | As documented | Passed | Medium | Cross | Unit | Yes | **Passed** | existing:continue_cost_test (7) |
| UNIT-023 | Concurrent `WalletBloc` events do not lose updates | Wallet bloc + slow datasource | fire `EarnCoins` ×2 + `SpendCoins` concurrently | Final balance = exact sum | — | Medium | Cross | Unit | Yes | Not Run | F-019 |
| UNIT-024 | Reward pools/probabilities consistent; part→coin consolation | — | existing assertions | Pass | Passed | Medium | Cross | Unit | Yes | **Passed** | existing:reward_pools_test (9) |
| UNIT-025 | Wallet repository: earn/spend/unlock/chest/roulette/streak (existing scenarios) | — | existing assertions | Pass | Passed | High | Cross | Unit | Yes | **Passed** | existing:wallet_repository_test (11), wallet_bloc_test (11) |
| UNIT-026 | Stub store: gems, VIP daily, ownership | — | existing assertions | Pass | Passed | Medium | Cross | Unit | Yes | **Passed** | existing:stub_store_repository_test (12) |
| UNIT-027 | Localisation: language resolution, English fallback, key coverage for 6 languages | — | existing assertions | Pass | Passed | Medium | Cross | Unit | Yes | **Passed** | existing:localization_test (13) |
| UNIT-028 | World config, unlock thresholds, music catalogue & asset existence | — | existing assertions | Pass | Passed | Medium | Cross | Unit | Yes | **Passed** | existing:world_config_test (9), world_music_test (7), music_track_test (6) |
| UNIT-029 | Character editor/missions/ranking BLoC transitions | — | existing `bloc_test`s | Pass | Passed | Medium | Cross | Unit | Yes | **Passed** | existing:character_editor_bloc (6), mission_bloc (4), ranking_bloc (4) |

## 5. Widget test scenarios

| ID | Description | Preconditions | Execution steps | Expected result | Actual result | Priority | Platform | Type | Automation | Status | Evidence |
|---|---|---|---|---|---|---|---|---|---|---|---|
| WIDGET-001 | Store: buy flow resets `_busy` on success, failure, pending and **exception** | Fake `StoreRepository` (success/fail/pending/throws) | tap buy → pass gate | Buttons re-enabled; snack shown; no hang | — | Critical | Android/iOS | Widget | Yes | Not Run | F-005, F-012 |
| WIDGET-002 | Store restore: message only after stream applied; failure message on error | Fake store | tap Restore | Accurate message | — | High | Android/iOS | Widget | Yes | Not Run | F-012 |
| WIDGET-003 | Parental gate: correct → true; wrong → regenerates; **lockout after N wrong**; no guessable multiple choice | — | answer wrong ×N | Cooldown/lock; correct path works | — | Critical | Android/iOS | Widget | Yes | Not Run | F-009 |
| WIDGET-004 | Parental gate cannot be dismissed by barrier tap; cancel returns false | — | tap outside / Cancel | Returns false; no purchase | — | High | Cross | Widget | Yes | Not Run | `parental_gate.dart:23-28` |
| WIDGET-005 | Gem store: already-owned guard; insufficient gems → buy-gems prompt; redeem success | Fake store/wallet | each case | Correct messages; single spend | — | High | Cross | Widget | Yes | Not Run | `gem_store_page.dart:60-110`; F-017 |
| WIDGET-006 | Continue overlay: pay disabled when unaffordable; busy guard; decline | Fake `onPay` slow | double-tap pay | One pay call; decline works | — | High | Cross | Widget | Yes | Not Run | `runner_overlays.dart:115-260`; F-016 |
| WIDGET-007 | Game-over overlay: *Play again* tapped within 500 ms keeps the new run running | Mounted runner page/game | die → decline → tap Play again immediately | Run continues; one completion for the old run | Not executed at page level; defect reproduced at game level by PROBE-GAME-1 (`paused=true`, completions `[0]`) | High | Cross | Widget | Yes | Not Run | [EXEC] PROBE-GAME-1 (game-level only); F-001 |
| WIDGET-008 | Gallery: loading, empty, populated, delete confirm/cancel | Fake repo | render each state | States correct; delete requires confirm | — | Medium | Cross | Widget | Yes | Not Run | `character_gallery_page.dart:85-89,164-166` |
| WIDGET-009 | Editor: locked part purchase with coins (rarity price), premium part not buyable with coins | Wallet states | select locked part | Correct dialog/outcome | — | High | Cross | Widget | Yes | Not Run | `character_editor_page.dart:784,808` |
| WIDGET-010 | Home: gems chip/coins chip reflect state; test-mode gesture hidden when `isAvailable=false` | Fake sl | render; long-press title | No test-mode sheet in release config | — | High | Cross | Widget | Partial | Not Run | `home_page.dart:122` |
| WIDGET-011 | Ranking page: empty, many entries, long names, per-world | Fake repo | render | No overflow; ordering correct | — | Low | Cross | Widget | Yes | Not Run | `ranking_page.dart` |
| WIDGET-012 | Daily roulette page: one spin; double-tap safe; already-claimed view; countdown | Fake wallet bloc | tap spin ×2 | One claim; correct state | — | High | Cross | Widget | Yes | Not Run | `daily_roulette_page.dart:81,102` |
| WIDGET-013 | Wallet page renders totals; zero/large numbers | Fake wallet | render | Correct, no overflow | — | Low | Cross | Widget | Yes | Not Run | `wallet_page.dart` |
| WIDGET-014 | World selection: locked/unlocked states, unlock progress, `?character` handling | Fake state | render/tap locked | Locked explains requirement | — | Medium | Cross | Widget | Yes | Not Run | `world_selection_page.dart` |
| WIDGET-015 | Pre-run: music choice, on/off, back navigation | — | toggle, navigate | State passed to runner via `extra` | — | Low | Cross | Widget | Yes | Not Run | `pre_run_page.dart:39,180-188` |
| WIDGET-016 | Mission card, roulette button, portrait gate, preset/character painters (existing) | — | existing | Pass | Passed | Medium | Cross | Widget | Yes | **Passed** | existing:mission_card (3), roulette_button (3), portrait_orientation (8), character_preview_render (17), preset_characters (5), boss_render (4), hud_data (4), widget_test (4) |
| WIDGET-017 | Text scale 2.0 on Home, Store, Overlays, Editor: no overflow, controls reachable | `textScaler: 2.0` | pump pages | No `RenderFlex overflowed` | — | Medium | Cross | Widget | Yes | Not Run | F-030 |
| WIDGET-018 | Small (320×568) and tablet (800×1280) layouts: no overflow | `physicalSize` set | pump pages | No overflow; usable | — | Medium | Cross | Widget | Yes | Not Run | F-031 |
| WIDGET-019 | All 6 locales on key pages: no overflow; fallback to English for unsupported | locale override | pump | No overflow | — | Medium | Cross | Widget | Yes | Not Run | F-031, F-032 |
| WIDGET-020 | Semantics: every `IconButton`/tappable has a label (`meetsGuideline(labeledTapTargetGuideline)`) | — | run guideline checks | Pass | — | Medium | Cross | Widget | Yes | Not Run | F-030 |
| WIDGET-021 | Router: `/ranking/x` without `extra` → controlled fallback (no exception) | Router under test | `go('/ranking/medieval')` | Home/ranking default, no `TypeError` | — | Medium | Web | Widget | Yes | Not Run | F-006; `app_router.dart:122-126` |
| WIDGET-022 | Router: `/pre-run` and `/runner` without `extra` redirect home | — | `go` each | Redirect `/` | — | Medium | Cross | Widget | Yes | Not Run | `app_router.dart:24-28` |
| WIDGET-023 | Router: invalid `?character=` id | — | `go('/worlds?character=zzz')` | Graceful default | — | Low | Cross | Widget | Yes | Not Run | `app_router.dart:54-56` |
| WIDGET-024 | `/debug/analytics` not reachable in release configuration | Release-like flag | `go('/debug/analytics')` | Redirect/404 | — | Low | Web | Widget | Partial | Not Run | F-018 |
| WIDGET-025 | Audio settings persisted and applied (music/SFX) | — | toggle, restart | Persisted | — | Low | Cross | Widget | Yes | Not Run | F-040 (feature to be built) |
| WIDGET-026 | Back button behaviour on each page (pop vs `goNamed('home')`) | — | system back | Predictable, no lost state | — | Medium | Android | Widget | Partial | Not Run | `character_gallery_page.dart:54`, `ranking_page.dart:108` |

## 6. Integration test scenarios (`integration_test`, device/emulator or headless)

| ID | Description | Preconditions | Execution steps | Expected result | Actual result | Priority | Platform | Type | Automation | Status | Evidence |
|---|---|---|---|---|---|---|---|---|---|---|---|
| INT-001 | Fresh install boots to Home; seeds boxes; no exception | Clean app data | launch | Home visible; boxes open | — | Critical | Cross | Integration | Yes | Not Run | `main.dart:18-29` |
| INT-002 | Corrupt/locked Hive box at launch → recovery screen, other data intact | Corrupt one box file | launch | Recovery offered; app usable after | — | Critical | Cross | Integration | Partial | Not Run | F-013 |
| INT-003 | Persistence across restart: characters, wallet, entitlements, scores, missions | Populated data | kill & relaunch | Identical state | — | High | Cross | Integration | Yes | Not Run | F-020 |
| INT-004 | Mission completion → rewards (coins + 1 gem) exactly once per run | Mission near completion | finish run | One reward; no double | — | Medium | Cross | Integration | Yes | Not Run | `runner_page.dart:146-182` |
| INT-005 | Run completion invoked exactly once with the finished run's data (coins, meters, missions, ranking, analytics) | Fake repos | die→decline; and die→restart quickly | One record with correct values | Not executed at integration level; defect reproduced at game level by PROBE-GAME-1 (`completions=[0]`) | High | Cross | Integration | Yes | Not Run | [EXEC] PROBE-GAME-1 (game-level only); F-001 |
| INT-006 | Purchase end-to-end with fake IAP: gate → buy → entitlement + wallet grants (bundle) | Fake store plugin | buy `bundle_starter` | Owned; parts + coins + gems granted once | — | Critical | Android/iOS | Integration | Yes | Not Run | F-011 |
| INT-007 | Restore after data wipe re-applies bundle contents | Purchased state, then clear Hive | Restore | Owned **and** parts present | — | High | Android/iOS | Integration | Yes | Not Run | F-011 |
| INT-008 | Pause/resume engine during run and boss fight (Flame) | — | pause/resume; background/foreground | State preserved; no hidden-time movement | — | High | Cross | Integration | Partial | Not Run | `flame_game.dart:321-345` |
| INT-009 | Continue with coins then gems; cost escalation; wallet debited exactly once | Wallet funded | die → pay → die → pay | Costs 100/250/20…; balances correct | — | High | Cross | Integration | Yes | Not Run | F-016; existing:continue_flow_test covers UI flow |
| INT-010 | Asset loading: every asset in `pubspec` exists; audio preload failure tolerated | — | launch; delete one asset in test | No crash; silent fallback | — | Medium | Cross | Integration | Yes | Not Run | `audio_service.dart:52-58` |
| INT-011 | Device locale detection incl. unsupported locale | Set locale | launch | English fallback | — | Low | Cross | Integration | Yes | Not Run | `app_localizations.dart:48-60` |
| INT-012 | Analytics session/events persisted and capped | — | run sessions | Counters correct; cap holds | — | Low | Cross | Integration | Yes | Not Run | F-021 |
| INT-013 | CI: `flutter pub get` with the **declared** minimum SDK either succeeds or the constraint is corrected | CI matrix | resolve with min SDK | Consistent with `pubspec.lock` | `pubspec` says `>=3.0.0`, lock `>=3.12.0` | Low | Cross | Static | Yes | **Failed** | [CMD] F-007 |

## 7. End-to-end test scenarios (device/emulator or browser; Patrol/Maestro/Playwright where noted)

| ID | Description | Preconditions | Execution steps | Expected result | Actual result | Priority | Platform | Type | Automation | Status | Evidence |
|---|---|---|---|---|---|---|---|---|---|---|---|
| E2E-001 | Happy path: launch → create/save character → pick world → pre-run → run → die → decline continue → ranking shows score | Fresh install | perform the flow | Score appears in ranking; wallet credited; mission progress updated | — | Critical | Android | E2E | Partial | Not Run | FUNC-001…016 |
| E2E-002 | First-run tutorial shown once, never lethal; second run has no tutorial | Fresh install | run twice | Tutorial first run only | — | Medium | Cross | E2E | Partial | Not Run | `tutorial_director.dart`, `tutorial_prefs.dart` |
| E2E-003 | Boss fight win → victory overlay → chest → wallet updated | Short track (test mode in debug) | defeat boss | Victory, rewards 200 coins / 2,500 score, chest opens once | — | High | Android | E2E | Partial | Not Run | `boss_fight_controller.dart:111-164` |
| E2E-004 | Daily roulette → part unlocked → visible in editor; second spin blocked same day | Clock controllable | spin twice | One claim/day | — | High | Android | E2E | Partial | Not Run | FUNC-011 |
| E2E-005 | Real purchase with **licence tester**: parental gate → Play sheet → grant → restart → still owned; cancel; pending; refund | Internal track build, tester account | each branch | Correct grants/no grants | — | Critical | Android | E2E | No | **Blocked** | No keystore/AAB/console products (F-025, F-028) |
| E2E-006 | Background/foreground during run, continue offer and game-over; music + engine state | Device | Home button → return | Engine resumes only if it was running; music silent in background | — | High | Android | E2E | Partial | Not Run | F-014 |
| E2E-007 | Kill app mid-run → relaunch → data intact, no phantom state | Device | swipe away; relaunch | Wallet/progress consistent; unbanked coins policy documented | — | Medium | Android | E2E | Partial | Not Run | §5.3 |
| E2E-008 | Incoming call/notification/audio-focus loss during run | Device | call arrives | Music pauses/resumes; game paused or safe | — | Medium | Android | E2E | No | Not Run | ANDROID-010 |
| E2E-009 | Web: load demo, first tap starts audio, play a run, refresh | Browser | as described | Works; refresh on `/ranking/*` handled | — | High | Web | E2E | Yes (Playwright) | Not Run | F-006, F-039 |
| E2E-010 | Rapid restart ×50 (including taps within 500 ms of game-over) — no freeze, no leak | Device/emulator | automate taps | Every run starts and stays live | Not executed on a device; defect reproduced at game level by PROBE-GAME-1 (frozen run) | High | Cross | E2E | Yes | Not Run | [EXEC] PROBE-GAME-1 (game-level only); F-001 |

## 8. Gameplay validation scenarios

### 8.1 Functional features (numbering matches Audit §6)

| ID | Description | Preconditions | Execution steps | Expected result | Actual result | Priority | Platform | Type | Automation | Status | Evidence |
|---|---|---|---|---|---|---|---|---|---|---|---|
| FUNC-001 | Character create/edit/save/delete | — | edit every slot; save; reopen; delete | Persisted; delete confirms | — | High | Cross | Manual/Widget | Partial | Not Run | existing:character_editor_bloc, preview render |
| FUNC-002 | Presets load into editor and are editable | — | choose preset | Fields populated | — | Low | Cross | Widget | Yes | Not Run | existing:preset_characters_test |
| FUNC-003 | Gallery selection → `/worlds?character=` carries id | ≥2 characters | select | Correct character in run | — | Medium | Cross | Widget | Yes | Not Run | `app_router.dart:54-56` |
| FUNC-004 | Worlds: 8 listed, 2 unlocked, unlock by accumulated coins | Wallet varied | open list | Locked shows requirement; unlock works | — | Medium | Cross | Widget | Yes | Not Run | existing:world_config_test |
| FUNC-005 | Pre-run music/track choice flows to the runner | — | pick track | Track plays; off = silent | — | Low | Cross | Widget | Partial | Not Run | `pre_run_page.dart` |
| FUNC-006 | Runner basics: 3 lanes, jump, slide, zones at 200/600 m | — | play | Behaviour per docs | — | Critical | Cross | Manual | Partial | Not Run | existing:game_loop_test, player_position_test |
| FUNC-007 | Obstacles, coins, power-ups, multiplier ×2/×3/×5 at 10/25/50 streak | — | play/simulate | Per formulas | — | High | Cross | Unit | Yes | Not Run | `brix_run_game.dart:469-472,497-` |
| FUNC-008 | Boss: 3 hearts, dash every 5th dodge, victory | — | fight | Per docs | — | High | Cross | Widget | Yes | Not Run | existing:boss_fight_test |
| FUNC-009 | Continue after death: pricing, same-point revive, 1.5 s shield | — | die, pay | Revive in lane 1 with shield | — | High | Cross | Widget | Yes | Not Run | existing:continue_flow_test |
| FUNC-010 | Tutorial scripted sequence | First run | follow hints | Four non-lethal steps | — | Medium | Cross | Manual | Partial | Not Run | `tutorial_director.dart` |
| FUNC-011 | Daily roulette once per calendar day | — | spin; change date | Blocked until next day | — | High | Cross | Unit | Yes | Not Run | UNIT-007 |
| FUNC-012 | Chests: common vs VIP (streak ≥ 3) | Streak states | open | Correct pool | — | Medium | Cross | Unit | Yes | Not Run | F-003; `wallet.dart:42` |
| FUNC-013 | Part unlock with coins; premium parts not buyable with coins | — | try both | Correct | — | Medium | Cross | Widget | Yes | Not Run | WIDGET-009 |
| FUNC-014 | Wallet page totals | — | open | Earned/spent/balance correct | — | Low | Cross | Widget | Yes | Not Run | WIDGET-013 |
| FUNC-015 | Missions: 3 active, rotate, reward once | — | complete missions | Coins + 1 gem once | — | Medium | Cross | Integration | Yes | Not Run | INT-004 |
| FUNC-016 | Ranking per world top 20 | 25 runs | view | 20 shown | — | Low | Cross | Unit | Yes | Not Run | UNIT-017 |
| FUNC-017 | Store catalogue, purchase, restore (stub on web, real on mobile) | — | each | Correct | — | Critical | Cross | Integration | Partial | Not Run | existing:stub_store_repository_test; real adapter untested |
| FUNC-018 | Gem store redemption | — | redeem | Correct; no double spend | — | Medium | Cross | Widget | Yes | Not Run | WIDGET-005 |
| FUNC-019 | VIP perks: 25 gems/day, coins ×1.5 | VIP | claim / earn | Applied | — | Medium | Cross | Unit | Yes | Not Run | existing:stub_store_repository_test |
| FUNC-020 | Language auto-detect and fallback | Locales | start | Correct | — | Low | Cross | Integration | Yes | Not Run | existing:localization_test |
| FUNC-021 | Portrait lock / web rotate gate | Mobile web | rotate | Gate covers game | — | Medium | Web | Widget | Yes | Not Run | existing:portrait_orientation_test |
| FUNC-022 | Local analytics sessions/D1/D7/events | — | use app | Counters correct | — | Low | Cross | Unit | Yes | Not Run | **feature never loaded by tests** (0 %) |
| FUNC-023 | Test mode available only in debug/profile (or with define) | Release build | long-press title 10 s | Nothing happens in store build | — | High | Cross | Manual | Partial | Not Run | SEC-001 |

### 8.2 Gameplay rules and balance

| ID | Description | Preconditions | Execution steps | Expected result | Actual result | Priority | Platform | Type | Automation | Status | Evidence |
|---|---|---|---|---|---|---|---|---|---|---|---|
| GAME-001 | Speed ramp +12 / 5 s, cap 900 | Game with fake time | advance 300 s | speed 900 at ≈283 s; never above | — | Medium | Cross | Unit | Yes | Not Run | `brix_run_game.dart:353-358` [CALC] |
| GAME-002 | Obstacle spawn interval vs speed/zone; document the unreachable 0.65 s floor | — | sample intervals | ≈1.96 s start; ≥ ≈1.02 s at cap; floor never hit (decide: raise difficulty or drop clamp) | — | Low | Cross | Unit | Yes | Not Run | `:359-366`, `:297-301` [CALC] |
| GAME-003 | Score formula and multipliers | — | scripted run | `meters + coins×5 + streak×2` × multiplier | — | Medium | Cross | Unit | Yes | Not Run | `:469-472` |
| GAME-004 | Obstacle resolution matrix: type × (running, jumping, sliding, boost, shield) | — | enumerate | Per rules (overhead only slide; boost/ shield absorb) | — | High | Cross | Unit | Yes | Not Run | `collision_system.dart:18-55` |
| GAME-005 | Pickups collected only within window and correct lane; magnet adjacency | — | enumerate | Per rules | — | Medium | Cross | Unit | Yes | Not Run | `:61-87` |
| GAME-006 | Shield sources: hero innate, power-up 10 s, revive 1.5 s; break effect | — | hit with each | One hit absorbed | — | Medium | Cross | Unit | Yes | Not Run | `brix_run_game.dart:611-635` |
| GAME-007 | Power-up durations: shield 10 s, magnet 5 s, boost 4 s (+230 speed) | — | activate | Expire on time; do not stack unexpectedly | — | Medium | Cross | Unit | Yes | Not Run | `:135-139` |
| GAME-008 | Boss flow: intro→fight→defeated→victory; attack cadence 1.15→0.70 s; dash each 5th dodge | — | simulate | Per docs | — | High | Cross | Unit | Yes | Not Run | existing:boss_fight_test (9) |
| GAME-009 | Continue offer: engine paused, pay, revive same point, threats cleared, shield; spend confirmed | Wallet/gems | scenarios | Exactly one charge; revive only if spend succeeded | — | High | Cross | Widget | Yes | Not Run | F-016 |
| GAME-010 | **Spawn fairness**: 10 000 seeded spawn sequences at max speed — a reachable action always exists | Seeded RNG | simulate player-reachability | 0 unavoidable sequences | — | High | Cross | Unit | Yes | Not Run | F-037; `spawn_system.dart:12-27` |
| GAME-011 | Difficulty telemetry/playtest: median first-death time, retention of first 60 s | ≥ 20 playtesters | collect | Target bands agreed (e.g. ≥ 70 % of sessions > 60 s) | — | Medium | Cross | Manual | No | Not Run | F-037 |
| GAME-012 | `jumpCount` counts only jumps that start | Mounted game | 10 rapid swipe-ups | `jumpCount == 1` | **10** | Medium | Cross | Widget | Yes | **Failed** | [EXEC] PROBE-GAME-2; F-002 |
| GAME-013 | Tutorial obstacles are never lethal | First run | collide | No hit | — | Low | Cross | Widget | Yes | Not Run | `collision_system.dart:25-29` |
| GAME-014 | Frame-hitch behaviour: `update(0.2)` never skips pickups/obstacles | Mounted game | inject large dt | Same outcomes as small steps | — | Medium | Cross | Widget | Yes | Not Run | F-015 |
| GAME-015 | Track length per world and boss trigger | 8 worlds | read config | Per `world_config` | — | Low | Cross | Unit | Yes | Not Run | existing:world_config_test |
| GAME-016 | Each mission type progresses from the right metric | Mission set | simulate runs | Correct progress | — | Medium | Cross | Unit | Yes | Not Run | F-002 |
| GAME-017 | Character types: mysterious ×2/streak 10 start; hero shield | — | start run | Per code | — | Low | Cross | Unit | Yes | Not Run | `brix_run_game.dart:699-716` |
| GAME-018 | Existing engine tests (loop, position, HUD, continue economy) | — | existing | Pass | Passed | High | Cross | Unit/Widget | Yes | **Passed** | existing:game_loop (9), player_position (7), hud_data (4), continue_* (19), boss_* (13) |
| GAME-019 | Obstacle streak resets on hit; multiplier thresholds 10/25/50 | — | scripted | Per formula | — | Medium | Cross | Unit | Yes | Not Run | `:497-510` |

## 9. Game-state transition tests

| ID | Description | Preconditions | Execution steps | Expected result | Actual result | Priority | Platform | Type | Automation | Status | Evidence |
|---|---|---|---|---|---|---|---|---|---|---|---|
| STATE-001 | `running → bossIntro → bossFight → bossDefeated → victory` only in this order | Track reaches boss | drive phases | Order respected; no skipping | — | High | Cross | Unit | Yes | Not Run | `boss_fight_controller.dart:12-36` |
| STATE-002 | Hits during `bossIntro`/`bossDefeated`/`victory` are ignored or defined | Boss phases | `hitObstacle()` in each | Defined, no continue offer in victory | — | Medium | Cross | Unit | Yes | Not Run | `:611` |
| STATE-003 | Two hits in the same frame → one continue offer | Alive | call `hitObstacle()` twice | Single offer; `awaitingContinue` once | — | High | Cross | Unit | Yes | Not Run | `:641-651` |
| STATE-004 | `continueRun()` when not awaiting is a no-op | Not awaiting | call | No state change, no charge | — | Medium | Cross | Unit | Yes | Not Run | `:657-660` |
| STATE-005 | `declineContinue()` twice → exactly one `onRunComplete` | Awaiting | call twice | One completion | — | High | Cross | Unit | Yes | Not Run | `:680-697` |
| STATE-006 | `restart()` during continue offer | Awaiting | restart | Clean new run; overlays reset | — | Medium | Cross | Widget | Yes | Not Run | `:699-747` |
| STATE-007 | `restart()` during the 500 ms game-over delay | Game over just triggered | restart immediately; pump 700 ms | New run running; old run reported once | `paused=true`, `completions=[0]` | High | Cross | Widget | Yes | **Failed** | [EXEC] PROBE-GAME-1; F-001 |
| STATE-008 | `restart()` during the 400 ms victory delay | Boss defeated | restart immediately | New run not affected by old callback | — | High | Cross | Widget | Yes | Not Run | `boss_fight_controller.dart:146-164` (same pattern) |
| STATE-009 | Pause toggle during continue offer / game over | — | tap pause | Ignored or consistent | — | Medium | Cross | Widget | Yes | Not Run | `runner_page.dart:360` |
| STATE-010 | Resume after background in each state (running, boss, continue, game over, paused-by-user) | Device | background → foreground | Engine resumes **only** if backgrounded while running | — | High | Android | Integration | Partial | Not Run | `flame_game.dart:321-345` |
| STATE-011 | Dispose during pending delayed callbacks / mount-restart ordering | Widget test | pop page during delays | No exception; no callbacks after dispose | — | Medium | Cross | Widget | Yes | Not Run | `brix_run_game.dart:693`, `runner_page.dart:271-277` |

## 10. Collision and physics tests

| ID | Description | Preconditions | Execution steps | Expected result | Actual result | Priority | Platform | Type | Automation | Status | Evidence |
|---|---|---|---|---|---|---|---|---|---|---|---|
| COLL-001 | Obstacle resolved exactly once at `depth ≥ 1.0` (same lane vs other lane) | — | advance depths incl. large steps | One outcome per obstacle; never skipped | — | High | Cross | Unit | Yes | Not Run | `collision_system.dart:18-55` |
| COLL-002 | Jump clears only when `0.10 < jumpProgress < 0.90`, never overhead | — | vary jump phase | Per rule | — | High | Cross | Unit | Yes | Not Run | `:36-41` |
| COLL-003 | Slide clears barrier and overhead only | — | vary type | Per rule | — | Medium | Cross | Unit | Yes | Not Run | `:42-46` |
| COLL-004 | Boost clears everything and marks collided effect; shield absorbs once | — | activate | Per rule | — | Medium | Cross | Unit | Yes | Not Run | `:47-52` |
| COLL-005 | Pickup window vs worst frame time: window 0.24 depth ⇒ 140 ms at 900 px/s; no skip with hitch | Mounted game | inject 200 ms frame at max speed | Pickup still collected (or clamp prevents skip) | Window numbers measured (571 ms start / 140 ms max); hitch case not run | Low | Cross | Unit | Yes | Not Run | [EXEC] PROBE-GAME-4 (numbers only, passed); F-015 |
| COLL-006 | Magnet pulls adjacent lanes only; magnetised coins collected on arrival | — | activate magnet | Per rule | — | Low | Cross | Unit | Yes | Not Run | `coin_component.dart:54-66` |

## 11. Input and gesture tests

| ID | Description | Preconditions | Execution steps | Expected result | Actual result | Priority | Platform | Type | Automation | Status | Evidence |
|---|---|---|---|---|---|---|---|---|---|---|---|
| INPUT-001 | Keyboard: arrows/WASD/space map correctly; key repeat ignored | Web/desktop | hold keys | One action per press | — | Medium | Web | Widget | Yes | Not Run | `brix_run_game.dart:516-541` |
| INPUT-002 | Swipe by displacement ≥ 24 px (slow drags) and velocity fallback; diagonal resolves to dominant axis | Device | slow/fast swipes | Correct lane/jump/slide | — | High | Android | Manual/Widget | Partial | Not Run | `runner_page.dart:285-336` |
| INPUT-003 | Tap zones: left third/right third lane, centre top jump, centre bottom slide | Device | tap zones | Correct | — | High | Android | Widget | Yes | Not Run | `runner_page.dart:344-354` |
| INPUT-004 | Input ignored while paused | Paused | swipe/tap/keys | No action | — | Medium | Cross | Widget | Yes | Not Run | `runner_page.dart:300,345`; `brix_run_game.dart:522-524` |
| INPUT-005 | No gameplay input processed or counted during continue offer | Awaiting continue | tap/swipe | No effect, `jumpCount` unchanged | `jumpCount 0 → 2` | Medium | Cross | Widget | Yes | **Failed** | [EXEC] PROBE-GAME-3; F-002 |
| INPUT-006 | Input after game over ignored | `isAlive=false` | tap | No action | — | Low | Cross | Widget | Yes | Not Run | `brix_run_game.dart:486-510` |
| INPUT-007 | Multi-touch: two simultaneous swipes | Device | two fingers | Defined (first wins / both ignored), no crash | — | Low | Android | Manual | No | Not Run | `runner_page.dart:285-336` (single pan tracker) |
| INPUT-008 | Rapid lane changes at max speed: lane-change latency and queueing | Device | spam swipes | Smooth, no teleport; latency within budget | — | Medium | Cross | Perf | Partial | Not Run | `player_component.dart:103-108` |
| INPUT-009 | Jump while sliding / slide while jumping rules | — | combine | Jump only from running; slide not from jump | — | Low | Cross | Unit | Yes | Not Run | `player_component.dart:84-101` |
| INPUT-010 | Edge/back gestures do not conflict with lane swipes (Android predictive back; iOS edge swipe) | Device | swipe from edges | Game input unaffected or back handled intentionally | — | Medium | Android/iOS | Manual | No | Not Run | no `PopScope` in runner |
| INPUT-011 | Input-to-action latency ≤ 1 frame (touch → lane target set) | Profile build | instrument | ≤ 16.7 ms | — | Medium | Cross | Perf | Partial | Not Run | `player_component.dart:103-108` |

## 12. Performance tests (profile mode; **none measured yet**)

| ID | Description | Preconditions | Execution steps | Expected result (acceptance) | Actual result | Priority | Platform | Type | Automation | Status | Evidence |
|---|---|---|---|---|---|---|---|---|---|---|---|
| PERF-001 | Cold start to first interactive frame (release/profile) | Low-end + mid device | 10 cold starts | Baseline recorded; budget set (proposal: ≤ 2.5 s mid, ≤ 4 s low-end) | — | High | Android | Perf | Partial | Not Run | `main.dart:18-29` sequential box opens |
| PERF-002 | Steady-state run: frame build/raster times | Profile build, 60 & 90/120 Hz | play 3 min normal | p95 ≤ 16.7 ms (60 Hz) / 8.3 ms (120 Hz); < 1 % janky frames | — | High | Cross | Perf | Partial | Not Run | DevTools Performance |
| PERF-003 | Boss fight peak load | same | fight boss | no sustained missed frames | — | Medium | Cross | Perf | Partial | Not Run | `boss_fight_controller.dart`, `boss_painters.dart` |
| PERF-004 | Character editor painter during slider/colour changes | Mid device | drag controls | frame ≤ budget | — | Medium | Cross | Perf | Partial | Not Run | F-038 |
| PERF-005 | 50 consecutive restarts: memory slope and component count | Profile | script restarts | memory returns to baseline ±10 %; no growth in `children` | — | High | Cross | Perf | Yes | Not Run | `restart()` |
| PERF-006 | 30-minute session: memory/CPU/thermal; analytics box growth | Device | play | stable; box growth bounded | — | Medium | Cross | Perf | Partial | Not Run | F-021 |
| PERF-007 | Background/resume latency and state | Device | cycle 20× | resume < 1 s, no leaks | — | Medium | Android | Perf | Partial | Not Run | `flame_game.dart:321-345` |
| PERF-008 | Low-end device (2 GB RAM, 60 Hz HD) playability | Device | play | ≥ 55 fps average; no OOM | — | High | Android | Perf | No | Not Run | Audit §11.3 |
| PERF-009 | Frame-rate independence: distance/score after 30 s equal at 60 vs 120 Hz (±1 %) | Two devices or emulated refresh | run scripted | Equivalent progress | — | Medium | Cross | Perf | Partial | Not Run | `dt` usage `[INSP]` |
| PERF-010 | Battery drain over 30 min | Device | measure | Within agreed budget (set from baseline) | — | Low | Android | Perf | No | Not Run | Audit §11.3 |
| PERF-011 | Hive open time vs `analytics_events` size (0 / 10 k / 100 k) | Instrumented | open | No super-linear startup growth | — | Medium | Cross | Perf | Yes | Not Run | F-021 |
| PERF-012 | AAB/download size and install size | Built AAB | `bundletool` size | Reported; audio assets 10.83 MB MP3 reviewed | — | Low | Android | Perf | Yes | Not Run | assets |
| PERF-013 | Web: load time and time-to-first-audio; memory | Chrome | Lighthouse/Playwright | Baseline recorded | — | Medium | Web | Perf | Yes | Not Run | F-039 |

## 13. Security tests

| ID | Description | Preconditions | Execution steps | Expected result | Actual result | Priority | Platform | Type | Automation | Status | Evidence |
|---|---|---|---|---|---|---|---|---|---|---|---|
| SEC-001 | Test mode inert in a store-style release (no define) | Release build | long-press title 10 s; try URL tricks | No test-mode sheet; `isOn` stays false | — | High | Android/Web | Security | Partial | Not Run | `test_mode.dart:36-52` |
| SEC-002 | No release/CI script passes `BRIX_TESTMODE=true` | Repo | search tracked files | No match in workflows/android/tool/web | **No match** in `.github`, `android`, `tool`, `web` (only README/docs/`test_mode.dart` mention it) | High | Cross | Static | Yes | **Passed** | [CMD] tracked-file search; keep as a CI check (Audit §23) |
| SEC-003 | `/debug/analytics` unreachable in release web | Release web build | open URL | Not found/redirect | Route has no release gate [INSP] | Low | Web | Security | Yes | Not Run | F-018 |
| SEC-004 | Local tamper: edit wallet/entitlements Hive files | Rooted device/web devtools | modify, relaunch | Behaviour documented; accepted risk recorded | — | Medium | Cross | Security | No | Not Run | F-022 |
| SEC-005 | Purchase replay/duplicate delivery | Mock IAP | see UNIT-008 | No double grant | Same scenario as UNIT-008 (executed there: 400 vs 200); not separately run at security-test level | High | Android/iOS | Security | Yes | Not Run | [EXEC] PROBE-IAP-1 (see UNIT-008); F-010 |
| SEC-006 | Subscription expiry/cancel behaviour documented and consistent | VIP bought then cancelled | wait/simulate | Policy documented (current: VIP stays active) | — | Medium | Android/iOS | Manual | No | Not Run | F-022; README limitation |
| SEC-007 | Parental gate resistance: scripted random guessing success rate | Gate widget | 1 000 attempts | Cooldown/lockout limits success; not 1/3 per try unlimited | Design shows 3 options, unlimited tries [INSP] | Critical | Android/iOS | Security | Yes | Not Run | F-009 |
| SEC-008 | App makes no network calls (runtime proxy capture) | Device + proxy | use app 10 min (no purchase) | Zero app-level requests | **No network API in `lib/`** [INSP grep] | Medium | Android | Security | Partial | Not Run | Audit §10 |
| SEC-009 | Secret scanning in CI (gitleaks) | CI | run on history | No findings | **No matches in 232 tracked files** (regex scan) [CMD]; history not scanned | Medium | Cross | Static | Yes | Not Run | history scan outstanding |
| SEC-010 | Dependency advisories / outdated direct deps | Online | OSV-Scanner / `pub outdated` | No known critical advisories | Offline | Medium | Cross | Static | Yes | **Blocked** | [NV] offline |
| SEC-011 | Merged manifest review: permissions, backup flags, exported components | Built APK/AAB | `apkanalyzer manifest print` | Only BILLING (+ required by plugins); backup policy explicit | — | High | Android | Security | Yes | **Blocked** | licences/build not available; F-023 |
| SEC-012 | Release signing verification: non-debug certificate; build fails without keystore | Release pipeline | `jarsigner -verify`; remove `key.properties` | Verified upload cert; build fails when key missing | Fallback to debug keys exists [INSP] | Critical | Android | Security | Yes | Not Run | F-025 |
| SEC-013 | Android backup content (what Hive data is backed up/restored; children's data) | Device | `bmgr`/`adb` | Behaviour matches privacy statements | — | Medium | Android | Security | No | Not Run | F-023 |
| SEC-014 | Web: headers/CSP at host; inline script impact | Deployed site | inspect | Documented limitation (GitHub Pages) | — | Low | Web | Security | Yes | Not Run | `web/index.html` |
| SEC-015 | Release logs contain no sensitive data | Release build | `adb logcat` during purchase | None | — | Low | Android | Security | Partial | Not Run | Audit §10.1 |
| SEC-016 | Privacy policy/Data Safety statements reconcile with real data flows (IAP, local analytics, backup) | Final docs | line-by-line review | Every statement true | Drafts only | Critical | Both stores | Manual | No | Not Run | F-026 |

## 14. Accessibility tests (WCAG 2.2 AA used as a reference; store-formal requirements **[NV]**)

| ID | Description | Preconditions | Execution steps | Expected result | Actual result | Priority | Platform | Type | Automation | Status | Evidence |
|---|---|---|---|---|---|---|---|---|---|---|---|
| A11Y-001 | Screen reader (TalkBack/VoiceOver) announces every interactive control with a meaningful label (incl. emoji-only currency icons, runner HUD, overlays) | Device with screen reader | traverse each page | All controls labelled and operable | Only 10 semantics/tooltip usages in `lib/` [INSP grep] | Medium | Android/iOS | Manual | No | Not Run | F-030, F-032 |
| A11Y-002 | 200 % text scale: no clipped/overflowing text; actions reachable | OS font scale 2.0 | open all pages | No overflow | No `textScaler` handling in `lib/` [INSP grep] | Medium | Cross | Widget | Yes | Not Run | WIDGET-017; F-030 |
| A11Y-003 | Contrast ≥ 4.5:1 (text) / 3:1 (UI) for key colour pairs (buttons, HUD, overlays, mission/hearts) | Theme colours | compute ratios | Pass | — | Medium | Cross | Static | Yes | Not Run | F-030 |
| A11Y-004 | Touch targets ≥ 48 dp (custom icon buttons, overlay buttons, HUD pause) | Device | measure | Pass | Theme sets 48×48 for buttons only [INSP] | Medium | Android/iOS | Manual | Partial | Not Run | `app_theme.dart:23` |
| A11Y-005 | Reduced motion / animations disabled honoured (screen shake, celebrations, rotating rays) | OS setting on | play | Effects reduced/disabled | No `disableAnimations` handling in `lib/` [INSP grep] | Low | Cross | Manual | Partial | Not Run | F-030 |
| A11Y-006 | No colour-only information (hearts, power-up timers, mission progress, locked/unlocked) | Colour-blind simulation | review | Shape/text accompanies colour | — | Low | Cross | Manual | No | Not Run | F-030 |
| A11Y-007 | Keyboard focus order and visible focus (web/desktop) for menus and overlays | Browser | Tab through | Logical order; operable | — | Low | Web | Manual | Partial | Not Run | F-030 |
| A11Y-008 | Web pinch-zoom allowed (viewport) | Mobile browser | pinch | Zoom works (or documented as game-canvas exception) | `maximum-scale=1.0, user-scalable=no` [INSP] | Low | Web | Manual | Yes | Not Run | `web/index.html:17-18` |
| A11Y-009 | Screen reader can pause, continue, decline and restart a run | Device | operate overlays | Reachable and announced | — | Medium | Android/iOS | Manual | No | Not Run | `runner_overlays.dart:1698` only labelled control found |
| A11Y-010 | Global sound settings: mute music/SFX, persisted | App | toggle; restart | Persisted | No global setting exists [INSP] | Low | Cross | Widget | Yes | Not Run | F-040 |

## 15. Android compatibility tests

| ID | Description | Preconditions | Execution steps | Expected result | Actual result | Priority | Platform | Type | Automation | Status | Evidence |
|---|---|---|---|---|---|---|---|---|---|---|---|
| ANDROID-001 | `flutter build appbundle --release` succeeds with upload key | Licences accepted; `key.properties` | build | AAB produced | Licences **not accepted**; no `key.properties` | Critical | Android | Manual | Yes | **Blocked** | `flutter doctor -v` [CMD]; F-025, F-029 |
| ANDROID-002 | AAB/APK signed with **upload key**, not debug certificate | Built AAB | `jarsigner -verify` / `apksigner` | Upload cert fingerprint | — | Critical | Android | Security | Yes | **Blocked** | F-025 |
| ANDROID-003 | Merged manifest: permissions/backup/exported | Built artifact | `apkanalyzer manifest print` | BILLING (+plugin-required) only; explicit backup policy | — | High | Android | Security | Yes | **Blocked** | F-023 |
| ANDROID-004 | Smoke on minSdk 24 (Android 7) low-end device | Device | install, play 5 min | No crash; playable | — | High | Android | Manual | No | Not Run | `minSdk=24` [INSP] |
| ANDROID-005 | targetSdk 36 behaviours: edge-to-edge/insets, predictive back, notch/cutout | Android 15/16 device | navigate | UI not obscured; back behaves | — | High | Android | Manual | No | Not Run | `build.gradle.kts:38` (targetSdk 36 via Flutter default) |
| ANDROID-006 | Portrait lock on tablet/foldable/split-screen/resizable window | Large device | rotate/resize | Defined behaviour; no crash | — | Medium | Android | Manual | No | Not Run | `AndroidManifest.xml:14` |
| ANDROID-007 | Adaptive/themed/legacy icons render correctly | Device | launcher | No clipping; monochrome icon decision | — | Low | Android | Manual | No | Not Run | `res/mipmap-*` |
| ANDROID-008 | Splash/launch screen (Android 12+ system splash) | Android 12+ | cold start | No white flash; correct branding | — | Low | Android | Manual | No | Not Run | `res/drawable/launch_background.xml` |
| ANDROID-009 | Back button on every page incl. runner, pre-run, overlays | Device | press back | Intentional behaviour; no accidental exit mid-run | No `PopScope` in runner pages [INSP] | Medium | Android | Manual | Partial | Not Run | WIDGET-026 |
| ANDROID-010 | Audio focus and interruptions (calls, other media, headset unplug) | Device | trigger each | Music pauses/resumes; SFX sane | — | Medium | Android | Manual | No | Not Run | F-014 |
| ANDROID-011 | **Play Billing** with licence testers: success, cancel, pending, error/offline, refund, restore, consumable replay | Internal-track build; products created | run each branch | Per UNIT-008…012 and INT-006/007 | — | Critical | Android | E2E | No | **Blocked** | F-005, F-010, F-011, F-028 |
| ANDROID-012 | R8/shrinker release smoke (Flame/Hive/IAP/audio, no reflection crashes) | Release build | install, play, purchase flow | No crash | — | High | Android | Manual | Partial | **Blocked** | F-029 |
| ANDROID-013 | ABIs (arm64-v8a, armeabi-v7a, x86_64) install/launch | Devices/emulators | install | Works | — | Low | Android | Manual | Partial | Not Run | Flutter default ABIs assumed [NV] |
| ANDROID-014 | Play pre-launch report / Android vitals (crashes, ANR, accessibility, security warnings) | Console upload | review report | No critical issues | — | Medium | Android | Manual | No | **Blocked** | needs console |
| ANDROID-015 | Backup/restore behaviour of app data (auto-backup, device transfer) | Device pair | restore | Matches policy (F-011/F-023 decisions) | — | Medium | Android | Manual | No | Not Run | F-023 |

## 16. iOS compatibility tests (**all Blocked**: no `ios/` project; Windows host; no macOS/Xcode/device)

| ID | Description | Preconditions | Execution steps | Expected result | Actual result | Priority | Platform | Type | Automation | Status | Evidence |
|---|---|---|---|---|---|---|---|---|---|---|---|
| IOS-001 | Create `ios/` project, set bundle id, deployment target, icons, launch screen | macOS + Xcode | `flutter create --platforms=ios .`; configure | Project builds | — | Critical | iOS | Manual | Partial | **Blocked** | F-024 |
| IOS-002 | `flutter build ios --no-codesign` in CI (macOS runner) | ios/ exists | CI job | Succeeds | — | High | iOS | Static | Yes | **Blocked** | F-024 |
| IOS-003 | Run on small and large iPhone (simulator + device); safe areas/notch | Device | smoke | Playable; insets correct | — | High | iOS | Manual | No | **Blocked** | F-024 |
| IOS-004 | Orientation handling and iPad decision (supported/unsupported) | Device | rotate | Portrait lock honoured | — | Medium | iOS | Manual | No | **Blocked** | F-024 |
| IOS-005 | Audio session behaviour (silent switch, interruptions, background) | Device | trigger | Correct | — | Medium | iOS | Manual | No | **Blocked** | F-024 |
| IOS-006 | StoreKit purchases/subscriptions in sandbox/TestFlight; restore | Apple account, products | each branch | Per UNIT/INT cases | — | Critical | iOS | E2E | No | **Blocked** | F-024, F-028 |
| IOS-007 | Privacy manifest / required-reason APIs / usage descriptions *(requirements to be verified online)* | Project | review | Complete | — | High | iOS | Manual | No | **Blocked** | F-024 |
| IOS-008 | Kids-category rules: parental gate, no third-party analytics/ads *(to be verified online)* | Account | review | Compliant | — | Critical | iOS | Manual | No | **Blocked** | F-009 |
| IOS-009 | Code signing, provisioning, TestFlight upload | Apple account | archive/upload | Build processed | — | High | iOS | Manual | No | **Blocked** | F-024 |
| IOS-010 | Lifecycle: background/resume mid-run, memory warnings | Device | cycle | Same as Android expectations | — | Medium | iOS | Manual | No | **Blocked** | LIFE-* |

## 17. Web compatibility tests (web build **not executed** in this audit)

| ID | Description | Preconditions | Execution steps | Expected result | Actual result | Priority | Platform | Type | Automation | Status | Evidence |
|---|---|---|---|---|---|---|---|---|---|---|---|
| WEB-001 | Release build served under `/lego-custom-character/` and under `/` | `flutter build web --release --base-href …` | serve both | Loads; assets resolve | — | High | Web | E2E | Yes | Not Run | `deploy-web.yml:76` |
| WEB-002 | Browser smoke: Chrome, Edge, Firefox, Safari (macOS), iOS Safari, Android Chrome | Browsers | play a run | Playable; no console errors | — | High | Web | E2E | Partial (Playwright) | Not Run | F-039 |
| WEB-003 | Mobile web landscape → rotate gate; portrait → game | Phone browsers | rotate | Gate behaves | — | Medium | Web | Manual | Partial | Not Run | `portrait_lock.dart`; existing unit tests cover the widget |
| WEB-004 | Audio starts after first gesture (autoplay policy) on each browser | Browsers | first tap | Music/SFX play | — | High | Web | Manual | Partial | Not Run | F-039 |
| WEB-005 | Refresh/deep-link on `/ranking/:id`, `/pre-run`, `/runner`, `/worlds?character=` | Browser | reload each | No error screen | `/ranking/*` throws on null `extra` [INSP] | Medium | Web | E2E | Yes | Not Run | F-006 |
| WEB-006 | PWA install: manifest icons, theme, splash | Chrome | install prompt | Icons present | `"icons": []` [INSP] | Low | Web | Manual | Yes | Not Run | F-008 |
| WEB-007 | Keyboard controls and focus | Desktop | keys | Per INPUT-001 | — | Medium | Web | Manual | Partial | Not Run | INPUT-001 |
| WEB-008 | Store is simulated on web and says so; no real charge path | Browser | open store | Disclosure visible; no billing calls | — | High | Web | Manual | Yes | Not Run | README note; `injection.dart` `kIsWeb` |
| WEB-009 | Service-worker/caching on update (new deploy replaces old) | Two deploys | reload | New version served | — | Low | Web | Manual | Partial | Not Run | F-039 |
| WEB-010 | Zoom/viewport behaviour | Mobile browser | pinch | Per A11Y-008 decision | — | Low | Web | Manual | Yes | Not Run | `web/index.html:17-18` |
| WEB-011 | Hive persistence across reloads; private mode/quota failures handled | Browsers | reload; private window | Data persists or graceful message | — | Medium | Web | Manual | Partial | Not Run | F-039, F-013 |

## 18. Lifecycle and interruption tests

| ID | Description | Preconditions | Execution steps | Expected result | Actual result | Priority | Platform | Type | Automation | Status | Evidence |
|---|---|---|---|---|---|---|---|---|---|---|---|
| LIFE-001 | Background during run → engine paused; resume continues; HUD time unchanged | Device | Home → return | Engine paused while hidden | Flame default pauses engine [INSP] | High | Android/iOS | Integration | Partial | Not Run | `flame_game.dart:321-345` |
| LIFE-002 | Music pauses when backgrounded and resumes only if it was playing | Device | Home → return | Silent in background | No audio lifecycle handling [INSP] | High | Android | Manual | Partial | Not Run | F-014 |
| LIFE-003 | Screen lock/unlock during run, continue offer, game over | Device | lock | Consistent state | — | Medium | Android/iOS | Manual | Partial | Not Run | F-014; STATE-010 |
| LIFE-004 | Incoming call / notification shade / system dialogs | Device | trigger | No stuck input/audio | — | Medium | Android/iOS | Manual | No | Not Run | ANDROID-010 |
| LIFE-005 | Rotation: native portrait lock; web landscape gate | Devices | rotate | Lock/gate works | — | Medium | Cross | Manual | Partial | Not Run | `portrait_lock.dart` |
| LIFE-006 | Kill app between purchase grant and `completePurchase`, relaunch | Android + mock/real purchase | kill at breakpoint | Purchase delivered once; no double gems | — | High | Android | Integration | Partial | Not Run | F-010 |
| LIFE-007 | Kill app during a Hive write / multi-step grant (gem redeem, bundle) | Test hook | kill | No partial paid state, or recoverable | — | High | Android | Integration | Partial | Not Run | F-011, F-017 |
| LIFE-008 | Low-memory kill while backgrounded; restore | Device | `adb shell am kill` | Clean start; data intact | — | Medium | Android | Manual | Partial | Not Run | Audit §5.3; F-013 |
| LIFE-009 | Window resize/split-screen (desktop/web/tablet) | Browser/tablet | resize | Layout adapts; game not broken | — | Low | Web/Android | Manual | Partial | Not Run | F-031 |
| LIFE-010 | Date/time/timezone change and DST: roulette, streak, VIP daily | Device | change settings | Rules hold (see UNIT-004…007, 014) | — | Medium | Cross | Manual | Partial | Not Run | F-003 |

## 19. Store publication validations (technical vs administrative/legal marked)

*Requirement currency is **[NV]** (offline) — each item must be re-checked against the official, current documentation at execution time.*

| ID | Description | Preconditions | Execution steps | Expected result | Actual result | Priority | Platform | Type | Automation | Status | Evidence |
|---|---|---|---|---|---|---|---|---|---|---|---|
| STORE-001 | Privacy policy published at a public URL (legal) | Final text | open URL | Reachable; matches behaviour | Draft only | Critical | Both | Manual | No | Not Run | F-026 |
| STORE-002 | Google **Data Safety** answers reconcile with IAP, local analytics, backup (legal/admin) | Final policy | review | Accurate | Draft "no data collected" proposal | Critical | Android | Manual | No | Not Run | F-026, F-023 |
| STORE-003 | **IARC** rating questionnaire completed (admin) | Console | complete | Rating issued | Proposal only | High | Android | Manual | No | Not Run | `FORMULARIOS-TIENDAS.md:50-71` |
| STORE-004 | Families/Kids programme requirements incl. parental gate strength and SDK compliance (legal) | Console/docs | review | Compliant | Gate weak [INSP] | Critical | Both | Manual | No | **Blocked** | F-009; offline |
| STORE-005 | Listing assets: ≥2 screenshots, 1024×500 feature graphic, 512² icon, descriptions ES/EN (admin/art) | Assets | upload | Accepted | Icon only | High | Android | Manual | No | Not Run | `CHECKLIST-PUBLICACION.md` §6; F-028 |
| STORE-006 | IAP products created with exact IDs (`bundle_starter`, `vip_monthly`, `vip_yearly`, `gems_small/medium/large`), prices, subscription group (admin/technical) | Console | create & test | Active; app finds them | Not created | Critical | Both | Manual | No | Not Run | `store_product.dart`; F-028 |
| STORE-007 | Subscription disclosures and cancel/manage messaging (legal) | Final UI | review | Present and clear | — | High | Both | Manual | No | Not Run | F-028; README IAP table |
| STORE-008 | Target API level / compile SDK meets **current** store rule (technical) | Online docs | compare 36 vs rule | Compliant | Not verifiable offline | High | Android | Static | Yes | **Blocked** | [NV] |
| STORE-009 | AAB size and device-support limits (technical) | Built AAB | Play Console | Within limits | — | Low | Android | Static | Yes | **Blocked** | F-028; needs a built AAB |
| STORE-010 | IP / trade-dress review and sign-off (legal) | Redesigned art | qualified review | Written sign-off | Repo lists as unresolved hard blocker | Critical | Both | Manual | No | Not Run | F-027 |
| STORE-011 | Developer accounts, tax/banking, support contact (admin) | — | complete | Ready | Not done | High | Both | Manual | No | Not Run | `CHECKLIST-PUBLICACION.md` §1 |
| STORE-012 | Testing-track requirements for new accounts and phased rollout (admin) | Console | review current rules | Understood/complied | — | Medium | Android | Manual | No | **Blocked** | [NV] offline |
| STORE-013 | Apple: App Store Connect record, privacy labels, age rating, review notes (admin/legal) | Apple account | complete | Ready | No iOS project | High | iOS | Manual | No | **Blocked** | F-024 |

## 20. Regression testing strategy

**Tiers**

| Tier | When | Contents | Budget |
|---|---|---|---|
| T1 — PR gate | every PR / push | `dart format --set-exit-if-changed`, `flutter analyze`, **all unit + widget tests**, secret scan, "no `BRIX_TESTMODE=true` in release scripts" (SEC-002) | fast (minutes) |
| T2 — merge/nightly | `main`, nightly | `integration_test` on an emulator with fake IAP/clock (INT-*), coverage ratchet, Android **debug** build, web build + Playwright smoke (WEB-001/002/005) | tens of minutes |
| T3 — pre-release | each release candidate | signed-AAB verification (SEC-012, ANDROID-001/002/003), device matrix (ANDROID-*, LIFE-*), licence-tester purchases (ANDROID-011), PERF baseline vs budgets, accessibility pass, store checklist (STORE-*) | manual + scripted |

**Rules**

1. **Failing test first.** Every confirmed defect (F-001…F-008) gets a regression test before the fix. Six findings are already pinned by executable probes (F-001, F-002, F-003, F-004, F-005 and F-010 — nine failing probe assertions in Audit Appendix A); promote them to `test/regression/…` after fixing, e.g.: `streak_regression_test.dart` (UNIT-004/005/006), `wallet_validation_test.dart` (UNIT-001/002/003), `iap_repository_test.dart` (UNIT-008…012), `run_end_race_test.dart` (STATE-007/008), `jump_count_test.dart` (GAME-012, INPUT-005).
2. **Determinism.** Seeded RNGs, injected clock, `AudioService.muteAll = true`, fake IAP — no real timers in assertions.
3. **Coverage ratchet, not a vanity target** (**F-033**): every `lib/` area has ≥ 1 loaded test; money path (`monetization/data`, wallet/entitlements repositories) ≥ 80 % lines; the global number may only go up.
4. **Golden tests for painters** (character preview, boss painters, obstacles) before any large-file split or painter optimisation (**F-035**, **F-038**).
5. **Formatting/analysis never regress** (**F-034**): one-time `dart format .`, then enforced in T1.
6. **Release-only guards:** signing fail-closed (F-025), test-mode inert (SEC-001/SEC-002), manifest diff review (SEC-011), version-code bump check.
7. **Vestigial-code cleanup** (**F-036**, `adsRemoved`/`removeAds`) is covered by analyzer + a UNIT test that the catalogue has no ad products.
8. **Defect → test traceability** is maintained by the "Tests" column of Audit §21.1; a finding is closed only when its tests are green.

## 21. Automation recommendations

| Tool | Use here | Why it fits this project |
|---|---|---|
| `flutter_test` + `mocktail` + `bloc_test` (already present) | Unit/widget tests, IAP adapter via mock `InAppPurchase`, BLoC transitions | Already in use; the probes show mocktail suffices for the plugin API |
| `integration_test` (SDK) | INT-* flows on emulator (fake store/clock), pause/resume, persistence | No extra dependency; runs on CI emulators |
| **Patrol** (or Maestro) | Native-level steps: background/foreground, permission/system dialogs, rotation, call interruption (LIFE-*) | Flutter `integration_test` cannot drive the OS; keep scope small |
| Play Billing licence testers (manual) | ANDROID-011/E2E-005 | The Play sheet cannot be automated reliably; use a scripted checklist |
| Flutter DevTools (profile mode) / Android Studio Profiler / `adb shell dumpsys gfxinfo` | PERF-* frame, memory, CPU | The only trustworthy source for the 16.7 ms / 8.3 ms budgets |
| Xcode Instruments | IOS-* perf | Needed once `ios/` exists |
| `matchesGoldenFile` goldens | Painters (character preview, bosses, obstacles) | The project is paint-heavy; protects refactors |
| Playwright | WEB-001/002/005/009: load, console errors, deep links, audio-after-gesture | Cheap cross-browser smoke for the web demo |
| Firebase Test Lab (optional) | Device matrix smoke (ANDROID-004/005/013) | Avoids buying devices; evaluate privacy/consent implications of uploading builds before use |
| `apkanalyzer`, `bundletool`, `jarsigner`/`apksigner` | SEC-011/012, PERF-012 | Verifies merged manifest, signature and size |
| `gitleaks` | SEC-009 | Secret scanning of history |
| OSV-Scanner (or equivalent advisory feed) | SEC-010 | Dependency advisories — requires network |
| lcov threshold tooling | Coverage ratchet (§20) | Prevents silent regression of the money-path coverage |

## 22. Prioritized testing backlog (do in this order)

| Rank | Tests | Why first | Effort |
|---|---|---|---|
| 1 | Promote the 9 executed probes to permanent regression tests **after** their fixes: UNIT-001/002/004/006/008/009, STATE-007, GAME-012, INPUT-005 | Already written; they pin the confirmed defects | S |
| 2 | IAP adapter suite: UNIT-010…013, WIDGET-001/002, INT-006/007 | Money path is currently untested (F-033) | M |
| 3 | Parental gate: WIDGET-003/004, SEC-007 | Children + real money (F-009) | S |
| 4 | Startup/persistence: UNIT-015/016, INT-001/002/003 | A storage fault bricks launch (F-013, F-020) | M |
| 5 | Router: WIDGET-021…024 | Cheap; fixes web refresh and debug exposure (F-006, F-018) | S |
| 6 | Page smoke tests: WIDGET-005/006/008…015/017/018 | 48 files never loaded | L (incremental) |
| 7 | Unblock Android: accept licences, create upload key → ANDROID-001/002/003, SEC-011/012, then ANDROID-004/011, LIFE-001/002 | First runtime evidence; release gating | M |
| 8 | Performance baseline: PERF-001/002/005/008 | No measurements exist | M |
| 9 | Accessibility: A11Y-001/002/009, WIDGET-017/020 | Kids product; cheap wins | M |
| 10 | Gameplay: GAME-010 (fairness simulation), GAME-014, COLL-005, STATE-001…006/008…011 | Core-loop confidence | M |
| 11 | Store/legal: STORE-001…006, 010, SEC-016 | Publication prerequisites | M–L (admin) |
| 12 | Web: WEB-001/002/004/005 | Demo quality | S–M |
| 13 | iOS: IOS-001…010 | Only when an iOS release is decided | L |

## 23. Test execution summary

### 23.1 Commands actually executed in this audit [CMD]

| Command | Result |
|---|---|
| `flutter analyze --no-pub` | **0 issues** |
| `dart format --output=none --set-exit-if-changed .` | **exit 1** — 67 of 149 files would change (nothing written) |
| `flutter test --coverage` (expanded and JSON reporters) | **184 passed, 0 failed, 0 skipped** across 26 files |
| Coverage analysis (lcov) | 76.1 % of lines in loaded files (5,742/7,544); 48 of 122 `lib/` files never loaded; analytics 0 % |
| Probe suite (scratch copy; Audit Appendix A) | **10 probes: 9 failed by design (defects confirmed), 1 passed (informational)** |

### 23.2 Existing automated tests (all passed) — executed counts

`boss_fight` 9 · `boss_render` 4 · `character_editor_bloc` 6 · `character_preview_render` 17 · `continue_cost` 7 · `continue_economy` 6 · `continue_flow` 4 · `continue_wallet` 2 · `game_loop` 9 · `hud_data` 4 · `localization` 13 · `mission_bloc` 4 · `mission_card` 3 · `music_track` 6 · `player_position` 7 · `portrait_orientation` 8 · `preset_characters` 5 · `ranking_bloc` 4 · `reward_pools` 9 · `roulette_button` 3 · `stub_store_repository` 12 · `wallet_bloc` 11 · `wallet_repository` 11 · `widget_test` 4 · `world_config` 9 · `world_music` 7 = **184**.

### 23.3 Matrix status totals (this file)

| Status | Count | Meaning |
|---|---:|---|
| **Passed** | **10** | Executed and passed: 9 existing-suite groupings (UNIT-022, UNIT-024…029, WIDGET-016, GAME-018 — each aggregates several of the 184 passing tests) + SEC-002 (tracked-file search) |
| **Failed** | **10** | Executed and failed by design (defect confirmed): UNIT-001, 002, 004, 006, 008, 009; GAME-012; STATE-007; INPUT-005 (all probe-backed) + INT-013 (static comparison of `pubspec.yaml` vs `pubspec.lock`) |
| **Blocked** | **24** | Prerequisite missing: Android licences/keystore/console (ANDROID-001/002/003/011/012/014, E2E-005, SEC-011), offline limits (SEC-010, STORE-004/008/012), **all 10 iOS** and STORE-009/013 |
| **Not Run** | **202** | Recommended validations not executed (out of the agreed depth or needs devices/people) |
| **Total** | **246** | |

Notes: (1) several defects are evidenced by one probe but mapped to tests at other levels (e.g. WIDGET-007, INT-005, E2E-010 ← PROBE-GAME-1; SEC-005 ← PROBE-IAP-1); those higher-level rows are **Not Run** — the defect is reproduced only at game/unit level. (2) "Passed" for the grouped existing-suite rows means the underlying existing tests passed in the 184-test run; they were not re-run individually. (3) **No** performance, device, browser, iOS, store-console or accessibility-tool test was executed.

By priority: Critical 24 · High 79 · Medium 99 · Low 44.

## 24. Outstanding validations

**Blocked — what unblocks them**

| Blocker | Unblocks | Action |
|---|---|---|
| Android licences not accepted; no `key.properties` | ANDROID-001/002/003/012, SEC-011/012 | `flutter doctor --android-licenses`; create upload keystore (R-01) |
| No Play Console products / licence testers | ANDROID-011, E2E-005, ANDROID-014 | Create products with exact IDs; add testers (R-23) |
| No internet in the audit | SEC-010, STORE-004/008/012 | Re-run online against official sources |
| No `ios/` project, no macOS/Xcode/Apple account | IOS-001…010, STORE-013 | R-24 |
| Console/legal artefacts missing | STORE-001…003, 005…007, 010, 011 | R-21…R-23 |

**Not Run — by group** (202 rows; all by design of the agreed audit depth): performance 13 · accessibility 10 · web 11 · lifecycle 10 · Android device 9 · E2E 9 · widget/page 25 · unit 16 · integration 12 · functional (FUNC) 23 · gameplay rules 17 · state transitions 10 · collision 6 · input 10 · security 13 · store 8.

**Items from the audit that remain NOT VERIFIED** (no test row can close them offline): `pub outdated` and advisory status of dependencies; current Google Play/Apple requirements (target API, Families/Kids, testing requirements, privacy manifests); legal adequacy (IP, COPPA); runtime behaviour on every platform; frame rate, memory, battery; Android merged manifest and R8 behaviour; contrast ratios; behaviour of the platform purchase sheet and billing-error emission in practice.



