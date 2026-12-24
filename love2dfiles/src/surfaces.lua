-- Surface types. Zones in a level reference these by name.
--   grip  : sideways traction multiplier (low = slidey)
--   speed : top-speed multiplier
--   accel : acceleration multiplier
--   drag  : extra rolling resistance
--   dust / splash : spawn particles
-- Levels can add or override surfaces with a `surfaces = {...}` table.
return {
  asphalt = { color = { 0.22, 0.23, 0.26 }, grip = 1.00, speed = 1.00, accel = 1.00, drag = 0.25 },
  dirt    = { color = { 0.55, 0.42, 0.28 }, grip = 0.80, speed = 0.85, accel = 0.90, drag = 0.50, dust = true },
  grass   = { color = { 0.30, 0.52, 0.28 }, grip = 0.70, speed = 0.70, accel = 0.75, drag = 0.90 },
  sand    = { color = { 0.85, 0.76, 0.52 }, grip = 0.55, speed = 0.60, accel = 0.60, drag = 1.30, dust = true },
  mud     = { color = { 0.34, 0.24, 0.15 }, grip = 0.45, speed = 0.40, accel = 0.50, drag = 2.00, dust = true },
  ice     = { color = { 0.75, 0.90, 0.98 }, grip = 0.08, speed = 1.00, accel = 0.50, drag = 0.10 },
  water   = { color = { 0.20, 0.45, 0.75 }, grip = 0.35, speed = 0.35, accel = 0.50, drag = 1.80, splash = true },
}
