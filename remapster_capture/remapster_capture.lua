-- Records where NPCs, objects and idle monsters stand, in files on this computer. It sends nothing anywhere, and does nothing in
-- the game. README.md says more.
--
-- Windower 4 and Ashita v4 both start here. Each has a file of its own that reads the game, and capture_core.lua does the rest.

if windower then
    require('on_windower')
else
    require('on_ashita')
end
