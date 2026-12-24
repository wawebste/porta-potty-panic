local Result = {}

local TITLES = {
  complete = "ROUTE COMPLETE!",
  timeout = "TIME'S UP",
  wrecked = "TRUCK WRECKED",
}

function Result.enter(G, data)
  Result.data = data
  Result.stars = 0
  for i, threshold in ipairs(data.starThresholds) do
    if data.score >= threshold then Result.stars = i end
  end
  Result.newBest = G.saveScore(data.path, data.score)
  Result.best = G.scores[data.path]
end

function Result.draw(G)
  local w, h = love.graphics.getDimensions()
  local d, f = Result.data, G.fonts
  love.graphics.clear(0.12, 0.14, 0.18)

  love.graphics.setFont(f.big)
  love.graphics.setColor(d.outcome == "complete" and { 0.4, 1, 0.5 } or { 1, 0.45, 0.4 })
  love.graphics.printf(TITLES[d.outcome] or "DONE", 0, 60, w, "center")

  love.graphics.setFont(f.medium)
  love.graphics.setColor(0.7, 0.8, 0.9)
  love.graphics.printf(d.name, 0, 130, w, "center")

  local stars = ""
  for i = 1, #d.starThresholds do stars = stars .. (i <= Result.stars and "* " or "- ") end
  love.graphics.setColor(1, 0.85, 0.2)
  love.graphics.printf(stars, 0, 175, w, "center")

  love.graphics.setColor(1, 1, 1)
  local s = d.stats
  local lines = {
    "Toilets serviced:  " .. s.serviced,
    "Overflowed:        " .. s.overflow,
    "Tipped over:       " .. s.tipped,
    "Time bonus:        " .. (s.timeBonus or 0),
    "",
    "SCORE  " .. math.floor(d.score) .. (Result.newBest and "   NEW BEST!" or ("   (best " .. (Result.best or 0) .. ")")),
  }
  love.graphics.printf(table.concat(lines, "\n"), w / 2 - 200, 240, 400, "left")

  love.graphics.setFont(f.small)
  love.graphics.setColor(0.6, 0.68, 0.75)
  love.graphics.printf("Enter / R: retry      N: next level      Esc: menu", 0, h - 60, w, "center")
end

function Result.keypressed(G, key)
  if key == "return" or key == "r" then
    G.switch("play", Result.data.path)
  elseif key == "n" then
    for i, lvl in ipairs(G.levels) do
      if lvl.path == Result.data.path then
        local nxt = G.levels[i % #G.levels + 1]
        return G.switch("play", nxt.path)
      end
    end
    G.switch("menu")
  elseif key == "escape" then
    G.switch("menu")
  end
end

return Result
