-- The hotspot's state, read from the system once a second, so it's right however the hotspot was
-- started, stopped or died. Hidden when it's off.
-- (tests/hotspot.sh runs this file with plain Lua, so no Luau-only syntax.)

local ap0 = "/sys/class/net/ap0"
-- ~/.local/bin/hotspot has this folder while it runs, with "waiting" in it when there is no Wi-Fi
local service = noctalia.getenv("XDG_RUNTIME_DIR") .. "/hotspot"

function update()
  local on = noctalia.readFile(ap0 .. "/operstate") == "up\n"
  if on then
    barWidget.setGlyph("access-point")
    barWidget.setGlyphColor("primary")
    barWidget.setTooltip("Hotspot is on")
  elseif noctalia.fileExists(service .. "/waiting") then
    barWidget.setGlyph("access-point-off")
    barWidget.setGlyphColor("error")
    barWidget.setTooltip("Hotspot is waiting for the Wi-Fi")
  else
    barWidget.setGlyph("loader-2")
    barWidget.setGlyphColor("on_surface")
    barWidget.setTooltip("Hotspot is starting or stopping")
  end
  barWidget.setVisible(on or noctalia.fileExists(service) or noctalia.fileExists(ap0))
end

noctalia.setUpdateInterval(1000)
update()
