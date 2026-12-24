-- Helpers handed to every level file as its first argument:  local kit = ...
-- They just build plain tables, so you can always write the tables by hand instead.
local kit = {}

-- Asphalt road along a polyline.  kit.road(140, {200,800}, {1200,800}, ...)
function kit.road(width, ...)
  return { shape = "path", surface = "asphalt", width = width, points = { ... } }
end

-- Any surface along a polyline.  kit.path("dirt", 90, {700,800}, {700,330})
function kit.path(surface, width, ...)
  return { shape = "path", surface = surface, width = width, points = { ... }, markings = false }
end

function kit.rect(surface, x, y, w, h) return { shape = "rect", surface = surface, x = x, y = y, w = w, h = h } end
function kit.circle(surface, x, y, r) return { shape = "circle", surface = surface, x = x, y = y, r = r } end

-- Solid obstacles (sprite names refer to the asset manifest). `height` is optional
-- and only affects how tall the object looks in the pseudo-3D view.
function kit.tree(x, y, r, height)
  return { shape = "circle", x = x, y = y, r = r or 26, height = height, sprite = "tree", color = { 0.15, 0.42, 0.18 } }
end
function kit.rock(x, y, r, height)
  return { shape = "circle", x = x, y = y, r = r or 24, height = height, sprite = "rock", color = { 0.5, 0.5, 0.52 } }
end
function kit.building(x, y, w, h, color, height)
  return { shape = "rect", x = x, y = y, w = w, h = h, height = height, sprite = "building", color = color or { 0.62, 0.36, 0.32 } }
end
function kit.wall(x, y, w, h, height)
  return { shape = "rect", x = x, y = y, w = w, h = h, height = height, sprite = "wall", color = { 0.45, 0.4, 0.35 } }
end

-- Seeded random scatter: kit.scatter(seed, count, x, y, w, h, function(x, y, rng) return kit.tree(x, y) end)
function kit.scatter(seed, count, x, y, w, h, make)
  local rng = love.math.newRandomGenerator(seed)
  local out = {}
  for _ = 1, count do
    out[#out + 1] = make(x + rng:random() * w, y + rng:random() * h, rng)
  end
  return out
end

-- Append every item of `src` onto `dst` (returns dst)
function kit.append(dst, src)
  for _, v in ipairs(src) do dst[#dst + 1] = v end
  return dst
end

return kit
