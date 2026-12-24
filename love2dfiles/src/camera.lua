-- Camera for the pseudo-3D view. World -> scene canvas is handled here
-- (position, zoom, rotation); scene canvas -> screen perspective lives in render3d.
local U = require("src.util")
local R3 = require("src.render3d")

local Camera = {}
Camera.__index = Camera

function Camera.new()
  return setmetatable({ x = 0, y = 0, zoom = 1, targetZoom = 1, rot = 0, shake = 0, bounds = nil }, Camera)
end

function Camera:setBounds(w, h) self.bounds = { w = w, h = h } end

function Camera:follow(tx, ty, dt)
  local k = 1 - math.exp(-dt * 5)
  self.x = self.x + (tx - self.x) * k
  self.y = self.y + (ty - self.y) * k
  self.zoom = self.zoom + (self.targetZoom - self.zoom) * (1 - math.exp(-dt * 2.5))
  self.shake = math.max(0, self.shake - dt * 2.5)
end

function Camera:clamp()
  local b = self.bounds
  if not b then return end
  self.x = U.clamp(self.x, 0, b.w)
  self.y = U.clamp(self.y, 0, b.h)
end

-- Start drawing world space into the scene canvas (call after R3.beginScene()).
function Camera:attach()
  love.graphics.push()
  love.graphics.scale(R3.q)
  love.graphics.translate(R3.cw / 2, R3.anchorV)
  love.graphics.scale(self.zoom)
  love.graphics.rotate(self.rot)
  local sx = (love.math.random() - 0.5) * self.shake * 30
  local sy = (love.math.random() - 0.5) * self.shake * 30
  love.graphics.translate(-self.x + sx, -self.y + sy)
end

function Camera:detach() love.graphics.pop() end

-- world (+ optional height z) -> scene canvas coordinates
function Camera:toCanvas(wx, wy, z)
  local dx, dy = wx - self.x, wy - self.y
  local c, s = math.cos(self.rot), math.sin(self.rot)
  local u = R3.cw / 2 + self.zoom * (dx * c - dy * s)
  local v = R3.anchorV + self.zoom * (dx * s + dy * c) - (z or 0) * R3.heightScale * self.zoom
  return u, v
end

-- world (+ optional height z) -> screen pixels
function Camera:toScreen(wx, wy, z)
  return R3.canvasToScreen(self:toCanvas(wx, wy, z))
end

return Camera
