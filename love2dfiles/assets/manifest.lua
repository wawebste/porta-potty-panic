-- Logical asset name -> file path. Drop files at these paths to replace the
-- built-in placeholder art/silence. Missing files are fine.
--
-- Sprite conventions: images are drawn centered and scaled to the object's size.
-- The truck sprite should face RIGHT (+x). Any resolution works.
return {
  images = {
    truck    = "assets/images/truck.png",     -- faces right
    potty    = "assets/images/potty.png",
    depot    = "assets/images/depot.png",     -- stretched to the depot rectangle
    tree     = "assets/images/tree.png",
    rock     = "assets/images/rock.png",
    building = "assets/images/building.png",  -- stretched to the building rectangle
    wall     = "assets/images/wall.png",
  },
  sounds = {
    engine   = "assets/sounds/engine.ogg",    -- loops; pitch follows speed
    pump     = "assets/sounds/pump.ogg",      -- loops while pumping
    horn     = "assets/sounds/horn.ogg",
    crash    = "assets/sounds/crash.ogg",
    done     = "assets/sounds/done.ogg",      -- potty serviced / level complete
    overflow = "assets/sounds/overflow.ogg",  -- potty overflowed / level failed
  },
  music = {
    menu = "assets/music/menu.ogg",
    game = "assets/music/game.ogg",
  },
}
