-- A Level is built from a plain Lua data file (see levels/_template.lua).
-- This module normalises that data, answers "what surface is under the truck?",
-- and knows how to draw the world.
local U = require("src.util")
local Surfaces = require("src.surfaces")
local Assets = require("src.assets")
local kit = require("src.levelkit")
local R3 = require("src.render3d")

local Level = {}
Level.__index = Level

local function buildDashes(points)
  local out = {}
  for i = 1, #points - 1 do
    local ax, ay, bx, by = points[i][1], points[i][2], points[i + 1][1], points[i + 1][2]
    local len = U.dist(ax, ay, bx, by)
    if len > 0 then
      local dx, dy = (bx - ax) / len, (by - ay) / len
      local pos = 0
      while pos < len do
        local e = math.min(pos + 30, len)
        out[#out + 1] = { ax + dx * pos, ay + dy * pos, ax + dx * e, ay + dy * e }
        pos = pos + 60
      end
    end
  end
  return out
end

function Level.new(d, path)
  local self = setmetatable({}, Level)
  self.raw, self.path = d, path
  self.name = d.name or path
  self.description = d.description or ""
  self.width, self.height = d.width or 2400, d.height or 1600
  self.spawn = d.spawn or { x = 200, y = 200, angle = 0 }
  self.timeLimit = d.timeLimit or 180
  self.defaultSurface = d.defaultSurface or "grass"
  self.surfaces = U.merge(Surfaces, d.surfaces)
  self.zones = d.zones or {}
  self.obstacles = d.obstacles or {}
  self.props = d.props or {}
  self.depots = d.depots or {}
  self.truckOverrides = d.truck
  self.stars = d.stars or { 400, 800, 1200 }
  self.scoring = U.merge({ serviced = 100, timeBonus = 100, perSecond = 2, overflow = 50, tipped = 100 }, d.scoring)
  self.damage = d.damage ~= false
  self.assets, self.music = d.assets, d.music
  self.view = d.view
  self.hooks = { onLoad = d.onLoad, onUpdate = d.onUpdate, onServiced = d.onServiced }

  for _, z in ipairs(self.zones) do
    z.shape = z.shape or "rect"
    if z.shape == "path" then
      assert(z.points and #z.points >= 2, "path zones need at least 2 points")
      z._flat = {}
      for _, p in ipairs(z.points) do
        z._flat[#z._flat + 1] = p[1]
        z._flat[#z._flat + 1] = p[2]
      end
      if z.surface == "asphalt" and z.markings ~= false then z._dashes = buildDashes(z.points) end
    end
  end
  for _, o in ipairs(self.obstacles) do o.shape = o.shape or "rect" end
  for _, o in ipairs(self.props) do o.shape = o.shape or "rect" end

  -- Potties: `pottyDefaults` apply to all, per-potty fields override.
  self.pottys = {}
  for i, p in ipairs(d.pottys or {}) do
    local q = U.merge(d.pottyDefaults, p)
    local waste, water = q.waste or 25, q.water or 10
    self.pottys[i] = {
      id = i, x = q.x, y = q.y, rot = q.rot or 0, sprite = q.sprite or "potty",
      radius = q.radius or 110,
      waste = waste, wasteLeft = waste, water = water, waterLeft = water,
      time = q.time, timer = q.time,   -- nil = no overflow timer
      state = "waiting",               -- waiting | serviced | overflow | tipped
    }
  end

  -- Everything the truck can bump into
  self.solids = {}
  for _, o in ipairs(self.obstacles) do
    if o.solid ~= false then self.solids[#self.solids + 1] = o end
  end
  for _, p in ipairs(self.pottys) do
    p.solid = { shape = "circle", x = p.x, y = p.y, r = 20, potty = p }
    self.solids[#self.solids + 1] = p.solid
  end
  -- Each depot gets a water tower (solid). `tower = false` disables it, `tower = {x=,y=,r=}` moves it.
  for _, d in ipairs(self.depots) do
    if d.tower ~= false then
      local t = type(d.tower) == "table" and d.tower or { x = d.x + 40, y = d.y + 40 }
      d._tower = { x = t.x, y = t.y, r = t.r or 26 }
      self.solids[#self.solids + 1] = { shape = "circle", x = d._tower.x, y = d._tower.y, r = d._tower.r }
    end
  end
  return self
end

function Level.load(path)
  local chunk, err = love.filesystem.load(path)
  if not chunk then return nil, err end
  local ok, data = pcall(chunk, kit)
  if not ok then return nil, data end
  if type(data) ~= "table" then return nil, path .. " must return a table" end
  local ok2, level = pcall(Level.new, data, path)
  if not ok2 then return nil, level end
  return level
end

---------------------------------------------------------------------------
-- Surface lookup
---------------------------------------------------------------------------
local function inZone(z, x, y)
  if z.shape == "circle" then
    local dx, dy = x - z.x, y - z.y
    return dx * dx + dy * dy <= z.r * z.r
  elseif z.shape == "path" then
    local half, pts = z.width / 2, z.points
    for i = 1, #pts - 1 do
      if U.pointSegDist(x, y, pts[i][1], pts[i][2], pts[i + 1][1], pts[i + 1][2]) <= half then return true end
    end
    return false
  end
  return x >= z.x and x <= z.x + z.w and y >= z.y and y <= z.y + z.h
end

-- Later zones are drawn on top, so they also win here.
function Level:surfaceAt(x, y)
  for i = #self.zones, 1, -1 do
    local z = self.zones[i]
    local s = self.surfaces[z.surface]
    if s and inZone(z, x, y) then return s, z.surface end
  end
  return self.surfaces[self.defaultSurface] or self.surfaces.grass, self.defaultSurface
end

---------------------------------------------------------------------------
-- Drawing
---------------------------------------------------------------------------
local function shade(c, k) return { c[1] * k, c[2] * k, c[3] * k, c[4] or 1 } end

local function drawObject(o, simple)
  local c = o.color or { 0.5, 0.5, 0.5 }
  if o.shape == "circle" then
    local size = o.r * 2 * (o.spriteScale or 1)
    if not simple and Assets.drawSprite(o.sprite, o.x, o.y, o.rot or 0, size, size) then return end
    love.graphics.setColor(0, 0, 0, 0.2)
    love.graphics.circle("fill", o.x + 5, o.y + 7, o.r * 1.1, 24)
    love.graphics.setColor(shade(c, 0.7))
    love.graphics.circle("fill", o.x, o.y, o.r * 1.1, 24)
    love.graphics.setColor(c)
    love.graphics.circle("fill", o.x - o.r * 0.1, o.y - o.r * 0.1, o.r * 0.8, 24)
  else
    if not simple and Assets.drawSprite(o.sprite, o.x + o.w / 2, o.y + o.h / 2, o.rot or 0, o.w, o.h) then return end
    love.graphics.setColor(0, 0, 0, 0.2)
    love.graphics.rectangle("fill", o.x + 6, o.y + 8, o.w, o.h)
    love.graphics.setColor(shade(c, 0.7))
    love.graphics.rectangle("fill", o.x, o.y, o.w, o.h)
    local inset = math.min(8, o.w / 4, o.h / 4)
    love.graphics.setColor(c)
    love.graphics.rectangle("fill", o.x + inset, o.y + inset, o.w - inset * 2, o.h - inset * 2)
  end
end

-- `simple` = flat colours only (used by the minimap)
function Level:drawGround(simple)
  local bg = (self.surfaces[self.defaultSurface] or self.surfaces.grass).color
  love.graphics.setColor(bg)
  love.graphics.rectangle("fill", 0, 0, self.width, self.height)
  love.graphics.setLineStyle("smooth")
  love.graphics.setLineJoin("bevel")
  for _, z in ipairs(self.zones) do
    local s = self.surfaces[z.surface]
    love.graphics.setColor(z.color or (s and s.color) or { 1, 0, 1 })
    if z.shape == "circle" then
      love.graphics.circle("fill", z.x, z.y, z.r, 48)
    elseif z.shape == "path" then
      love.graphics.setLineWidth(z.width)
      love.graphics.line(z._flat)
      for _, p in ipairs(z.points) do love.graphics.circle("fill", p[1], p[2], z.width / 2, 24) end
    else
      love.graphics.rectangle("fill", z.x, z.y, z.w, z.h)
    end
  end
  if simple then return end
  love.graphics.setColor(1, 1, 1, 0.5)
  love.graphics.setLineWidth(3)
  for _, z in ipairs(self.zones) do
    if z._dashes then
      for _, d in ipairs(z._dashes) do love.graphics.line(d[1], d[2], d[3], d[4]) end
    end
  end
  love.graphics.setColor(0, 0, 0, 0.5)
  love.graphics.setLineWidth(8)
  love.graphics.rectangle("line", 0, 0, self.width, self.height)
end

function Level:drawDepots(simple)
  for _, d in ipairs(self.depots) do
    if simple then
      love.graphics.setColor(1, 0.85, 0.2, 0.95)
      love.graphics.rectangle("fill", d.x, d.y, d.w, d.h)
    elseif not Assets.drawSprite("depot", d.x + d.w / 2, d.y + d.h / 2, 0, d.w, d.h) then
      love.graphics.setColor(0.28, 0.30, 0.36, 0.95)
      love.graphics.rectangle("fill", d.x, d.y, d.w, d.h, 10, 10)
      love.graphics.setColor(0.95, 0.8, 0.1)
      love.graphics.setLineWidth(6)
      love.graphics.rectangle("line", d.x, d.y, d.w, d.h, 10, 10)
      love.graphics.print(d.name or "DEPOT", d.x + 14, d.y + 12, 0, 1.4, 1.4)
      love.graphics.setColor(1, 1, 1, 0.6)
      love.graphics.print("dump + refill + repair", d.x + 14, d.y + d.h - 26)
    end
  end
end

function Level:drawProps() for _, o in ipairs(self.props) do drawObject(o) end end
function Level:drawObstacles(simple) for _, o in ipairs(self.obstacles) do drawObject(o, simple) end end

-- Flat markers on the ground: service rings, timers, puddles.
function Level:drawPottyRings()
  local t = love.timer.getTime()
  for _, p in ipairs(self.pottys) do
    if p.state == "waiting" then
      local ratio = p.timer and (p.timer / p.time) or 1
      local r, g, b = U.urgency(ratio)
      love.graphics.setColor(r, g, b, 0.10 + 0.06 * math.sin(t * 3))
      love.graphics.circle("fill", p.x, p.y, p.radius)
      love.graphics.setColor(r, g, b, 0.7)
      love.graphics.setLineWidth(3)
      love.graphics.circle("line", p.x, p.y, p.radius)
      if p.timer then
        love.graphics.setLineWidth(6)
        love.graphics.arc("line", "open", p.x, p.y, p.radius + 10, -math.pi / 2,
          -math.pi / 2 + math.pi * 2 * math.max(0.001, ratio))
      end
      local total = p.waste + p.water
      local prog = total > 0 and (1 - (p.wasteLeft + p.waterLeft) / total) or 0
      if prog > 0.001 then
        love.graphics.setColor(0.3, 1, 0.4, 0.9)
        love.graphics.setLineWidth(6)
        love.graphics.arc("line", "open", p.x, p.y, p.radius - 12, -math.pi / 2, -math.pi / 2 + math.pi * 2 * prog)
      end
    elseif p.state == "overflow" or p.state == "tipped" then
      love.graphics.setColor(0.35, 0.40, 0.10, 0.8)
      love.graphics.circle("fill", p.x, p.y, 40)
    end
  end
end

---------------------------------------------------------------------------
-- Pseudo-3D objects. Each draw function is queued and depth-sorted by the
-- play state together with the truck (see Level:collectDrawables).
---------------------------------------------------------------------------
-- Raised base under the whole map: gives the "diorama on a table" look.
function Level:drawSlab()
  R3.box(self.width / 2, self.height / 2, 0, self.width, self.height, -R3.cfg.slab, 0, nil, { 0.30, 0.21, 0.14 })
end

local function drawBuilding(o)
  local c = o.color or { 0.6, 0.4, 0.35 }
  local h = o.height or ((o.sprite == "wall") and 28 or 85)
  local cx, cy = o.x + o.w / 2, o.y + o.h / 2
  R3.shadow(cx, cy, 0, o.w, o.h, h)
  R3.box(cx, cy, 0, o.w, o.h, 0, h, shade(c, 1.12), o.wallColor or shade(c, 0.9))
  local dx, dy = R3.lift(h)
  if Assets.drawSprite(o.sprite, cx + dx, cy + dy, o.rot or 0, o.w, o.h) then return end
  local ins = math.min(10, o.w / 4, o.h / 4)
  love.graphics.setColor(shade(c, 1.28))
  love.graphics.rectangle("fill", o.x + ins + dx, o.y + ins + dy, o.w - 2 * ins, o.h - 2 * ins)
end

local function drawTree(o)
  local c = o.color or { 0.15, 0.42, 0.18 }
  local h = o.height or 80
  R3.shadowCircle(o.x, o.y, o.r * 1.15, h)
  R3.frustum(o.x, o.y, o.r * 0.28, o.r * 0.24, 0, h * 0.55, { 0.45, 0.30, 0.18 }, { 0.40, 0.27, 0.16 })
  local size = o.r * 2 * (o.spriteScale or 1.2)
  local dx, dy = R3.lift(h * 0.8)
  if Assets.drawSprite(o.sprite, o.x + dx, o.y + dy, o.rot or 0, size, size) then return end
  R3.frustum(o.x, o.y, o.r * 1.2, o.r * 1.0, h * 0.40, h * 0.68, shade(c, 0.95), shade(c, 0.7))
  R3.frustum(o.x, o.y, o.r * 0.9, o.r * 0.5, h * 0.68, h, shade(c, 1.2), shade(c, 0.85))
end

local function drawRock(o)
  local c = o.color or { 0.5, 0.5, 0.52 }
  local h = o.height or 24
  R3.shadowCircle(o.x, o.y, o.r * 1.1, h)
  local dx, dy = R3.lift(h * 0.8)
  if Assets.drawSprite(o.sprite, o.x + dx, o.y + dy, o.rot or 0, o.r * 2.2, o.r * 2.2) then return end
  R3.frustum(o.x, o.y, o.r * 1.1, o.r * 0.75, 0, h * 0.7, shade(c, 1.1), shade(c, 0.75))
  R3.frustum(o.x, o.y, o.r * 0.75, o.r * 0.35, h * 0.7, h, shade(c, 1.25), shade(c, 0.9))
end

local function drawObstacle(o)
  if o.shape == "circle" then
    if (o.model or o.sprite) == "rock" then drawRock(o) else drawTree(o) end
  else
    drawBuilding(o)
  end
end

local function drawPotty(p)
  local t = love.timer.getTime()
  local c = { 0.2, 0.5, 0.95 }
  if p.state == "serviced" then c = { 0.35, 0.75, 0.4 }
  elseif p.state ~= "waiting" then c = { 0.45, 0.45, 0.5 } end
  local ang = p.rot

  if p.state == "tipped" then
    R3.shadow(p.x, p.y, ang + 1.4, 46, 32, 30)
    R3.box(p.x, p.y, ang + 1.4, 46, 32, 0, 30, shade(c, 1.2), shade(c, 0.85))
    return
  end

  R3.shadow(p.x, p.y, ang, 32, 32, 46)
  if Assets.image(p.sprite) then
    for i = 0, 6 do
      local dx, dy = R3.lift(i * 7)
      local k = 0.6 + 0.4 * i / 6
      Assets.drawSprite(p.sprite, p.x + dx, p.y + dy, ang, 40, 40, { k, k, k, 1 })
    end
  else
    R3.box(p.x, p.y, ang, 32, 32, 0, 46, shade(c, 1.25), shade(c, 0.9))
    local ca, sa = math.cos(ang), math.sin(ang)
    R3.box(p.x + 16 * ca, p.y + 16 * sa, ang, 2, 16, 3, 36, shade(c, 0.5), shade(c, 0.45))
    R3.frustum(p.x, p.y, 4, 4, 46, 50, { 0.8, 0.8, 0.85 }, { 0.6, 0.6, 0.65 })
  end

  if p.state == "waiting" then   -- floating beacon so far-away toilets read clearly
    local ratio = p.timer and p.timer / p.time or 1
    local r, g, b = U.urgency(ratio)
    local bob = math.sin(t * 3 + p.id) * 6
    local x0, y0 = R3.lift(52)
    local x1, y1 = R3.lift(120 + bob)
    love.graphics.setColor(r, g, b, 0.35)
    love.graphics.setLineWidth(4)
    love.graphics.line(p.x + x0, p.y + y0, p.x + x1, p.y + y1)
    local ux, uy, rx, ry = R3.up.x, R3.up.y, R3.right.x, R3.right.y
    local mx, my = p.x + x1, p.y + y1
    local pts = { mx + ux * 14, my + uy * 14, mx + rx * 10, my + ry * 10,
                  mx - ux * 14, my - uy * 14, mx - rx * 10, my - ry * 10 }
    love.graphics.setColor(r, g, b, 1)
    love.graphics.polygon("fill", pts)
    love.graphics.setColor(0, 0, 0, 0.5)
    love.graphics.setLineWidth(2)
    love.graphics.polygon("line", pts)
  end
end

local function drawTower(d)
  local t = d._tower
  R3.shadowCircle(t.x, t.y, t.r, 90)
  R3.frustum(t.x, t.y, t.r, t.r, 0, 70, { 0.82, 0.88, 0.92 }, { 0.70, 0.78, 0.84 })
  R3.frustum(t.x, t.y, t.r * 1.05, t.r * 0.3, 70, 92, { 0.85, 0.25, 0.20 }, { 0.70, 0.20, 0.17 })
end

-- Appends {depth=, draw=} items for everything that stands up from the ground.
function Level:collectDrawables(list)
  for _, o in ipairs(self.obstacles) do
    local cx, cy = o.x, o.y
    if o.shape ~= "circle" then cx, cy = o.x + o.w / 2, o.y + o.h / 2 end
    list[#list + 1] = { depth = R3.depth(cx, cy), draw = function() drawObstacle(o) end }
  end
  for _, p in ipairs(self.pottys) do
    list[#list + 1] = { depth = R3.depth(p.x, p.y), draw = function() drawPotty(p) end }
  end
  for _, d in ipairs(self.depots) do
    if d._tower then
      list[#list + 1] = { depth = R3.depth(d._tower.x, d._tower.y), draw = function() drawTower(d) end }
    end
  end
end

return Level
