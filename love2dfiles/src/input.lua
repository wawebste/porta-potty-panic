-- Keyboard + gamepad. Edit Input.keys to rebind.
local Input = {}

Input.keys = {
  accel     = { "w", "up" },
  brake     = { "s", "down" },
  left      = { "a", "left" },
  right     = { "d", "right" },
  handbrake = { "space" },
  pump      = { "e", "lshift" },
}

local function down(name)
  for _, k in ipairs(Input.keys[name]) do
    if love.keyboard.isDown(k) then return true end
  end
  return false
end

function Input.get()
  local throttle = (down("accel") and 1 or 0) - (down("brake") and 1 or 0)
  local steer = (down("right") and 1 or 0) - (down("left") and 1 or 0)
  local handbrake, pump = down("handbrake"), down("pump")

  local js = love.joystick.getJoysticks()[1]
  if js and js:isGamepad() then
    local lx = js:getGamepadAxis("leftx")
    if math.abs(lx) > 0.15 then steer = lx end
    local rt, lt = js:getGamepadAxis("triggerright"), js:getGamepadAxis("triggerleft")
    if rt > 0.05 or lt > 0.05 then throttle = rt - lt end
    handbrake = handbrake or js:isGamepadDown("b")
    pump = pump or js:isGamepadDown("a")
  end
  return { throttle = throttle, steer = steer, handbrake = handbrake, pump = pump }
end

return Input
