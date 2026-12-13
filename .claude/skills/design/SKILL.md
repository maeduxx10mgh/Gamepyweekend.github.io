---
name: design
description: Art review of the Pyweekend game (cinematics, sprites, UI, tiles, music/sound) against the competition rules and the game's own palette. Used by the godot-checker agent in "design" mode, in parallel with designer-cinematic.
---

# Design review (Pyweekend)

Goal: check that the **art** of the game (cinematics, sprites, UI, tiles, music and sound) is consistent with the game's colors and meets the competition rules. This is a review of what can be **measured**; taste ("is it pretty") is for the user.

## Competition parameters to evaluate against
1. **Web export, Thread Support disabled** (Godot Web format): no `Thread`/`WorkerThreadPool`, no video files, Compatibility-renderer friendly (no Forward+-only effects, no heavy shaders/particles).
2. **Final weight 40-60 MB** (whole web build): list each art/audio file by size; flag oversized ones. Remember the engine `.wasm` is already tens of MB, and this game's own content is small. Never recommend padding.
3. **Played on desktop Chrome/Edge**: keyboard/mouse; skippable cinematics; audio starts only after a user click (browser rule); readable at any window size.
4. **Lore**: story content comes from `Concepto de Lore 1.pdf` / `Pyweekend_scripts_explained.txt`; flag content that contradicts them, don't invent any.

## The game's palette (source of truth = the real art)
- Extract the real palette from the PNGs in `assets/sprites/` and `assets/tiles/` (Python PIL if available, otherwise `sips`/Godot `Image` in a `--script`); list the dominant colors.
- Known from the code: background `Color(0.05, 0.04, 0.05)`; devil/boss gray `(0.6, 0.6, 0.6)`, red `(0.9, 0.15, 0.1)`, blue `(0.15, 0.4, 0.95)`; fire orange `(1.0, 0.45, 0.1)`; wood `(0.45, 0.28, 0.12)`.
- Compare each cinematic/UI scene: every `Color(...)`, `modulate`, `self_modulate`, `ColorRect`, theme colors and `StyleBox`. A color is OK if it is in the palette (small tolerance) or a plain black/white fade; otherwise report `file:line - color - closest palette color`.
- Characters must be the existing sprites (poncho, red/blue/green devils, boss). Flag any other character art or tint that changes a character's identity colors.

## Checklist
**Cinematics** (`scenes/cinematics/`, `scripts/cinematics/`): uses palette, font `pixelcraft.ttf`, nearest filter; skippable; emits `finished`; restores `controls_enabled`; no video, no threads; no per-frame lookups in `_process`; length (intro <= 30 s, others <= 15 s); size added; sets a `GameState` flag so it doesn't replay after loading.
**Sprites/tiles/UI**: 128x128 sprites and 32px tile grid respected; pixel art not blurred (filter Nearest); button states (normal/hover/pressed/disabled) all exist for each `btn_*`; images much bigger than shown; `.import` compression suitable for Web (Lossless for pixel art).
**Music/sound**: formats (Ogg Vorbis preferred; WAV only for very short effects), size, loop settings, bus volume sanity, no autoplay before first click; if the project has no audio files, say "no audio yet" (it is not an error).
**Text/UI**: font used is the project font; text contrast against its background (flag very low contrast); text fits its box at the project's base resolution.

## Output
Write the findings to `/Users/matiasortiz/Desktop/pyweekend_team/Pyweekend_game/.claude/design-review.md` (shared handoff file, see the agents) using this format, newest review first:

```
## Design review <date time>
Palette found: <colors>
| # | Area | File:line | Finding | Rule | Owner | Status |
```
`Owner` = `designer-cinematic` for cinematics (it applies the fix), `designer-sounds` for audio files, music and sound hooks, `godot-checker` for everything else. `Status` = open / fixed / needs user.
