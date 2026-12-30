# Changelog

**Psych Engine Resurrection** — fork of Psych Engine 1.0.4.

---

- `766d760` — NoteManager/JudgementSystem fixes, cleaned up menus, options, cutscenes, objects, shaders and Lua/HScript wrappers; removed temp `source.rar`.
- `2f1d84a` — Fixed LoadingState, Paths, Note, FunkinLua, ShaderFunctions and PlayState edge cases.
- `65fbca2` — Fixes across NoteSplash, LoadingState, Paths, PlayHUD, ShaderFunctions, ReflectionFunctions, FunkinLua, HScript, MemoryManager and CoolUtil.
- `f94a858` — Big stability pass on LoadingState, Paths, ShaderFunctions, NoteManager, Conductor, CoolUtil, Bar and Native; kept crash stack traces in `Project.xml`.
- `34f8a1a` — Fixed PlayState init order, Lua call cache, thread-safe mod index in Paths, and Character/Note/PlayHUD/NoteManager bugs.
- `654e9fd` — Removed temporary `audit.txt`.
- `b26058c` — Note shader batching, generational GC tuning, Paths mod file index, Lua/HScript/Reflection opts, FPSCounter and PlayHUD updates.
- `eaf0338` — Major editor overhaul (Stage, Character, Chart, NoteSplash; merged MenuCharacter into WeekEditor & DialogueCharacter into DialogueEditor), tiled hold textures, binary search BPM, menu & object QoL/opts.
- `37fe628` — Optimization pass on CameraEditorState, FreeplayState, LoadingState, MusicBeatState, FunkinLua, SongSync and PlayState subsystems.
- `4c00c18` — Optimization pass on Paths, NoteSplash, ReflectionFunctions, RGBPalette, PlayState and PlayHUD.
- `bb55f42` — Added Camera Editor (`CameraEditorState`), optimized ShaderFunctions and VideoSprite, updated PlayState/ChartingState/MasterEditorMenu.
- `0127fbb` — Memory & GC cleanup across core backend and PlayState subsystems, reworked FPSCounter, cleaned up StateScript and PsychFlxAnimate.
- `2dd9e89` — Updated PlayHUD score text and FPSCounter, disabled `texture_report` by default.
- `982b731` — Mod compatibility fixes (Paths, Song, ClientPrefs, NoteSplash) and `stableFlip` fixes in PsychFlxAnimate/CharacterEditorState.
- `ed158b5` — Fixed null access in LuaUtils `getVarInArray`/`setVarInArray` (`hide_girlfriend` crash), added `stableFlip` for Animate Atlas characters.
- `d87772b` — Updated V-Slice sustains in Note/Song, Chart Editor tweaks, updated Credits.
- `17f646b` — Fixed Character Editor crash, added VRAMMonitor & `LITE_BUILD` assets, Discord assets, converted GF to Animate Atlas, reworked LoadingState/MainMenuState, removed `source/unused`, `assets/exclude` and `assets/secrets`.
- `0dabdb3` — Bumped `gitVersion.txt` to `0.6`.
- `9cfbbe2` — MemoryManager, PsychCamera, ClientPrefs, Main and PlayState optimizations.
- `55cb6fc` — Added MemoryManager (RAM/VRAM opt & GC control), loop optimizations, Lua/HScript caching.
- `effd3d7` — Multi-strumline camera focus, per-line vocals & waveform in Chart Editor, AudioSync/SongSync and StateScript fixes.
- `e5f0cc2` — Fixes for JudgementSystem, NoteManager, PlayHUD, SongSync and StrumLine.
- `c86e595` — Split PlayState into NoteManager, JudgementSystem, PlayHUD, SongSync, CameraController and StrumLine; added multi-strumlines/extra characters, AudioSync and softcoded states/substates (`StateScript`).
- `19bb35e` — Initial commit (Psych Engine 1.0.4 base).