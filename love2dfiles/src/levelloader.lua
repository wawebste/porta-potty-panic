-- Finds every levels/*.lua (game folder + save folder are merged by love.filesystem).
-- Files starting with "_" are ignored (templates, work in progress).
local Level = require("src.level")

local M = {}

function M.list()
  local out, errors, seen = {}, {}, {}
  for _, f in ipairs(love.filesystem.getDirectoryItems("levels")) do
    if f:match("%.lua$") and not f:match("^_") and not seen[f] then
      seen[f] = true
      local path = "levels/" .. f
      local lvl, err = Level.load(path)
      if lvl then
        out[#out + 1] = { path = path, name = lvl.name, description = lvl.description,
                          order = lvl.raw.order or 100, potties = #lvl.pottys }
      else
        print("[levels] " .. path .. ": " .. tostring(err))
        errors[#errors + 1] = path .. ": " .. tostring(err)
      end
    end
  end
  table.sort(out, function(a, b)
    if a.order ~= b.order then return a.order < b.order end
    return a.path < b.path
  end)
  return out, errors
end

return M
