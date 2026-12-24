-- The septic/water truck: arcade top-down driving model + collision + drawing.
-- Every number in Truck.defaults can be overridden per level via `truck = {...}`.
local U = require("src.util")
local Assets = require("src.assets")
local R3 = require("src.render3d")

local Truck = {}
Truck.__index = Truck

Truck.defaults = {
  length = 96, width = 46, wheelBase = 62,
  maxSpeed = 560, reverseSpeed = 170, accel = 420, brake = 900,
  steerMax = 0.62,   -- radians at standstill (reduces with speed)
  grip = 5.0,        -- sideways traction; surfaces multiply this
  loadMass = 0.7,    -- how much a full tank slows acceleration
  wasteCap = 100, waterCap = 60,
  health = 100,
  pumpRate = 22,     -- units per second
}

function Truck.new(spawn, overrides)
  local t = setmetatable(U.merge(Truck.defaults, overrides), Truck)
  t.x, t.y, t.angle = spawn.x, spawn.y, spawn.angle or 0
  t.vx, t.vy = 0, 0
  t.steer, t.speed, t.fwd, t.lat = 0, 0, 0, 0
  t.waste, t.water, t.hp = 0, t.waterCap, t.health
  t.slosh, t.sloshV = 0, 0
  t.drifting = false
  return t
end

-- inp = {throttle=-1..1, steer=-1..1, handbrake=bool}; surf = surface table
function Truck:update(dt, inp, surf)
  local ctrl = self.hp > 0 and inp or { throttle = 0, steer = 0, handbrake = false }
  self.surface = surf

  -- Steering (bicycle model): turn rate follows forward speed.
  local fwd = self.vx * math.cos(self.angle) + self.vy * math.sin(self.angle)
  local limit = self.steerMax / (1 + math.abs(fwd) / 420)
  self.steer = self.steer + (ctrl.steer * limit - self.steer) * math.min(1, dt * 9)
  local omega = fwd * math.tan(self.steer) / self.wheelBase
  if ctrl.handbrake then omega = omega * 1.35 end
  self.angle = self.angle + omega * dt

  -- Split velocity into forward / sideways parts in the NEW heading, so a turning
  -- truck naturally carries sideways momentum (drifting).
  local fx, fy = math.cos(self.angle), math.sin(self.angle)
  local rx, ry = -fy, fx
  fwd = self.vx * fx + self.vy * fy
  local lat = self.vx * rx + self.vy * ry

  local load = 1 + (self.waste / self.wasteCap + 0.5 * self.water / self.waterCap) * self.loadMass
  local maxSpd = self.maxSpeed * surf.speed
  local acc = self.accel / load * surf.accel

  if ctrl.throttle > 0 then
    if fwd < maxSpd then fwd = math.min(maxSpd, fwd + ctrl.throttle * acc * dt) end
  elseif ctrl.throttle < 0 then
    if fwd > 8 then
      fwd = math.max(0, fwd - self.brake * math.max(surf.grip, 0.15) * (-ctrl.throttle) * dt)
    else
      fwd = math.max(-self.reverseSpeed * surf.speed, fwd + ctrl.throttle * acc * dt)
    end
  end
  if fwd > maxSpd then fwd = fwd - (fwd - maxSpd) * 2 * dt end    -- bleed speed on slow surfaces
  fwd = fwd - fwd * (surf.drag + 0.2) * dt                         -- rolling resistance

  local g = self.grip * surf.grip * (ctrl.handbrake and 0.3 or 1)
  lat = lat * math.exp(-g * dt)

  self.vx = fx * fwd + rx * lat
  self.vy = fy * fwd + ry * lat
  self.x = self.x + self.vx * dt
  self.y = self.y + self.vy * dt
  self.fwd, self.lat = fwd, lat
  self.speed = math.sqrt(self.vx * self.vx + self.vy * self.vy)
  self.drifting = math.abs(lat) > 90 and self.speed > 120

  -- Tank slosh (visual): spring driven by centripetal force.
  local force = omega * fwd * 0.02
  self.sloshV = self.sloshV + (-self.slosh * 30 - self.sloshV * 3 + force) * dt
  self.slosh = U.clamp(self.slosh + self.sloshV * dt, -1, 1)
end

---------------------------------------------------------------------------
-- Collision: three circles along the truck vs. rect/circle solids + world edge
---------------------------------------------------------------------------
local OFFSETS = { 0.3, 0, -0.3 }

local function pushOut(self, nx, ny, depth, solid, onHit)
  self.x = self.x + nx * depth
  self.y = self.y + ny * depth
  local vn = self.vx * nx + self.vy * ny
  if vn < 0 then
    local e = 0.3
    self.vx = (self.vx - (1 + e) * vn * nx) * 0.97
    self.vy = (self.vy - (1 + e) * vn * ny) * 0.97
    if onHit and -vn > 40 then onHit(solid, -vn) end
  end
end

-- onHit(solid_or_nil, impactSpeed) is called for every meaningful bump.
function Truck:collide(solids, worldW, worldH, onHit)
  local r = self.width * 0.55
  for _ = 1, 2 do
    local fx, fy = math.cos(self.angle), math.sin(self.angle)
    for _, k in ipairs(OFFSETS) do
      local off = k * self.length
      local px, py = self.x + fx * off, self.y + fy * off

      if px - r < 0 then pushOut(self, 1, 0, r - px, nil, onHit)
      elseif px + r > worldW then pushOut(self, -1, 0, px + r - worldW, nil, onHit) end
      if py - r < 0 then pushOut(self, 0, 1, r - py, nil, onHit)
      elseif py + r > worldH then pushOut(self, 0, -1, py + r - worldH, nil, onHit) end
      px, py = self.x + fx * off, self.y + fy * off

      for _, s in ipairs(solids) do
        if s.shape == "circle" then
          local dx, dy = px - s.x, py - s.y
          local d2, rr = dx * dx + dy * dy, r + s.r
          if d2 < rr * rr then
            local d = math.sqrt(d2)
            local nx, ny = 1, 0
            if d > 1e-6 then nx, ny = dx / d, dy / d end
            pushOut(self, nx, ny, rr - d, s, onHit)
            px, py = self.x + fx * off, self.y + fy * off
          end
        else
          local cx = U.clamp(px, s.x, s.x + s.w)
          local cy = U.clamp(py, s.y, s.y + s.h)
          local dx, dy = px - cx, py - cy
          local d2 = dx * dx + dy * dy
          if d2 < r * r then
            local nx, ny, depth
            if d2 > 1e-6 then
              local d = math.sqrt(d2)
              nx, ny, depth = dx / d, dy / d, r - d
            else -- circle centre is inside the rect: leave through the nearest edge
              local l, rt, t, b = px - s.x, s.x + s.w - px, py - s.y, s.y + s.h - py
              local m = math.min(l, rt, t, b)
              if m == l then nx, ny, depth = -1, 0, l + r
              elseif m == rt then nx, ny, depth = 1, 0, rt + r
              elseif m == t then nx, ny, depth = 0, -1, t + r
              else nx, ny, depth = 0, 1, b + r end
            end
            pushOut(self, nx, ny, depth, s, onHit)
            px, py = self.x + fx * off, self.y + fy * off
          end
        end
      end
    end
  end
end

---------------------------------------------------------------------------
-- Drawing (pseudo-3D). Uses assets/images/truck.png as a stacked sprite if present,
-- otherwise a small model built from boxes and cylinders.
---------------------------------------------------------------------------
local function mix(a, b, t)
  return { a[1] + (b[1] - a[1]) * t, a[2] + (b[2] - a[2]) * t, a[3] + (b[3] - a[3]) * t, 1 }
end

function Truck:toWorld(lx, ly)
  local c, s = math.cos(self.angle), math.sin(self.angle)
  return self.x + lx * c - ly * s, self.y + lx * s + ly * c
end

-- A cylinder lying along the truck's length, drawn as stacked rounded slices.
function Truck:drawTank(cx, length, radius, zBase, color)
  local zc = zBase + radius
  local c, s = math.cos(self.angle), math.sin(self.angle)
  local ux, uy = R3.up.x * R3.heightScale, R3.up.y * R3.heightScale
  local lx, ly = ux * c + uy * s, -ux * s + uy * c   -- screen-up expressed in the truck's frame
  love.graphics.push()
  love.graphics.translate(self.x, self.y)
  love.graphics.rotate(self.angle)
  local n = 5
  for i = -n, n do
    local f = i / n
    local z = zc + radius * f * 0.98
    local hw = math.sqrt(math.max(0, radius * radius - (z - zc) ^ 2))
    love.graphics.setColor(R3.shade(color, 0.62 + 0.55 * (f + 1) / 2))
    love.graphics.rectangle("fill", cx - length / 2 + lx * z, -hw + ly * z, length, hw * 2, 6, 6)
  end
  love.graphics.pop()
end

function Truck:drawModel()
  local L, W, a = self.length, self.width, self.angle
  local cx, cy = self:toWorld(-L * 0.025, 0)
  local chassisDepth = R3.depth(cx, cy)

  -- wheels behind the chassis first, wheels in front of it after
  local front = {}
  local function wheels(behind)
    for _, wx in ipairs({ -L * 0.3, L * 0.3 }) do
      for _, sy in ipairs({ -1, 1 }) do
        local x, y = self:toWorld(wx, sy * (W / 2 + 1))
        if (R3.depth(x, y) < chassisDepth) == behind then
          R3.box(x, y, a + (wx > 0 and self.steer or 0), 18, 9, 0, 12, { 0.12, 0.12, 0.13 }, { 0.06, 0.06, 0.07 })
        end
      end
    end
  end
  wheels(true)
  R3.box(cx, cy, a, L * 0.95, W - 8, 3, 9, { 0.22, 0.23, 0.26 }, { 0.20, 0.21, 0.24 })
  wheels(false)

  -- tanks and cab, far-to-near
  local parts = {}
  local function add(lx, fn)
    local wx, wy = self:toWorld(lx, 0)
    parts[#parts + 1] = { depth = R3.depth(wx, wy), fn = fn }
  end

  local silver = { 0.74, 0.76, 0.80 }
  local tw = L * 0.42
  local tcx = -L / 2 + 4 + tw / 2
  add(tcx, function()
    self:drawTank(tcx, tw, (W - 14) / 2, 10, mix(silver, { 0.45, 0.50, 0.15 }, 0.8 * self.waste / self.wasteCap))
  end)

  local ww = L * 0.18 - 3
  local wcx = -L / 2 + 4 + tw + 3 + ww / 2
  add(wcx, function()
    self:drawTank(wcx, ww, (W - 20) / 2, 10, mix(silver, { 0.25, 0.60, 1.0 }, 0.8 * self.water / self.waterCap))
  end)

  local cabX = L * 0.18
  local cabW = L / 2 - 1 - cabX
  local cabC = cabX + cabW / 2
  add(cabC, function()
    local yellow = { 0.97, 0.80, 0.18 }
    local x, y = self:toWorld(cabC, 0)
    R3.box(x, y, a, cabW, W - 6, 6, 22, yellow, { 0.95, 0.78, 0.15 })
    local gx, gy = self:toWorld(cabC + 2, 0)
    R3.box(gx, gy, a, cabW - 8, W - 14, 22, 31, yellow, { 0.14, 0.24, 0.34 })
    R3.box(x, y, a, cabW - 3, W - 9, 31, 34, { 1, 0.85, 0.25 }, { 0.9, 0.72, 0.12 })
    for _, sy in ipairs({ -1, 1 }) do
      local hx, hy = self:toWorld(L / 2 - 1, sy * (W / 2 - 9))
      R3.box(hx, hy, a, 3, 8, 8, 13, { 1, 1, 0.8 }, { 1, 1, 0.85 })
    end
    local bx, by = self:toWorld(cabC - 4, 0)
    local pulse = 0.5 + 0.5 * math.sin(love.timer.getTime() * 8)
    R3.frustum(bx, by, 3, 3, 34, 39, { 1, 0.55 + 0.2 * pulse, 0.1 }, { 0.8, 0.4, 0.05 })
    local dx, dy = R3.lift(39)
    love.graphics.setColor(1, 0.6, 0.1, 0.2 + 0.25 * pulse)
    love.graphics.circle("fill", bx + dx, by + dy, 10)
  end)

  table.sort(parts, function(p, q) return p.depth < q.depth end)
  for _, part in ipairs(parts) do part.fn() end
end

function Truck:draw()
  R3.shadow(self.x, self.y, self.angle, self.length, self.width, 38)
  if Assets.image("truck") then
    for i = 0, 6 do
      local dx, dy = R3.lift(i * 5)
      local k = 0.55 + 0.45 * i / 6
      Assets.drawSprite("truck", self.x + dx, self.y + dy, self.angle, self.length, self.width, { k, k, k, 1 })
    end
  else
    self:drawModel()
  end
end

return Truck
