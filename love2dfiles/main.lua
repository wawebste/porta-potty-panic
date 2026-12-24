local Game = require("src.game")

function love.load()
  -- These folders in the save directory are merged with the game's own,
  -- so players can drop in levels/assets without touching the game files.
  love.filesystem.createDirectory("levels")
  love.filesystem.createDirectory("assets")
  Game.load()
end

function love.update(dt) Game.update(math.min(dt, 1 / 30)) end
function love.draw() Game.draw() end
function love.keypressed(key) Game.keypressed(key) end
