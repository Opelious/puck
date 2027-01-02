# AI-Created & Procedural Placeholder Assets Manifest

This file tracks **every AI-created asset** (and AI-authored procedural placeholder asset) in **Puck Pop!** so artists, sound designers, and contributors can locate and replace them cleanly in the future.

## Naming & Directory Conventions
- **AI-generated art / media files** live in `res://assets/ai_generated/` and carry an `_ai` filename suffix (e.g., `puck_pop_logo_ai.png`).
- **Artist replacement drop-in paths** live in `res://assets/art/` (or `res://assets/training_videos/` for tutorial clips).
- **Automatic swap:** Code uses `GameConfig.load_swappable_texture(asset_id, artist_path, ai_fallback_path)`. As soon as an artist drops a replacement file at `artist_path`, the game automatically loads the artist asset and hides the `"AI ART"` provenance badge without requiring any code edits.
- **Machine-readable index:** See `res://assets/ai_assets.json` for the structured JSON version of this manifest.

---

## 1. AI-Generated Image & Media Assets

| Asset ID | Current AI File | Provenance | Used In | Artist Drop-In Replacement Path | Recommended Specs | Status |
| :--- | :--- | :--- | :--- | :--- | :--- | :--- |
| `main_menu_logo` | `res://assets/ai_generated/puck_pop_logo_ai.png` | AI Image Generator (Nano Banana) | `scripts/ui/MainMenu.gd` (`MainMenuTitleBanner` / `MenuLogoRect`) | `res://assets/art/puck_pop_logo.png` | Wide horizontal PNG (~`1344×590` or `1600×700`, aspect ~2.28:1), transparent or `#081525` dark navy background, centered `"PUCK POP!"` logo emblem | `ai_placeholder` |

---

## 2. Procedural / Code-Synthesized Placeholder Assets (AI-Authored Code)

These assets are currently generated procedurally at runtime rather than loaded from authored media files, and can also be swapped for artist-created assets in the future:

| Asset ID | Current Implementation | Provenance | Artist Replacement Path / Notes | Status |
| :--- | :--- | :--- | :--- | :--- |
| `training_demo_videos` | `scripts/ui/TrainingGuideWindow.gd` (`SkillDemoCanvas` 2D animated rink previews) | Procedural GDScript animation | Drop `.ogv` clips into `res://assets/training_videos/<lesson_id>.ogv` — auto-detected and played instead of the procedural canvas | `procedural_placeholder` |
| `sound_effects_synth` | `scripts/autoload/SoundSynth.gd` | Procedural PCM audio synthesis | Replace individual SFX cues (`skate`, `shot`, `whistle`, `crowd_cheer`, `glass_shatter`, etc.) with recorded `.wav`/`.ogg` samples under `res://assets/audio/` | `procedural_placeholder` |
| `procedural_3d_arena_and_characters` | `scripts/game/ArenaBuilder.gd`, `scripts/game/PlayerController.gd`, `scripts/game/RefereeController.gd`, `scripts/game/PuckController.gd` | Procedural Godot 3D primitives & shaders (`assets/shaders/bubbly_toon.gdshader`) | Swap primitive `MeshInstance3D` rigs with authored `.glb` / `.gltf` models under `res://assets/models/` | `procedural_placeholder` |

---

## How to Swap Out an AI Asset
1. Create the replacement asset matching the recommended specs above.
2. Save it at the **Artist Drop-In Replacement Path** (for example, `game/assets/art/puck_pop_logo.png`).
3. Launch the game — `GameConfig.load_swappable_texture()` automatically picks up the artist file and hides the `"AI ART"` badge.
4. Optionally delete the superseded file in `game/assets/ai_generated/` and update its `status` to `"replaced_by_artist"` in both `AI_ASSETS_MANIFEST.md` and `ai_assets.json`.
