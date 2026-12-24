local Assets = require("src.assets")

local Menu = { sel = 1 }

function Menu.enter(G)
  G.rescanLevels()
  if Menu.sel > #G.levels then Menu.sel = 1 end
  Assets.useLevel(nil)
  Assets.playMusic("menu")
end

function Menu.draw(G)
  local w, h = love.graphics.getDimensions()
  local f = G.fonts
  love.graphics.clear(0.13, 0.16, 0.2)

  love.graphics.setColor(0.95, 0.78, 0.15)
  love.graphics.setFont(f.big)
  love.graphics.printf("PORTA POTTY PANIC", 0, 40, w, "center")
  love.graphics.setColor(0.7, 0.8, 0.9)
  love.graphics.setFont(f.medium)
  love.graphics.printf("Pump the porta-potties before they overflow!", 0, 110, w, "center")

  local y = 180
  if #G.levels == 0 then
    love.graphics.setColor(1, 0.5, 0.4)
    love.graphics.printf("No valid levels found in levels/ (see console for errors)", 0, y, w, "center")
  end
  for i, lvl in ipairs(G.levels) do
    local selected = i == Menu.sel
    love.graphics.setColor(selected and { 1, 1, 1 } or { 0.55, 0.62, 0.7 })
    love.graphics.setFont(f.medium)
    love.graphics.printf((selected and "> " or "  ") .. lvl.name, w / 2 - 300, y, 420, "left")
    love.graphics.setFont(f.small)
    local best = G.scores[lvl.path]
    love.graphics.printf(lvl.potties .. " toilets" .. (best and ("   best " .. best) or ""), w / 2 + 130, y + 5, 200, "right")
    if selected and lvl.description ~= "" then
      love.graphics.setColor(0.6, 0.7, 0.8)
      love.graphics.printf(lvl.description, w / 2 - 280, y + 28, 560, "left")
      y = y + 22
    end
    y = y + 40
  end

  love.graphics.setFont(f.small)
  love.graphics.setColor(0.6, 0.68, 0.75)
  love.graphics.printf(
    "W/S or arrows: drive   A/D: steer   Space: handbrake   E (hold): pump / dump   H: horn   P: pause   R: restart\n" ..
    "In game: C chase camera on/off (on by default)   T tilt-shift on/off\n" ..
    "Up/Down + Enter: choose level     F5: rescan levels     F: open mods folder     Esc: quit",
    0, h - 84, w, "center")
end

function Menu.keypressed(G, key)
  local n = #G.levels
  if key == "up" and n > 0 then Menu.sel = (Menu.sel - 2) % n + 1
  elseif key == "down" and n > 0 then Menu.sel = Menu.sel % n + 1
  elseif (key == "return" or key == "space") and n > 0 then G.switch("play", G.levels[Menu.sel].path)
  elseif key == "f5" then G.rescanLevels()
  elseif key == "f" then love.system.openURL("file://" .. love.filesystem.getSaveDirectory())
  elseif key == "escape" then love.event.quit() end
end

return Menu
