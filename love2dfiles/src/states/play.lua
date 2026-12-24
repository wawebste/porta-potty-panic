-- The gameplay state: rules, pumping, scoring, camera, HUD.
-- Level scripts get this table passed to their hooks as `play`.
local U = require("src.util")
local Assets = require("src.assets")
local Level = require("src.level")
local Truck = require("src.truck")
local Camera = require("src.camera")
local Particles = require("src.particles")
local Input = require("src.input")
local R3 = require("src.render3d")

local Play = {}

local NO_INPUT = { throttle = 0, steer = 0, handbrake = false, pump = false }

---------------------------------------------------------------------------
-- helpers
---------------------------------------------------------------------------
function Play.message(text, x, y, color)
  Play.messages[#Play.messages + 1] = { text = text, x = x, y = y, age = 0, color = color or { 1, 1, 1 } }
end

local function burst(x, y, n, color, speed)
  for _ = 1, n do
    local a = love.math.random() * math.pi * 2
    local s = (0.3 + love.math.random()) * speed
    Particles.emit(x, y, math.cos(a) * s, math.sin(a) * s, 0.6, 5, 6, color, 12, 10)
  end
end

function Play.finish(outcome)
  if Play.finished then return end
  Play.finished, Play.outcome, Play.endTimer = true, outcome, 0
  if outcome == "complete" then
    Play.stats.timeBonus = math.floor(Play.time * Play.level.scoring.perSecond)
    Play.score = Play.score + Play.stats.timeBonus
  end
  Assets.play(outcome == "complete" and "done" or "overflow")
end

function Play.serviced(p)
  local sc = Play.level.scoring
  p.state = "serviced"
  local ratio = (p.timer and p.time) and (p.timer / p.time) or 0.5
  local pts = sc.serviced + math.floor(sc.timeBonus * ratio)
  Play.score = Play.score + pts
  Play.stats.serviced = Play.stats.serviced + 1
  Play.message("+" .. pts, p.x, p.y - 50, { 0.4, 1, 0.5 })
  burst(p.x, p.y, 14, { 0.4, 1, 0.5, 1 }, 160)
  Assets.play("done", 0.8)
  local hook = Play.level.hooks.onServiced
  if hook then hook(Play.level, p, Play) end
end

local function lose(p, kind)
  local sc = Play.level.scoring
  p.state = kind
  local pen = sc[kind]
  Play.score = Play.score - pen
  Play.stats[kind] = Play.stats[kind] + 1
  Play.message(kind == "tipped" and ("TIPPED! -" .. pen) or ("OVERFLOW! -" .. pen), p.x, p.y - 50, { 1, 0.4, 0.3 })
  Assets.play("overflow", 0.8)
end

local function onHit(solid, impact)
  local truck = Play.truck
  if impact > 120 then
    Assets.play("crash", math.min(1, impact / 400))
    Play.cam.shake = math.max(Play.cam.shake, math.min(0.6, impact / 600))
    burst(truck.x + truck.vx * 0.05, truck.y + truck.vy * 0.05, 5, { 1, 0.8, 0.3, 1 }, 140)
  end
  if solid and solid.potty and solid.potty.state == "waiting" and impact > 260 then
    lose(solid.potty, "tipped")
  end
  if Play.level.damage and impact > 200 and not Play.finished then
    truck.hp = math.max(0, truck.hp - (impact - 200) * 0.12)
    if truck.hp <= 0 then Play.finish("wrecked") end
  end
end

---------------------------------------------------------------------------
-- state callbacks
---------------------------------------------------------------------------
function Play.enter(G, path)
  local level, err = Level.load(path)
  if not level then
    print("[play] could not load " .. tostring(path) .. ": " .. tostring(err))
    return G.switch("menu")
  end
  Assets.useLevel(level.assets)
  Play.path, Play.level = path, level
  Play.truck = Truck.new(level.spawn, level.truckOverrides)
  R3.configure(level.view)
  if Play.rotateCam == nil then Play.rotateCam = true end   -- chase camera is the default (C toggles)
  Play.cam = Camera.new()
  Play.cam:setBounds(level.width, level.height)
  Play.cam.x, Play.cam.y = Play.truck.x, Play.truck.y
  Play.cam.rot = Play.rotateCam and (-math.pi / 2 - Play.truck.angle) or 0   -- start already behind the truck
  Particles.clear()

  Play.time, Play.elapsed, Play.score = level.timeLimit, 0, 0
  Play.stats = { serviced = 0, overflow = 0, tipped = 0, timeBonus = 0 }
  Play.countdown, Play.goFlash = 3, 0
  Play.messages, Play.fx = {}, 0
  Play.finished, Play.paused, Play.prompt, Play.promptBad = false, false, nil, false

  Play.engine = Assets.loop("engine")
  Play.pumpSrc = Assets.loop("pump")
  Assets.playMusic(level.music or "game")
  if level.hooks.onLoad then level.hooks.onLoad(level, Play) end
end

function Play.leave()
  if Play.engine then Play.engine:stop() end
  if Play.pumpSrc then Play.pumpSrc:stop() end
end

local function inRect(x, y, d) return x >= d.x and x <= d.x + d.w and y >= d.y and y <= d.y + d.h end

function Play.update(G, dt)
  if Play.paused then return end
  local level, truck, cam = Play.level, Play.truck, Play.cam

  Particles.update(dt)
  for i = #Play.messages, 1, -1 do
    local m = Play.messages[i]
    m.age = m.age + dt
    if m.age > 1.4 then table.remove(Play.messages, i) end
  end

  if Play.countdown > 0 then
    Play.countdown = Play.countdown - dt
    if Play.countdown <= 0 then Play.goFlash = 0.9; Assets.play("horn", 0.6) end
  elseif Play.goFlash > 0 then
    Play.goFlash = Play.goFlash - dt
  end
  local live = Play.countdown <= 0 and not Play.finished
  local inp = live and Input.get() or NO_INPUT

  -- Physics (2 substeps so fast trucks can't tunnel through thin walls)
  for _ = 1, 2 do
    local sdt = dt / 2
    local surf, name = level:surfaceAt(truck.x, truck.y)
    truck.surfaceName = name
    truck:update(sdt, inp, surf)
    truck:collide(level.solids, level.width, level.height, onHit)
  end

  -- Pumping --------------------------------------------------------------
  local pumping, pumpPotty = false, nil
  Play.prompt, Play.promptBad = nil, false
  if live then
    for _, d in ipairs(level.depots) do
      if inRect(truck.x, truck.y, d) then
        if truck.speed > 80 then
          Play.prompt = "Slow down to use the depot"
        else
          Play.prompt = "Hold E: dump waste, refill water, repair"
          if inp.pump then
            local rate = truck.pumpRate * 1.8 * dt
            truck.waste = math.max(0, truck.waste - rate)
            truck.water = math.min(truck.waterCap, truck.water + rate)
            truck.hp = math.min(truck.health, truck.hp + 8 * dt)
            pumping = true
          end
        end
      end
    end

    for _, p in ipairs(level.pottys) do
      if p.state == "waiting" and U.dist(truck.x, truck.y, p.x, p.y) < p.radius then
        if truck.speed > 90 then
          Play.prompt = "Slow down to pump"
        else
          Play.prompt = "Hold E to pump"
          if inp.pump then
            local rate, moved = truck.pumpRate * dt, false
            if p.wasteLeft > 0 then
              local free = truck.wasteCap - truck.waste
              local dv = math.min(rate, p.wasteLeft, free)
              if dv > 0 then
                p.wasteLeft = p.wasteLeft - dv
                truck.waste = truck.waste + dv
                moved = true
              elseif free <= 0.01 then
                Play.prompt, Play.promptBad = "TANK FULL - empty it at the depot", true
              end
            end
            if p.waterLeft > 0 then
              local dv = math.min(rate * 0.6, p.waterLeft, truck.water)
              if dv > 0 then
                p.waterLeft = p.waterLeft - dv
                truck.water = truck.water - dv
                moved = true
              elseif truck.water <= 0.01 then
                Play.prompt, Play.promptBad = "OUT OF WATER - refill at the depot", true
              end
            end
            pumping, pumpPotty = moved, moved and p or nil
            if p.wasteLeft < 0.01 and p.waterLeft < 0.01 then
              p.wasteLeft, p.waterLeft = 0, 0
              Play.serviced(p)
            end
          end
        end
        break -- one potty at a time
      end
    end
  end

  if pumpPotty and love.math.random() < 0.5 then
    local p = pumpPotty
    local dx, dy = truck.x - p.x, truck.y - p.y
    local d = math.max(1, math.sqrt(dx * dx + dy * dy))
    if p.wasteLeft > 0 then
      Particles.emit(p.x, p.y, dx / d * 140, dy / d * 140, d / 140, 4, 0, { 0.5, 0.55, 0.15, 1 }, 22, 0)
    end
    Particles.emit(truck.x, truck.y, -dx / d * 140, -dy / d * 140, d / 140, 3, 0, { 0.4, 0.7, 1, 1 }, 22, 0)
  end
  if Play.pumpSrc then
    if pumping and not Play.pumpSrc:isPlaying() then Play.pumpSrc:play()
    elseif not pumping and Play.pumpSrc:isPlaying() then Play.pumpSrc:pause() end
  end

  -- Rules ----------------------------------------------------------------
  if live then
    Play.time = Play.time - dt
    Play.elapsed = Play.elapsed + dt
    local open = 0
    for _, p in ipairs(level.pottys) do
      if p.state == "waiting" then
        if p.timer then
          p.timer = p.timer - dt
          if p.timer <= 0 then lose(p, "overflow") end
        end
        if p.state == "waiting" then open = open + 1 end
      end
    end
    if open == 0 then Play.finish("complete")
    elseif Play.time <= 0 then Play.time = 0; Play.finish("timeout") end
  end

  -- Effects --------------------------------------------------------------
  Play.fx = Play.fx - dt
  if Play.fx <= 0 then
    Play.fx = 0.03
    local surf = truck.surface
    local fx, fy = math.cos(truck.angle), math.sin(truck.angle)
    if truck.speed > 140 and (surf.dust or surf.splash or truck.drifting) then
      local col = surf.splash and { 0.75, 0.9, 1, 0.7 }
        or (surf.dust and { surf.color[1] * 1.2, surf.color[2] * 1.2, surf.color[3] * 1.2, 0.6 })
        or { 0.9, 0.9, 0.9, 0.5 }
      for _, sy in ipairs({ -1, 1 }) do
        local bx = truck.x - fx * truck.length * 0.35 - fy * sy * truck.width * 0.4
        local by = truck.y - fy * truck.length * 0.35 + fx * sy * truck.width * 0.4
        Particles.emit(bx, by, -truck.vx * 0.1 + (love.math.random() - 0.5) * 30,
          -truck.vy * 0.1 + (love.math.random() - 0.5) * 30, 0.7, 6, 14, col, 3, 14)
      end
    end
    if truck.hp < 35 then
      Particles.emit(truck.x + fx * truck.length * 0.4, truck.y + fy * truck.length * 0.4,
        (love.math.random() - 0.5) * 20, (love.math.random() - 0.5) * 20 - 10, 1.0, 5, 14, { 0.2, 0.2, 0.2, 0.7 }, 28, 35)
    end
  end

  -- Audio ----------------------------------------------------------------
  if Play.engine then
    local ratio = U.clamp(truck.speed / truck.maxSpeed, 0, 1)
    Play.engine:setPitch(0.7 + ratio * 1.1)
    Play.engine:setVolume(0.25 + 0.25 * ratio)
    if not Play.engine:isPlaying() then Play.engine:play() end
  end

  -- Camera ---------------------------------------------------------------
  local _, h = love.graphics.getDimensions()
  cam.targetZoom = (h / 720) * 1.3 * (1 - 0.18 * math.min(1, truck.speed / truck.maxSpeed))
  local targetRot = Play.rotateCam and (-math.pi / 2 - truck.angle) or 0   -- heading points up the screen
  local diff = (targetRot - cam.rot + math.pi) % (2 * math.pi) - math.pi
  cam.rot = cam.rot + diff * (1 - math.exp(-dt * 4))
  cam:follow(truck.x + truck.vx * 0.3, truck.y + truck.vy * 0.3, dt)
  cam:clamp()

  if level.hooks.onUpdate then level.hooks.onUpdate(level, dt, Play) end

  if Play.finished then
    Play.endTimer = Play.endTimer + dt
    if Play.endTimer > 2.2 then
      G.switch("result", {
        path = Play.path, name = level.name, outcome = Play.outcome,
        score = Play.score, stats = Play.stats, starThresholds = level.stars,
      })
    end
  end
end

function Play.keypressed(G, key)
  if key == "escape" then G.switch("menu")
  elseif key == "r" then G.switch("play", Play.path)
  elseif key == "p" then Play.paused = not Play.paused
  elseif key == "h" then Assets.play("horn")
  elseif key == "c" then Play.rotateCam = not Play.rotateCam      -- chase camera
  elseif key == "t" then R3.blurEnabled = not R3.blurEnabled end  -- tilt-shift blur
end

---------------------------------------------------------------------------
-- drawing
---------------------------------------------------------------------------
local function shadowText(s, x, y)
  love.graphics.setColor(0, 0, 0, 0.6)
  love.graphics.print(s, x + 2, y + 2)
  love.graphics.setColor(1, 1, 1)
  love.graphics.print(s, x, y)
end

local function bar(x, y, w, h, frac, color, label, font)
  love.graphics.setColor(0, 0, 0, 0.55)
  love.graphics.rectangle("fill", x, y, w, h, 4, 4)
  love.graphics.setColor(color)
  love.graphics.rectangle("fill", x + 2, y + 2, math.max(0, (w - 4) * U.clamp(frac, 0, 1)), h - 4, 3, 3)
  love.graphics.setFont(font)
  love.graphics.setColor(1, 1, 1)
  love.graphics.print(label, x + 8, y + 1)
end

local function edgeArrow(x, y, r, g, b)
  local w, h = love.graphics.getDimensions()
  local sx, sy = Play.cam:toScreen(x, y)
  local m = 46
  if sx >= m and sx <= w - m and sy >= m and sy <= h - m then return end
  local dx, dy = sx - w / 2, sy - h / 2
  local s = math.min((w / 2 - m) / math.max(math.abs(dx), 1e-3), (h / 2 - m) / math.max(math.abs(dy), 1e-3))
  love.graphics.push()
  love.graphics.translate(w / 2 + dx * s, h / 2 + dy * s)
  love.graphics.rotate(U.atan2(dy, dx))
  love.graphics.setColor(r, g, b, 0.95)
  love.graphics.polygon("fill", 16, 0, -12, -12, -12, 12)
  love.graphics.setColor(0, 0, 0, 0.6)
  love.graphics.setLineWidth(2)
  love.graphics.polygon("line", 16, 0, -12, -12, -12, 12)
  love.graphics.pop()
end

local function drawMinimap()
  local w = love.graphics.getWidth()
  local level, truck = Play.level, Play.truck
  local mw = 220
  local mh = mw * level.height / level.width
  if mh > 170 then mh = 170; mw = mh * level.width / level.height end
  local mx, my = w - mw - 16, 16
  local sc = mw / level.width

  love.graphics.setColor(0, 0, 0, 0.6)
  love.graphics.rectangle("fill", mx - 4, my - 4, mw + 8, mh + 8, 6, 6)
  love.graphics.setScissor(mx, my, mw, mh)
  love.graphics.push()
  love.graphics.translate(mx, my)
  love.graphics.scale(sc)
  level:drawGround(true)
  level:drawObstacles(true)
  level:drawDepots(true)
  for _, p in ipairs(level.pottys) do
    if p.state == "waiting" then
      love.graphics.setColor(U.urgency(p.timer and p.timer / p.time or 1))
      love.graphics.circle("fill", p.x, p.y, 60)
    else
      love.graphics.setColor(p.state == "serviced" and { 0.3, 0.8, 0.4 } or { 0.5, 0.2, 0.2 })
      love.graphics.circle("fill", p.x, p.y, 35)
    end
  end
  love.graphics.setColor(1, 1, 1)
  love.graphics.circle("fill", truck.x, truck.y, 55)
  love.graphics.setLineWidth(30)
  love.graphics.line(truck.x, truck.y, truck.x + math.cos(truck.angle) * 150, truck.y + math.sin(truck.angle) * 150)
  love.graphics.pop()
  love.graphics.setScissor()
end

local function drawHUD(G)
  local w, h = love.graphics.getDimensions()
  local f = G.fonts
  local truck, level = Play.truck, Play.level

  -- off-screen arrows
  for _, p in ipairs(level.pottys) do
    if p.state == "waiting" then edgeArrow(p.x, p.y, U.urgency(p.timer and p.timer / p.time or 1)) end
  end
  if truck.waste > truck.wasteCap * 0.85 or truck.water < truck.waterCap * 0.15 then
    for _, d in ipairs(level.depots) do edgeArrow(d.x + d.w / 2, d.y + d.h / 2, 0.3, 0.9, 1) end
  end

  -- score / toilets left
  local left = 0
  for _, p in ipairs(level.pottys) do if p.state == "waiting" then left = left + 1 end end
  love.graphics.setFont(f.medium)
  shadowText("SCORE  " .. math.floor(Play.score), 20, 16)
  shadowText("TOILETS LEFT  " .. left, 20, 46)

  -- clock
  love.graphics.setFont(f.big)
  local low = Play.time < 30
  love.graphics.setColor(0, 0, 0, 0.6)
  love.graphics.printf(U.fmtTime(Play.time), 2, 10, w, "center")
  love.graphics.setColor(low and { 1, 0.35, 0.3 } or { 1, 1, 1 })
  love.graphics.printf(U.fmtTime(Play.time), 0, 8, w, "center")

  -- gauges
  bar(20, h - 112, 230, 22, truck.waste / truck.wasteCap, { 0.55, 0.5, 0.15 }, "WASTE", f.small)
  bar(20, h - 84, 230, 22, truck.water / truck.waterCap, { 0.25, 0.6, 1 }, "WATER", f.small)
  bar(20, h - 56, 230, 22, truck.hp / truck.health, { 0.9, 0.3, 0.3 }, "TRUCK", f.small)

  love.graphics.setFont(f.medium)
  shadowText(math.floor(truck.speed * 0.2) .. " km/h", w - 150, h - 50)

  -- prompt
  if Play.prompt then
    love.graphics.setFont(f.medium)
    love.graphics.setColor(0, 0, 0, 0.6)
    love.graphics.printf(Play.prompt, 2, h - 170 + 2, w, "center")
    love.graphics.setColor(Play.promptBad and { 1, 0.45, 0.4 } or { 1, 1, 0.6 })
    love.graphics.printf(Play.prompt, 0, h - 170, w, "center")
  end

  drawMinimap()

  -- overlays
  love.graphics.setFont(f.big)
  if Play.countdown > 0 then
    love.graphics.setColor(1, 1, 1)
    love.graphics.printf(tostring(math.ceil(Play.countdown)), 0, h / 2 - 90, w, "center")
  elseif Play.goFlash > 0 then
    love.graphics.setColor(0.4, 1, 0.5, math.min(1, Play.goFlash * 2))
    love.graphics.printf("GO!", 0, h / 2 - 90, w, "center")
  end
  if Play.finished then
    love.graphics.setColor(1, 1, 1)
    local t = { complete = "ALL DONE!", timeout = "TIME'S UP!", wrecked = "WRECKED!" }
    love.graphics.printf(t[Play.outcome] or "", 0, h / 2 - 90, w, "center")
  end
  if Play.paused then
    love.graphics.setColor(0, 0, 0, 0.5)
    love.graphics.rectangle("fill", 0, 0, w, h)
    love.graphics.setColor(1, 1, 1)
    love.graphics.printf("PAUSED", 0, h / 2 - 40, w, "center")
  end
end

function Play.draw(G)
  local level, truck, cam = Play.level, Play.truck, Play.cam
  love.graphics.clear(0.08, 0.09, 0.1)
  R3.ensure()
  R3.setCamera(cam)

  -- 1) world into the scene canvas, tall things extruded and depth-sorted
  R3.beginScene()
  love.graphics.setFont(G.fonts.small)
  cam:attach()
  level:drawSlab()
  level:drawGround()
  level:drawDepots()
  level:drawProps()
  level:drawPottyRings()
  local list = {}
  level:collectDrawables(list)
  list[#list + 1] = { depth = R3.depth(truck.x, truck.y), draw = function() truck:draw() end }
  table.sort(list, function(a, b) return a.depth < b.depth end)
  for _, item in ipairs(list) do item.draw() end
  Particles.draw()
  R3.drawGhost(function() truck:draw() end)
  cam:detach()

  -- 2) perspective warp + tilt-shift, focused on the truck
  local _, fy = cam:toScreen(truck.x, truck.y)
  R3.endScene(fy / love.graphics.getHeight())

  -- 3) crisp screen-space overlay
  love.graphics.setFont(G.fonts.medium)
  for _, m in ipairs(Play.messages) do
    local sx, sy = cam:toScreen(m.x, m.y, 60 + m.age * 40)
    local a = 1 - m.age / 1.4
    love.graphics.setColor(0, 0, 0, 0.6 * a)
    love.graphics.printf(m.text, sx - 100 + 2, sy + 2, 200, "center")
    love.graphics.setColor(m.color[1], m.color[2], m.color[3], a)
    love.graphics.printf(m.text, sx - 100, sy, 200, "center")
  end
  drawHUD(G)
end

return Play
