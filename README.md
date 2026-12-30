<!-- ![Psych Engine Resurrection](docs/img/logo.png) -->
# FNF: Psych Engine Resurrection
**Resurrection README** | [Original Psych Engine 1.0.4 README](README_PE.md) | [Changelog](CHANGELOG.md)

Fork of **Psych Engine 1.0.4** (`v0.6`).

Built to modernize the editors, add multi-strumline and scripted state support, cut RAM/VRAM usage, and fix C++ release crashes — without breaking existing 1.0.4 mods.

For everything inherited from base Psych Engine (vanilla weeks, Lua wiki, original credits), see the original README.

## What's New

### Camera Editor
Built-in timeline editor for charting camera movement without writing Lua by hand:
- Separate **Position**, **Zoom**, and **Angle** tracks with section markers and chart notes shown on the timeline.
- **Target modes:** Auto (follows chart sections), Actor focus (supports extra characters/strumlines), or custom X/Y coords.
- Live stage preview with character animations, camera gizmos, free-cam pan, and optional beat bop.
- Easing picker with curve preview, beat snapping (`1/1` to `1/16` or free), undo/redo, keyframe copy/paste, multi-vocal scrubbing, and Lua export.

### Reworked Editors
- **Chart Editor:** multi-strumline support (`Lines` tab), per-line vocals and waveforms, drag-to-resize sustains, hold `Q`/`E` sustain repeat, toggleable UI, and V-Slice sustain updates.
- **Stage Editor:** 50-step Undo/Redo, click-to-pick sprites, RMB drag, middle-click pan, `[`/`]` layer sorting, `Ctrl+D` duplicate, `1/2/3` character focus, `Ctrl+S` quick save.
- **Character Editor:** Undo/Redo for offsets/pos/camera, mouse drag for offsets & camera crosshair (`Alt+LMB` for character pos), Sparrow & Animate Atlas ghosts with `stableFlip`, frame stepping, `Ctrl+S` quick save.
- **Merged Editors:** Menu Character Editor is now a tab inside **Week Editor**, and Dialogue Character Editor is built into **Dialogue Editor** (both with undo/redo).
- **Note Splash Editor:** skin preset dropdown, RMB drag offsets with undo/redo, index ranges (`0-3`), `Ctrl+S` quick save.
- **Master Editor Menu:** `1–8` hotkeys, mouse/wheel navigation, and clickable mod switcher bar.

### Gameplay & Scripting
- **Multi-Strumlines & Extra Characters:** charts can define extra `strumLines` with their own characters, positions, scale, scroll speed, downscroll override, camera focus, and vocal tracks.
- **Softcoded States & Substates:** `StateScript`, `ScriptedState`, and `ScriptedSubState` support for scripting menus and custom states.
- **V-Slice Sustains & Atlas Fixes:** optional V-Slice sustain mode, tiled hold textures, `stableFlip` for Animate Atlas characters (base GF converted to Animate Atlas).
- **Modular PlayState:** split into `NoteManager`, `JudgementSystem`, `PlayHUD`, `SongSync`, `CameraController`, and `StrumLine`.

### Performance & Cleanup
- **MemoryManager & VRAMMonitor:** GPU-only textures with CPU-keep safety for icons/fonts/editors, VRAM tracking, and controlled GC during gameplay.
- **Rendering & Audio:** shader batching in `NoteManager.draw()`, binary search BPM lookup, pooled popups/letters, improved vocal/inst drift sync (`AudioSync`).
- **Faster Loading & Mod Paths:** thread-safe mod file index in `Paths` (avoids disk checks on vanilla assets) and async preloading with batched GPU uploads.
- **Lua / HScript:** faster Lua callbacks (fixed double arg conversion in `CallbackHandler`), per-instance shader caching, and C++ null/cast crash fixes.
- **Debug Overlay & Repo Cleanup:** reworked `FPSCounter` (press `F3` for extended stats), `-DLITE_BUILD` target, and removed dead `source/unused/`, `assets/exclude/`, and `assets/secrets/` clutter.

## Building

Same setup as Psych Engine 1.0.4 (`/docs/BUILDING.md`).

```bash
lime build windows -DofficialBuild
```

Lite build (smaller asset set):
```bash
lime build windows -DofficialBuild -DLITE_BUILD
```

Crash handler stack traces stay enabled in `-DofficialBuild`.

## Changelog

Commit-by-commit log is in [CHANGELOG.md](CHANGELOG.md).

## Credits

* **zokxy** — Psych Engine Resurrection
* **Shadow Mario & Psych Engine Team** — Original Psych Engine 1.0.4