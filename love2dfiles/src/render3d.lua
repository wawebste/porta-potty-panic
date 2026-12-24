-- Pseudo-3D renderer.
--
-- The world is still simulated in flat 2D. For drawing we:
--   1. render the world top-down into a (wide, tall) "scene" canvas, extruding
--      objects upward (boxes, cylinders, stacked layers) along the screen-up direction,
--   2. warp that canvas with a perspective mesh (far = narrow, near = wide, foreshortened),
--   3. run a tilt-shift pass: blur grows away from a sharp band around the truck,
--      plus saturation/contrast boost, haze and vignette -> "miniature diorama" look.
-- Per-level overrides go in a level's `view = {...}` table (see R3.defaults).
local U = require("src.util")

local R3 = {}

R3.defaults = {
  topScale = 0.50,     -- width of the far edge relative to the near edge (lower = stronger perspective)
  tilt = 0.58,         -- ground foreshortening: lower = LOWER camera, flatter ground, longer view ahead
  anchor = 0.80,       -- where the camera target sits in the scene (0 top .. 1 bottom): higher = truck lower on screen
  resScale = 0.8,      -- scene canvas resolution (lower = faster)
  heightBoost = 1.45,  -- exaggerates object height; the base height is derived from `tilt`
  -- heightScale = 2.0, -- optional: set a fixed height scale instead of deriving it
  slab = 60,           -- thickness of the diorama base
  blur = 2.6,          -- max tilt-shift blur radius (pixels)
  focusWidth = 0.16,   -- sharp band half-height (fraction of screen)
  falloff = 0.42,      -- distance over which blur ramps up
  saturation = 1.35,
  contrast = 1.08,
  vignette = 0.45,
  fogColor = { 0.74, 0.84, 0.95 },
  fogAmount = 0.55,
  void = { 0.07, 0.08, 0.10 },   -- colour outside the world slab
}

R3.cfg = U.merge(R3.defaults)
R3.up = { x = 0, y = -1 }        -- world-space direction that points UP on screen
R3.right = { x = 1, y = 0 }      -- world-space direction that points RIGHT on screen
R3.heightScale = 1
R3.blurEnabled = true
R3.w, R3.h = 0, 0

local SHADER = [[
extern vec2 dir;
extern float focusY;
extern float focusWidth;
extern float falloff;
extern float maxBlur;
extern float grade;
extern float saturation;
extern float contrast;
extern float vignette;
extern float fogAmount;
extern vec3 fogColor;

vec4 effect(vec4 color, Image tex, vec2 uv, vec2 sc) {
  float d = abs(uv.y - focusY);
  float r = smoothstep(focusWidth, focusWidth + falloff, d) * maxBlur;
  vec4 c = Texel(tex, uv) * 0.2270270270;
  c += Texel(tex, uv + dir * 1.3846153846 * r) * 0.3162162162;
  c += Texel(tex, uv - dir * 1.3846153846 * r) * 0.3162162162;
  c += Texel(tex, uv + dir * 3.2307692308 * r) * 0.0702702703;
  c += Texel(tex, uv - dir * 3.2307692308 * r) * 0.0702702703;
  if (grade > 0.5) {
    float l = dot(c.rgb, vec3(0.299, 0.587, 0.114));
    c.rgb = mix(vec3(l), c.rgb, saturation);
    c.rgb = (c.rgb - 0.5) * contrast + 0.5;
    c.rgb = mix(c.rgb, fogColor, pow(1.0 - uv.y, 2.0) * fogAmount);
    float v = 1.0 - smoothstep(0.25, 0.85, distance(uv, vec2(0.5)));
    c.rgb *= mix(1.0, v, vignette);
  }
  c.a = 1.0;
  return c * color;
}
]]

local function send(name, value)
  local sh = R3.shader
  if sh and sh:hasUniform(name) then sh:send(name, value) end
end

---------------------------------------------------------------------------
-- setup
---------------------------------------------------------------------------
-- A lower camera shows more of the sides of things (cos) and squashes the ground (sin).
local function computeHeightScale(c)
  if c.heightScale then return c.heightScale end
  return c.heightBoost * math.sqrt(math.max(0, 1 - c.tilt * c.tilt)) / c.tilt
end

function R3.configure(over)
  R3.cfg = U.merge(R3.defaults, over)
  R3.heightScale = computeHeightScale(R3.cfg)
  R3.w = 0 -- force a rebuild on the next ensure()
end

function R3.resize(w, h)
  local c = R3.cfg
  R3.w, R3.h = w, h
  R3.mean = c.topScale + (1 - c.topScale) / 2
  R3.cw = w / c.topScale
  R3.hs = h / (c.tilt * R3.mean)
  R3.anchorV = R3.hs * c.anchor
  R3.q = math.min(c.resScale, 4096 / R3.cw, 4096 / R3.hs)

  R3.scene = love.graphics.newCanvas(math.ceil(R3.cw * R3.q), math.ceil(R3.hs * R3.q))
  R3.scene:setFilter("linear", "linear")
  R3.warp = love.graphics.newCanvas(w, h)
  R3.blur = love.graphics.newCanvas(w, h)
  R3.warp:setFilter("linear", "linear")
  R3.blur:setFilter("linear", "linear")

  -- Perspective mesh: each row is a horizontal slice, so affine texture mapping is exact.
  local verts, N = {}, math.ceil(h / 2)   -- ~1 row per 2px keeps straight edges straight
  for i = 0, N do
    local t = i / N
    local sc = c.topScale + (1 - c.topScale) * t
    local y = h * (c.topScale * t + (1 - c.topScale) * t * t / 2) / R3.mean
    verts[#verts + 1] = { w / 2 - R3.cw / 2 * sc, y, 0, t, 1, 1, 1, 1 }
    verts[#verts + 1] = { w / 2 + R3.cw / 2 * sc, y, 1, t, 1, 1, 1, 1 }
  end
  R3.mesh = love.graphics.newMesh(verts, "strip", "static")
  R3.mesh:setTexture(R3.scene)

  if R3.ghost == nil then
    local ok, g = pcall(love.graphics.newShader,
      "vec4 effect(vec4 color, Image tex, vec2 uv, vec2 sc) { vec4 c = Texel(tex, uv) * color; c.a *= 0.4; return c; }")
    R3.ghost = (ok and g) or false
  end
  if R3.shader == nil then
    local ok, sh = pcall(love.graphics.newShader, SHADER)
    if ok and sh then R3.shader = sh else
      print("[render3d] tilt-shift shader unavailable: " .. tostring(sh))
      R3.shader = false
    end
  end
end

function R3.ensure()
  local w, h = love.graphics.getDimensions()
  if w ~= R3.w or h ~= R3.h then R3.resize(w, h) end
end

-- Keeps R3.up / R3.right in sync with the camera's rotation.
function R3.setCamera(cam)
  local s, c = math.sin(cam.rot), math.cos(cam.rot)
  R3.up.x, R3.up.y = -s, -c
  R3.right.x, R3.right.y = c, -s
end

---------------------------------------------------------------------------
-- projection
---------------------------------------------------------------------------
-- scene-canvas (logical) coords -> screen coords (+ local horizontal scale)
function R3.canvasToScreen(u, v)
  local top = R3.cfg.topScale
  local t = v / R3.hs
  local sc = top + (1 - top) * t
  local sx = R3.w / 2 + (u - R3.cw / 2) * sc
  local sy = R3.h * (top * t + (1 - top) * t * t / 2) / R3.mean
  return sx, sy, sc
end

-- world-space displacement for a point `z` units above the ground
function R3.lift(z)
  return R3.up.x * z * R3.heightScale, R3.up.y * z * R3.heightScale
end

-- bigger = closer to the camera = draw later
function R3.depth(x, y) return -(x * R3.up.x + y * R3.up.y) end

---------------------------------------------------------------------------
-- frame
---------------------------------------------------------------------------
function R3.beginScene()
  local v = R3.cfg.void
  love.graphics.setCanvas(R3.scene)
  love.graphics.clear(v[1], v[2], v[3], 1)
end

function R3.endScene(focusY)
  local c, w, h = R3.cfg, R3.w, R3.h
  love.graphics.setColor(1, 1, 1, 1)
  love.graphics.setCanvas(R3.warp)
  love.graphics.clear(0, 0, 0, 1)
  love.graphics.draw(R3.mesh)

  local sh = R3.shader
  if sh then
    love.graphics.setShader(sh)
    send("focusY", U.clamp(focusY or 0.6, 0, 1))
    send("focusWidth", c.focusWidth)
    send("falloff", c.falloff)
    send("maxBlur", R3.blurEnabled and c.blur or 0)
    send("saturation", c.saturation)
    send("contrast", c.contrast)
    send("vignette", c.vignette)
    send("fogAmount", c.fogAmount)
    send("fogColor", c.fogColor)

    love.graphics.setCanvas(R3.blur)
    love.graphics.clear(0, 0, 0, 1)
    send("dir", { 1 / w, 0 })
    send("grade", 0)
    love.graphics.draw(R3.warp, 0, 0)

    love.graphics.setCanvas()
    send("dir", { 0, 1 / h })
    send("grade", 1)
    love.graphics.draw(R3.blur, 0, 0)
    love.graphics.setShader()
  else
    love.graphics.setCanvas()
    love.graphics.draw(R3.warp, 0, 0)
  end
end

-- Draw something faintly on top of everything (keeps the truck visible behind trees/buildings).
function R3.drawGhost(fn)
  if not R3.ghost then return end
  love.graphics.setShader(R3.ghost)
  fn()
  love.graphics.setShader()
end

---------------------------------------------------------------------------
-- 3D-ish primitives (call between beginScene and endScene, in world space)
---------------------------------------------------------------------------
local function shade(c, k) return { c[1] * k, c[2] * k, c[3] * k, c[4] or 1 } end
R3.shade = shade

-- Soft drop shadow cast toward the lower-right of the screen.
local function shadowOffset(height)
  local k = height * 0.5
  return (R3.right.x * 0.45 - R3.up.x * 0.2) * k, (R3.right.y * 0.45 - R3.up.y * 0.2) * k
end

function R3.shadow(cx, cy, ang, w, h, height)
  local ca, sa = math.cos(ang), math.sin(ang)
  local ox, oy = shadowOffset(height)
  local hw, hh = w / 2, h / 2
  local pts = {}
  for _, c in ipairs({ { -hw, -hh }, { hw, -hh }, { hw, hh }, { -hw, hh } }) do
    pts[#pts + 1] = cx + c[1] * ca - c[2] * sa + ox
    pts[#pts + 1] = cy + c[1] * sa + c[2] * ca + oy
  end
  love.graphics.setColor(0, 0, 0, 0.22)
  love.graphics.polygon("fill", pts)
end

function R3.shadowCircle(x, y, r, height)
  local ox, oy = shadowOffset(height)
  love.graphics.setColor(0, 0, 0, 0.22)
  love.graphics.circle("fill", x + ox, y + oy, r, 20)
end

-- Oriented box from height z0 to z1. Only walls facing the camera are drawn.
-- `roof` may be nil (e.g. the diorama base, whose top is the ground itself).
function R3.box(cx, cy, ang, w, h, z0, z1, roof, wall)
  local ca, sa = math.cos(ang), math.sin(ang)
  local hw, hh = w / 2, h / 2
  local lx = { -hw, hw, hw, -hw }
  local ly = { -hh, -hh, hh, hh }
  local px, py = {}, {}
  for i = 1, 4 do
    px[i] = cx + lx[i] * ca - ly[i] * sa
    py[i] = cy + lx[i] * sa + ly[i] * ca
  end
  local ux, uy = R3.up.x, R3.up.y
  local rx, ry = R3.right.x, R3.right.y
  local d0x, d0y = R3.lift(z0)
  local d1x, d1y = R3.lift(z1)
  local normals = { { 0, -1 }, { 1, 0 }, { 0, 1 }, { -1, 0 } }
  for i = 1, 4 do
    local j = i % 4 + 1
    local nx = normals[i][1] * ca - normals[i][2] * sa
    local ny = normals[i][1] * sa + normals[i][2] * ca
    if nx * ux + ny * uy < -1e-6 then -- faces the bottom of the screen
      local k = U.clamp(0.72 - 0.30 * (nx * rx + ny * ry), 0.4, 1.1)
      love.graphics.setColor(shade(wall, k))
      love.graphics.polygon("fill",
        px[i] + d0x, py[i] + d0y, px[j] + d0x, py[j] + d0y,
        px[j] + d1x, py[j] + d1y, px[i] + d1x, py[i] + d1y)
    end
  end
  if roof then
    love.graphics.setColor(roof)
    love.graphics.polygon("fill",
      px[1] + d1x, py[1] + d1y, px[2] + d1x, py[2] + d1y,
      px[3] + d1x, py[3] + d1y, px[4] + d1x, py[4] + d1y)
  end
end

-- Vertical cylinder / cone frustum (r0 at the bottom, r1 at the top).
function R3.frustum(x, y, r0, r1, z0, z1, topColor, sideColor)
  local bx, by = R3.lift(z0)
  local tx, ty = R3.lift(z1)
  bx, by, tx, ty = x + bx, y + by, x + tx, y + ty
  local rx, ry = R3.right.x, R3.right.y
  love.graphics.setColor(shade(sideColor, 0.7))
  love.graphics.circle("fill", bx, by, r0, 20)
  love.graphics.setColor(shade(sideColor, 1.05))          -- lit left half
  love.graphics.polygon("fill", bx - rx * r0, by - ry * r0, bx, by, tx, ty, tx - rx * r1, ty - ry * r1)
  love.graphics.setColor(shade(sideColor, 0.8))           -- shaded right half
  love.graphics.polygon("fill", bx, by, bx + rx * r0, by + ry * r0, tx + rx * r1, ty + ry * r1, tx, ty)
  love.graphics.setColor(topColor)
  love.graphics.circle("fill", tx, ty, r1, 20)
end

return R3
