-- Tiny state machine + save data. States live in src/states/ and receive `Game`
-- as their first argument: enter(G, ...), update(G, dt), draw(G), keypressed(G, key), leave(G)
local U = require("src.util")
local Assets = require("src.assets")
local LevelLoader = require("src.levelloader")

local Game = { states = {}, current = nil, scores = {}, levels = {}, levelErrors = {} }

local function loadScores()
  if love.filesystem.getInfo("scores.lua") then
    local chunk = love.filesystem.load("scores.lua")
    if chunk then
      local ok, t = pcall(chunk)
      if ok and type(t) == "table" then return t end
    end
  end
  return {}
end

-- Returns true when `score` is a new personal best for that level.
function Game.saveScore(path, score)
  score = math.floor(score)
  if Game.scores[path] == nil or score > Game.scores[path] then
    Game.scores[path] = score
    love.filesystem.write("scores.lua", U.serializeScores(Game.scores))
    return true
  end
  return false
end

function Game.rescanLevels()
  Game.levels, Game.levelErrors = LevelLoader.list()
end

function Game.load()
  Game.fonts = {
    small = love.graphics.newFont(14),
    medium = love.graphics.newFont(22),
    big = love.graphics.newFont(56),
  }
  Assets.load()
  Game.scores = loadScores()
  Game.rescanLevels()
  for _, name in ipairs({ "menu", "play", "result" }) do
    Game.states[name] = require("src.states." .. name)
  end
  Game.switch("menu")
end

function Game.switch(name, ...)
  local old = Game.current
  if old and old.leave then old.leave(Game) end
  Game.current = Game.states[name]
  if Game.current.enter then Game.current.enter(Game, ...) end
end

function Game.update(dt)
  local s = Game.current
  if s and s.update then s.update(Game, dt) end
end

function Game.draw()
  local s = Game.current
  if s and s.draw then s.draw(Game) end
end

function Game.keypressed(key)
  local s = Game.current
  if s and s.keypressed then s.keypressed(Game, key) end
end

return Game
