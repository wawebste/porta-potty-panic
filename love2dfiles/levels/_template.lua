-- LEVEL TEMPLATE  (files starting with "_" are not listed in the menu)
-- Copy this to levels/mylevel.lua  (or into the save-folder's levels/ directory
-- -- press F in the menu to open it) and edit. A level is just a Lua file that
-- returns a table. `kit` gives you optional shortcuts for building the tables.
local kit = ...

return {
  ---------------------------------------------------------------- meta
  name = "My Level",
  description = "Shown under the name in the menu.",
  order = 100,                 -- menu sort order (lower first)

  ---------------------------------------------------------------- world
  width = 2400, height = 1600,        -- world size in pixels
  defaultSurface = "grass",           -- what's under everything not covered by a zone
  spawn = { x = 300, y = 800, angle = 0 },   -- angle in radians, 0 = facing right
  timeLimit = 180,                    -- seconds for the whole level
  stars = { 400, 800, 1200 },         -- score needed for 1 / 2 / 3 stars
  damage = true,                      -- set false for a no-crash-damage level

  scoring = {                         -- all optional (these are the defaults)
    serviced = 100,                   -- points per potty
    timeBonus = 100,                  -- extra, scaled by how much of the potty's timer was left
    perSecond = 2,                    -- bonus per second left when you finish everything
    overflow = 50,                    -- penalty when a potty overflows
    tipped = 100,                     -- penalty for ramming a potty over
  },

  ---------------------------------------------------------------- truck tuning
  -- Any key from Truck.defaults in src/truck.lua:
  -- maxSpeed = 560, accel = 420, grip = 5.0, wasteCap = 100, waterCap = 60, pumpRate = 22
  truck = {},

  ---------------------------------------------------------------- look (pseudo-3D / tilt-shift)
  -- Any key from R3.defaults in src/render3d.lua, all optional:
  view = {
    -- topScale = 0.50,      -- perspective strength (lower = stronger)
    -- tilt = 0.58,          -- camera height: lower = lower camera, longer view ahead (0.4 .. 0.9)
    -- anchor = 0.80,        -- truck position on screen (higher = lower on screen, more road ahead)
    -- heightBoost = 1.45,   -- how tall objects look (or set a fixed heightScale = 2.0)
    -- blur = 2.6, focusWidth = 0.16, falloff = 0.42,   -- tilt-shift
    -- saturation = 1.35, contrast = 1.08, vignette = 0.45,
    -- fogColor = { 0.74, 0.84, 0.95 }, fogAmount = 0.55,
  },

  ---------------------------------------------------------------- surfaces
  -- Add or override surface types. Fields: color, grip, speed, accel, drag, dust, splash
  surfaces = {
    -- oil = { color = { 0.1, 0.1, 0.12 }, grip = 0.2, speed = 0.9, accel = 0.6, drag = 0.3 },
  },

  ---------------------------------------------------------------- zones (ground)
  -- Drawn in order, later ones on top. Shapes:
  --   { shape="rect",   surface="mud",  x=, y=, w=, h= }
  --   { shape="circle", surface="water", x=, y=, r= }
  --   { shape="path",   surface="asphalt", width=140, points={{x,y},{x,y},...} }  -- roads/tracks
  zones = {
    kit.road(140, { 300, 800 }, { 2000, 800 }),
  },

  ---------------------------------------------------------------- obstacles (solid)
  -- { shape="rect",   x=, y=, w=, h=, sprite="building", color={r,g,b} }
  -- { shape="circle", x=, y=, r=,     sprite="tree",     color={r,g,b} }
  -- `sprite` is an asset-manifest name; `color` is the placeholder look. Add rot=, spriteScale=.
  -- height = 85 sets how tall it looks (defaults: buildings 85, walls 28, trees 80, rocks 24).
  -- solid = false makes it decoration drawn above the truck.
  obstacles = {
    kit.tree(1000, 600),
    kit.building(1200, 400, 200, 140),
  },

  -- props: decoration drawn UNDER the truck, never solid (same fields as obstacles)
  props = {},

  ---------------------------------------------------------------- depots
  -- Stop inside and hold E: dumps waste, refills water, repairs the truck.
  -- Each depot gets a solid water tower; use tower = false to remove it or tower = {x=,y=,r=} to move it.
  depots = {
    { x = 150, y = 700, w = 220, h = 200, name = "DEPOT" },
  },

  ---------------------------------------------------------------- porta-potties
  pottyDefaults = { waste = 25, water = 10, radius = 110 },
  pottys = {
    -- x, y            position
    -- time            seconds until it overflows (omit for no timer)
    -- waste / water   units to pump out of it / deliver to it
    -- radius          how close you must stop;  rot = rotation;  sprite = manifest name
    { x = 900, y = 720, time = 90 },
    { x = 1500, y = 880, time = 120, waste = 40 },
  },

  ---------------------------------------------------------------- assets (optional)
  -- Per-level additions/overrides of assets/manifest.lua:
  assets = {
    -- images = { building = "assets/images/my_building.png", statue = "assets/images/statue.png" },
    -- sounds = { horn = "assets/sounds/clown_horn.ogg" },
    -- music  = { level = "assets/music/my_track.ogg" },
  },
  -- music = "level",             -- which `music` entry to play (default "game")

  ---------------------------------------------------------------- scripting hooks (optional)
  -- `play` is the gameplay state (play.truck, play.score, play.time, play.message(...), ...)
  -- onLoad    = function(level, play) end,
  -- onUpdate  = function(level, dt, play) end,
  -- onServiced = function(level, potty, play) play.time = play.time + 10 end,
}
