-- Level 1: a small farm loop. Learn the controls, then try the muddy field.
local kit = ...

local obstacles = {
  kit.building(1400, 560, 220, 150),               -- farmhouse inside the loop
  kit.building(1500, 995, 260, 115, { 0.55, 0.28, 0.25 }), -- barn
}

-- Seeded tree scatter around the map edges (same trees every run)
local function tree(x, y, rng) return kit.tree(x, y, 22 + rng:random() * 12) end
kit.append(obstacles, kit.scatter(11, 18, 80, 80, 2240, 160, tree))     -- top strip
kit.append(obstacles, kit.scatter(12, 14, 80, 1400, 2240, 120, tree))   -- bottom strip
kit.append(obstacles, kit.scatter(13, 8, 80, 1000, 300, 340, tree))     -- bottom-left

return {
  name = "Dusty Acres",
  description = "A quiet farm road loop. Watch the mud pit in the middle.",
  order = 1,

  width = 2400, height = 1600,
  defaultSurface = "grass",
  timeLimit = 240,
  stars = { 500, 800, 1100 },

  spawn = { x = 480, y = 800, angle = 0 },

  zones = {   -- drawn in order; later zones sit on top
    kit.circle("water", 600, 1200, 150),                 -- pond
    kit.circle("mud", 1650, 800, 180),                   -- mud pit
    kit.path("dirt", 90, { 700, 800 }, { 700, 330 }),    -- farm track north
    kit.road(140, { 200, 800 }, { 1200, 800 }, { 1200, 400 }, { 2100, 400 },
                  { 2100, 1200 }, { 1200, 1200 }, { 1200, 800 }),
  },

  obstacles = obstacles,

  depots = {
    { x = 90, y = 690, w = 240, h = 220, name = "DEPOT" },
  },

  pottyDefaults = { waste = 25, water = 10, radius = 110 },
  pottys = {
    { x = 1100, y = 705, time = 110 },
    { x = 1500, y = 320, time = 120 },
    { x = 2190, y = 700, time = 140 },
    { x = 1700, y = 1290, time = 150 },
    { x = 1110, y = 1000, time = 130 },
    { x = 700, y = 300, time = 170, waste = 40 },        -- the big one up the dirt track
  },
}
