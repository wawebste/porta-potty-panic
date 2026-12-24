# Porta Potty Panic (Love2D 11.x)

Drive a septic/water truck around the map and service the porta-potties before they overflow.

Run it: `love porta-potty-panic/` (or zip the folder contents into `porta-potty-panic.love`).

## Controls
| Action | Keys | Gamepad |
|---|---|---|
| Drive / brake+reverse | W/S or Up/Down | Triggers |
| Steer | A/D or Left/Right | Left stick |
| Handbrake (drift) | Space | B |
| Pump / dump (hold) | E or Left Shift | A |
| Horn / pause / restart / menu | H / P / R / Esc | |
| Chase camera on/off (on by default: stays behind the truck) / tilt-shift blur on-off | C / T | |

## How it plays
- Stop inside a potty's ring (under ~90 px/s) and hold **pump**: waste goes into your tank, water comes out of it.
- Tanks fill/empty, so you must return to a **depot** to dump, refill and repair.
- Potties may have an overflow timer (the ring shrinks). Ramming one at speed tips it over.
- Mud, ice, water, grass etc. change grip and speed. Hard hits damage the truck.
- Score = per-potty points + time bonus, minus penalties. Stars come from per-level thresholds.

## The look (pseudo-3D / tilt-shift)
Gameplay is still flat 2D; only the drawing is 3D-ish (`src/render3d.lua`):
the world is drawn top-down with buildings, trees, toilets and the truck extruded upward, depth-sorted,
warped through a perspective mesh, then run through a tilt-shift shader (sharp band around the truck,
blur toward the horizon/foreground) with saturation, haze and vignette for the miniature-diorama feel.
Tune it per level with a `view = {...}` table (perspective strength, tilt, object height, blur, colours, fog;
see `levels/level2.lua` for a sunset variant). Object heights come from an optional `height` field.
If you supply a top-down `truck.png`/`potty.png`, they are drawn as stacked layers to get volume.

## Project layout
```
main.lua / conf.lua        entry point
src/game.lua               state machine, save data (best scores)
src/states/                menu.lua, play.lua (rules + HUD), result.lua
src/truck.lua              driving model, collision, 3D truck model
src/render3d.lua           perspective warp, tilt-shift shader, box/cylinder primitives
src/camera.lua             follow / zoom / chase-rotation
src/level.lua              level data -> world (surface lookup, drawing)
src/levelkit.lua           helper constructors passed to level files
src/levelloader.lua        discovers levels/*.lua
src/surfaces.lua           surface types (grip/speed/etc.)
src/assets.lua             optional images/sounds/music with fallbacks
assets/manifest.lua        logical asset name -> file path
levels/                    level1.lua, level2.lua, _template.lua
```

## Custom levels
A level is a Lua file returning a table. Copy `levels/_template.lua` (every field is documented
there) to `levels/mine.lua` and it appears in the menu. Press **F5** in the menu to rescan.
You can also put levels in the game's **save folder** (press **F** in the menu to open it) under
`levels/`, so levels can be shared without editing the game files.

Ground is made of **zones** (rect, circle, or polyline "path" for roads/tracks) referencing named
surfaces; add your own surfaces in the level (`surfaces = {...}`). Optional hooks `onLoad`,
`onUpdate`, `onServiced` let a level script its own rules (bonus time, events, etc.).

## Custom assets
Everything is optional; missing files fall back to drawn placeholders / silence.
Edit `assets/manifest.lua` or drop files at the listed paths. Truck sprite faces right (+x), images
are scaled to the object's size, so any resolution works. A level can add or override assets with
its own `assets = {images=..., sounds=..., music=...}` table and reference new names via `sprite = "name"`.

## Ideas to extend
Rotated obstacles (collision is still axis-aligned), ground textures, pickups (nitro/water), traffic, a campaign file that chains levels,
a level editor that writes these same Lua tables.
