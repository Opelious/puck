# PUCK POP! 🏒✨

A colourful, bubbly **Godot 4** first-person physics hockey game built with a playful friendslop aesthetic — **simple to pick up, hard to master** — featuring online room-code multiplayer (with or against friends) and smart physics-driven AI bots.

## Features

- **Colourful & Bubbly Toy-Arena Vibe**: Glossy custom-shader ice, smooth rounded capsule boards (rim the puck smoothly around the corners!), pastel bleachers with cheering bobbing bean spectators, giant center-ice jumbotron, drifting sky clouds, confetti goal blasts, and bubbly Fresnel-lit bean skaters with puck-tracking eyes and squash-and-stretch animations.
- **Simple to Pick Up, Hard to Master Mechanics**:
  - **Soft-cradle stick dribbling** so anyone can carry the puck right away, combined with **Right-Click Free-Stick Dangle Mode** for slick toe-drags and dekes.
  - **Charged Wristshots & Slapshots** (`LMB` hold & release) with **Blade Loft Control** (`Q`/`E` or Mouse Wheel) from flat lasers to top-shelf roof snipes and saucer passes.
  - **Golden One-Timers**: Time a shot off a fast incoming pass or rebound for bonus speed, golden sparks, and a big callout!
  - **Skating Momentum & Hockey Stops** (`C`): Spray snow and get a snappy edge-pop boost exiting a stop.
  - **2-Pip Skate Dash & Bouncy Body Checks** (`Shift`): Burst into open ice or bonk rivals off the puck with cartoon knockback!
  - **Quick Poke Check** (`F`), **Skate Hop** (`Space`), **Call Bot Pass** (`R`), and **1st/3rd-Person Camera Toggle** (`V`).
- **Play Solo, Co-op, or Vs Friends**:
  - **Online Rooms with 4-Letter Codes**: Connected out-of-the-box to the live Google Cloud Run WebSocket relay (`wss://puck-hockey-relay.cloud.run/ws`, status page at https://puck-hockey-relay.cloud.run) — host a room, share your 4-letter code, pick teams (`Blue Berries` vs `Peach Pops` or Spectate), add/remove skater bots & goalie bots, and play!
  - **Smart Role-Based AI Bots**: Goalie bots track angles across the crease and clear rebounds; Striker & Support bots chase, defend, shoot, and pass to you when you press `R`!
  - **Free Skate Practice** & **Quick Match (2v2 + Goalies)** right from the main menu.

## Controls

| Input | Action |
|---|---|
| `W A S D` | Skate & carve on ice |
| `Mouse` | First-person look & natural stick follow |
| `Left Click` (Hold / Release) | Charge & fire Wristshot / Slapshot (+ Golden One-Timers!) |
| `Right Click` (Hold) | **Free-Stick Dangle Mode** (sweep blade directly with mouse) |
| `Q` / `E` or `Mouse Wheel` | Adjust **Blade Loft** (Flat Laser ↔ Saucer ↔ Top Shelf) |
| `Shift` | **Skate Dash / Bouncy Body Check** (2 regenerating pips) |
| `Space` | Skate Hop |
| `C` | **Hockey Stop** (snow spray + exit edge-boost) |
| `F` | Quick **Poke Check** |
| `R` | Call for a pass from AI teammates |
| `V` | Toggle First-Person / Third-Person camera |
| `Esc` | Pause menu & Mouse Sensitivity |

## Running the Game (Godot 4)

1. Open [Godot 4](https://godotengine.org/) (4.4+ recommended; tested with Godot 4.8).
2. Import **`game/project.godot`**.
3. Press **F5** to play!

To play online with friends, click **HOST ONLINE ROOM (GET CODE)** and share the 4-letter code — your friends enter that code under **JOIN ROOM** and jump right into your lobby.

## Branching & Release Pipeline

This repository uses a three-branch release flow:

- **`development`** *(default branch)* — Active development and feature PRs. CI runs relay tests and Godot 4 headless verification on every push and PR.
- **`beta`** — Staging / playtest channel. Pushing or merging a promotion PR into `beta` runs full CI verification and publishes a **GitHub Pre-Release** with packaged game & relay bundles (and optionally deploys `puck-pop-relay-beta` to Cloud Run when GCP WIF secrets are set).
- **`production`** — Stable releases. Pushing or merging from `beta` into `production` (or pushing a `v*` tag) runs full CI verification and publishes a **Production GitHub Release** (and optionally deploys `puck-pop-relay` to Cloud Run).

Use the **Promote Release Branch** GitHub Actions workflow (`.github/workflows/promote.yml`) anytime to automatically open a `development -> beta` or `beta -> production` promotion PR with a generated commit changelog.

## Project Structure

- `game/` — Godot 4 3D game project (`project.godot`, shaders, arena, physics, bot AI, procedural audio synth, UI, and headless test suite).
- `server/` — Lightweight Node.js 22 WebSocket room-code relay server deployed on Google Cloud Run (`puck-pop-relay`).
- `.github/workflows/` — Automated CI (`ci.yml`), release bundling/CD (`release.yml`), and branch promotion PR helper (`promote.yml`).
- `.agents/environment.json` — Automated cloud/collaborator environment setup (Godot 4.8 + Node.js server deps).

## Local Relay Server & Automated Tests

```bash
# Run relay server unit/integration tests
cd server
npm install
npm test

# Optional: run relay server locally on ws://127.0.0.1:8080/ws
npm start

# Run Godot 4 headless game verification (menus, bots, slapshot physics, goal trigger)
godot --headless --path game -s res://scripts/tests/HeadlessVerify.gd
```
