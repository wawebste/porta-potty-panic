local U = {}

U.atan2 = math.atan2 or function(y, x) return math.atan(y, x) end

function U.clamp(v, a, b) return v < a and a or (v > b and b or v) end
function U.lerp(a, b, t) return a + (b - a) * t end

function U.dist(ax, ay, bx, by)
  local dx, dy = bx - ax, by - ay
  return math.sqrt(dx * dx + dy * dy)
end

-- Shallow merge into a NEW table. `over` wins.
function U.merge(base, over)
  local out = {}
  for k, v in pairs(base or {}) do out[k] = v end
  for k, v in pairs(over or {}) do out[k] = v end
  return out
end

-- Distance from point to segment (also returns the closest point).
function U.pointSegDist(px, py, ax, ay, bx, by)
  local dx, dy = bx - ax, by - ay
  local l2 = dx * dx + dy * dy
  local t = 0
  if l2 > 0 then t = U.clamp(((px - ax) * dx + (py - ay) * dy) / l2, 0, 1) end
  local cx, cy = ax + t * dx, ay + t * dy
  return U.dist(px, py, cx, cy), cx, cy
end

function U.fmtTime(s)
  s = math.max(0, s)
  return string.format("%d:%02d", math.floor(s / 60), math.floor(s % 60))
end

-- 1 = calm (green), 0 = urgent (red)
function U.urgency(ratio)
  ratio = U.clamp(ratio, 0, 1)
  return math.min(1, 2 * (1 - ratio)), math.min(1, 2 * ratio), 0.2
end

function U.serializeScores(t)
  local lines = { "return {" }
  for k, v in pairs(t) do
    lines[#lines + 1] = string.format("  [%q] = %d,", k, math.floor(v))
  end
  lines[#lines + 1] = "}"
  return table.concat(lines, "\n")
end

return U
