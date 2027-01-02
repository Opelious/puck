# PUCK POP! — Agent Project Guide

Godot 4.8 3D physics hockey game (`game/`, main scene `game/scenes/Main.tscn`) with a Node.js 22 WebSocket room-code relay (`server/`). Branches: `development` (default) -> `beta` -> `production`.

## Token-Efficiency Rules

1. **Never read large scripts end-to-end.** `MatchController.gd` (~3.6k lines), `PlayerController.gd` (~1.9k), `ArenaBuilder.gd` (~1.6k), `MatchHUD.gd` (~1.6k), `RefereeController.gd` (~1.6k), `SoundSynth.gd` (~1.4k), `GameConfig.gd` (~1.2k), `BotAI.gd` (~1.2k), and `MainMenu.gd` (~1.2k) are large. Search for function/symbol line numbers first (or use the section map below), then read only the targeted line range.
2. **Batch tool calls.** Run independent searches, reads, and edits in parallel in a single turn.
3. **Prefer headless verification over video/screenshots.** Verify gameplay, input, physics, and rules with `HeadlessVerify.gd` and relay changes with `npm test`. Only capture/inspect media when a visual/rendering bug genuinely requires it—use a couple of targeted frames or a short low-FPS clip, never large `.avi` recordings.
4. **Skip noise directories.** Never traverse `game/.godot/`, `game/exports/`, `server/node_modules/`, `*.uid`, `*.import`, or `*.avi`.
5. **Avoid growing monoliths.** For substantial new systems, add a focused script/node rather than appending more subsystems into `MatchController.gd` or `MatchHUD.gd`.

## Verification Commands

- **Godot headless suite:** `godot --headless --path game -s res://scripts/tests/HeadlessVerify.gd`
- **Relay server tests:** `npm --prefix server test`
- **Multiplayer E2E suite:** `node server/test/multiplayer_e2e.js`

## Autoload Singletons (`game/project.godot`)

- `GameConfig` (`game/scripts/autoload/GameConfig.gd`, ~1,248 lines) — match settings, tuning constants, bindings, user prefs.
- `XRManager` (`game/scripts/autoload/XRManager.gd`, ~386 lines) — OpenXR lifecycle & state.
- `SoundSynth` (`game/scripts/autoload/SoundSynth.gd`, ~1,400 lines) — procedural audio synth.
- `NetworkManager` (`game/scripts/autoload/NetworkManager.gd`, ~1,000 lines) — room codes, WebSocket relay client, host/peer sync.
- `VoiceChatManager` (`game/scripts/autoload/VoiceChatManager.gd`, ~600 lines) — proximity voice chat, mic capture, 2D/3D playback & live-play clarity.

## File Map

- **Entry / Scene:** `game/scenes/Main.tscn`, `game/scripts/Main.gd` (162 lines)
- **Core Match & Gameplay (`game/scripts/game/`):**
  - `MatchController.gd` (3,596 lines) — match orchestrator, state, lifecycle, roster spawn, networking, faceoff RPS, stats, VR rig (see index below)
  - `MatchOfficiatingController.gd` (1,011 lines) — infractions, AI ref sightlines, penalty box, manual penalty wheel, collusion/fairness, 1-ref/2-ref authority
  - `MatchStoppageController.gd` (825 lines) — stoppage setup markers, ref puck retrieval/dot placement, faceoff readiness/violations & dynamic slots
  - `MatchRefModeController.gd` (674 lines) — player ref mode input, manual whistle hold/select, faceoff drop, penalty/ref HUD sync
  - `MatchPracticeController.gd` (421 lines) — Free Skate / Practice drills, training lesson config, practice targets
  - `MatchSpectatorController.gd` (290 lines) — 5 spectator camera views, arena-bounded free-cam, input & HUD
  - `MatchIntroController.gd` (620 lines) — pre-match broadcast intro skate-outs, refs-first choreography & 60/40 skip vote
  - `MatchReplayController.gd` (180 lines) — instant goal replay ring-buffer & slow-mo broadcast playback
  - `VoiceCodec.gd` (192 lines) — 16 kHz mono IMA-ADPCM voice codec & binary framing
  - `PlayerController.gd` (1,920 lines) — skating, stops, checks, turbo, cameras, input
  - `ArenaBuilder.gd` (1,606 lines) — procedural rink, boards, glass, goals, bleachers, jumbotron
  - `RefereeController.gd` (1,582 lines) — referee skating, gestures, whistle, AI/player ref controller
  - `BotAI.gd` (1,180 lines) — skater & goalie bot decision-making
  - `StickController.gd` (727 lines) — stick dribbling, dangle mode, shot charging, poke checks
  - `TrainingManager.gd` (686 lines) & `TrainingCatalog.gd` (508 lines) — structured training lessons & progression
  - `VRRig.gd` (508 lines) — VR hands/tracking/rig
  - `PuckController.gd` (460 lines) — puck physics, shots, pass/possession tracking
  - `BubblyAvatar.gd` (459 lines) — bean skater visuals, eyes, animations
  - `PracticeTargets.gd` (263 lines) — free-skate shooting targets
- **UI (`game/scripts/ui/`):**
  - `MatchHUD.gd` (1,590 lines) — HUD coordinator, scoreboard, meters, callouts, kill feed, ref/faceoff/celebration state
  - `MatchHUDOverlays.gd` (827 lines) — intro, pause/live-session role switcher, settings, controls/help & postgame box score overlays
  - `MatchHUDWidgets.gd` (712 lines) — custom `Control` widgets (`AimReticle`, `TurboFireDial`, `ScreenIndicators`, `PenaltyWheel`, `AuthorityDeltaOverlay`)
  - `MainMenu.gd` (1,158 lines) — title screen, quick match/practice/ref entry
  - `TrainingGuideWindow.gd` (831 lines) — in-game training guide overlay
  - `LobbyUI.gd` (1,363 lines) — online/local room lobby, ready-up/countdown, collapsible cards & team/bot config
  - `CustomizationStudio.gd` (538 lines) & `AvatarPreviewStage.gd` (461 lines) — 3D Skater/Goalie/Ref customization studio & orbit preview
  - `SettingsPanel.gd` (683 lines), `VRSettingsPanel.gd` (533 lines), `UIStyle.gd` (77 lines)
- **Shaders & Tests:** `game/assets/shaders/glossy_ice.gdshader`, `bubbly_toon.gdshader`, `game/scripts/tests/HeadlessVerify.gd`, `game/scripts/tests/MultiplayerVerify.gd`
- **Relay Server (`server/`):** `server/index.js` (~21 KB), `server/test/relay.test.js`, `server/test/multiplayer_e2e.js`

## `MatchController.gd` Section Index (Approximate Lines)

- **L1–683:** Enums, tuning constants, sub-controller preloads, state vars, `_ready`, pause & `_input`
- **L684–1176:** `_physics_process`, arena ambience, `_step_match_flow`, puck-out-of-bounds & `_trigger_stoppage`
- **L1177–1852:** Roster spawn, `_start_faceoff`, goals/celebrations, rematch, glass shatter, body checks, call-for-pass
- **L1853–1908:** Practice/Training delegation wrappers (`MatchPracticeController`)
- **L1909–2340:** Network snapshots, relay message handling, live room/roster & role switching
- **L2341–2587:** HUD/jumbotron sync, screen indicators, local ref puck sight
- **L2588–2724:** Officiating delegation wrappers (`MatchOfficiatingController`)
- **L2725–2787:** Team pressure meter & turbo regen multipliers
- **L2788–2805:** Ref mode delegation wrappers (`MatchRefModeController`)
- **L2806–3121:** Faceoff RPS duel, bot archetypes/names, clock & mouse capture helpers
- **L3122–3242:** Match stats & `build_postgame_summary`
- **L3243–3473:** Replay, stoppage, intro & spectator delegation wrappers + skate trails
- **L3474–3596:** VR match rig setup & stepping
