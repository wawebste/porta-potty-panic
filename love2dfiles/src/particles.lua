-- Tiny particle system: dust, smoke, sparks, hose spray.
-- Particles can float: z = starting height, rise = height gained per second.
local R3 = require("src.render3d")

local P = { list = {} }

function P.clear() P.list = {} end

function P.emit(x, y, vx, vy, life, size, grow, color, z, rise)
  if #P.list > 700 then return end
  P.list[#P.list + 1] = { x = x, y = y, vx = vx, vy = vy, life = life, age = 0,
                          size = size, grow = grow or 0, color = color or { 1, 1, 1, 1 },
                          z = z or 0, rise = rise or 0 }
end

function P.update(dt)
  for i = #P.list, 1, -1 do
    local p = P.list[i]
    p.age = p.age + dt
    if p.age >= p.life then
      table.remove(P.list, i)
    else
      p.x = p.x + p.vx * dt
      p.y = p.y + p.vy * dt
      p.vx = p.vx * (1 - 2 * dt)
      p.vy = p.vy * (1 - 2 * dt)
    end
  end
end

function P.draw()
  for _, p in ipairs(P.list) do
    local c = p.color
    local dx, dy = R3.lift(p.z + p.rise * p.age)
    love.graphics.setColor(c[1], c[2], c[3], (c[4] or 1) * (1 - p.age / p.life))
    love.graphics.circle("fill", p.x + dx, p.y + dy, p.size + p.grow * p.age, 10)
  end
end

return P
