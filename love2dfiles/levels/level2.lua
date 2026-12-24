-- Level 2: festival grounds. Tight timers, an ice rink, and lots of crowds' worth of waste.
local kit = ...

local obstacles = {
  kit.building(900, 500, 500, 300, { 0.45, 0.35, 0.6 }),     -- main stage
  kit.building(2000, 1300, 600, 400, { 0.35, 0.5, 0.6 }),    -- second stage
}
for i = 0, 3 do                                              -- food stalls
  kit.append(obstacles, { kit.building(700 + i * 150, 1350, 100, 80, { 0.8, 0.5, 0.2 }) })
end
local function tree(x, y, rng) return kit.tree(x, y, 22 + rng:random() * 12) end
kit.append(obstacles, kit.scatter(21, 26, 40, 30, 3120, 140, tree))
kit.append(obstacles, kit.scatter(22, 26, 40, 2020, 3120, 140, tree))

return {
  name = "Festival Grounds",
  description = "Eight toilets, short fuses. Don't skate off the ice rink.",
  order = 2,

  width = 3200, height = 2200,
  timeLimit = 300,
  stars = { 600, 950, 1300 },
  truck = { maxSpeed = 600, wasteCap = 90 },
  view = { fogColor = { 0.98, 0.78, 0.62 }, saturation = 1.5, vignette = 0.6 },   -- sunset look

  spawn = { x = 560, y = 1100, angle = 0 },

  zones = {
    kit.rect("ice", 2000, 450, 700, 420),
    kit.circle("mud", 1000, 1650, 140),
    kit.road(140, { 300, 300 }, { 2900, 300 }, { 2900, 1900 }, { 300, 1900 }, { 300, 300 }),
    kit.road(140, { 300, 1100 }, { 2900, 1100 }),
    kit.road(140, { 1600, 300 }, { 1600, 1900 }),
  },

  obstacles = obstacles,

  depots = {
    { x = 140, y = 1000, w = 260, h = 200, name = "DEPOT" },
  },

  pottyDefaults = { waste = 25, water = 10 },
  pottys = {
    { x = 400,  y = 450,  time = 80 },
    { x = 2200, y = 385,  time = 90 },
    { x = 2990, y = 700,  time = 100 },
    { x = 2780, y = 1500, time = 110 },
    { x = 1700, y = 1560, time = 120 },
    { x = 1500, y = 700,  time = 95 },
    { x = 700,  y = 1000, time = 70 },
    { x = 480,  y = 1760, time = 130, waste = 35 },
  },
}
