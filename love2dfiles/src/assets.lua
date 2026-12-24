-- Asset manager. Everything is OPTIONAL: if a file is missing the game falls back
-- to drawn placeholders / silence. Logical names map to files in assets/manifest.lua,
-- and each level can add or override entries with its own `assets = {...}` table.
local Assets = {
  manifest = { images = {}, sounds = {}, music = {} },
  images = {}, sounds = {}, musicPaths = {},
}

local imageCache, soundCache = {}, {}
local music

local function exists(path) return love.filesystem.getInfo(path, "file") ~= nil end

local function tryImage(path)
  if imageCache[path] ~= nil then return imageCache[path] or nil end
  local img
  if exists(path) then
    local ok, res = pcall(love.graphics.newImage, path)
    if ok then
      img = res
      img:setFilter("linear", "linear")
    else
      print("[assets] " .. path .. ": " .. tostring(res))
    end
  end
  imageCache[path] = img or false
  return img
end

local function trySource(path)
  if soundCache[path] ~= nil then return soundCache[path] or nil end
  local src
  if exists(path) then
    local ok, res = pcall(love.audio.newSource, path, "static")
    if ok then src = res else print("[assets] " .. path .. ": " .. tostring(res)) end
  end
  soundCache[path] = src or false
  return src
end

local function merged(over)
  local m = { images = {}, sounds = {}, music = {} }
  for _, set in ipairs({ Assets.manifest, over or {} }) do
    for _, group in ipairs({ "images", "sounds", "music" }) do
      for k, v in pairs(set[group] or {}) do m[group][k] = v end
    end
  end
  return m
end

function Assets.load()
  local chunk = love.filesystem.load("assets/manifest.lua")
  if chunk then
    local ok, m = pcall(chunk)
    if ok and type(m) == "table" then Assets.manifest = m end
  end
  Assets.useLevel(nil)
end

-- Rebuild the active asset set: base manifest + a level's overrides.
function Assets.useLevel(over)
  local m = merged(over)
  Assets.images, Assets.sounds, Assets.musicPaths = {}, {}, m.music
  for name, path in pairs(m.images) do Assets.images[name] = tryImage(path) end
  for name, path in pairs(m.sounds) do Assets.sounds[name] = trySource(path) end
end

function Assets.image(name) return Assets.images[name] end

-- Draws image `name` centered at x,y scaled to w x h (h defaults to keep aspect).
-- Returns false if the image doesn't exist so callers can draw a placeholder.
function Assets.drawSprite(name, x, y, rot, w, h, tint)
  local img = name and Assets.images[name]
  if not img then return false end
  local iw, ih = img:getDimensions()
  h = h or (w * ih / iw)
  if tint then love.graphics.setColor(tint) else love.graphics.setColor(1, 1, 1, 1) end
  love.graphics.draw(img, x, y, rot or 0, w / iw, h / ih, iw / 2, ih / 2)
  return true
end

function Assets.play(name, volume, pitch)
  local src = Assets.sounds[name]
  if not src then return end
  src = src:clone()
  src:setVolume(volume or 1)
  src:setPitch(pitch or 1)
  src:play()
end

-- Private looping instance (engine, pump). Caller play()/pause()/stop()s it.
function Assets.loop(name)
  local src = Assets.sounds[name]
  if not src then return nil end
  src = src:clone()
  src:setLooping(true)
  return src
end

function Assets.playMusic(name)
  if music then music:stop(); music = nil end
  local path = Assets.musicPaths and Assets.musicPaths[name]
  if not path or not exists(path) then return end
  local ok, src = pcall(love.audio.newSource, path, "stream")
  if ok then
    music = src
    music:setLooping(true)
    music:setVolume(0.5)
    music:play()
  end
end

return Assets
