-- The part for Windower 4: hands the core what the game shows. It only reads.

local texts = require('texts')
local core = require('capture_core')

_addon.name = core.NAME
_addon.author = 'Akaden'
_addon.version = core.VERSION
_addon.commands = { core.COMMAND, core.NAME }

local IN_CUTSCENE = 4

local capture = core.new({
    dir = windower.addon_path .. 'data/',
    loader = 'Windower 4',
    slash = '//',
    list = windower.get_dir,
    make_dir = windower.create_dir,
    say = function(line) windower.add_to_chat(207, '[' .. core.NAME .. '] ' .. line) end,
})

-- The game keeps the floor under the last thing it was asked about, so now and then the number can be that of another one.
local function map_of(e)
    local map = windower.ffxi.get_map_data(e.index)
    return type(map) == 'number' and map or nil
end

local function read_game()
    local info = windower.ffxi.get_info()
    if not info.logged_in then return nil, true end
    local me = windower.ffxi.get_mob_by_target('me')
    if not me then return nil end
    local entities, pets = {}, {}
    for index, m in pairs(windower.ffxi.get_mob_array()) do
        if m.pet_index then pets[m.pet_index] = true end
        if m.charmed then pets[index] = true end
        entities[#entities + 1] = {
            index = index, id = m.id, name = m.name or '', spawn_type = m.spawn_type,
            x = m.x, y = m.y, z = m.z, -- x is east, y is north, z is the height
            hpp = m.hpp or 0, status = m.status, claim = m.claim_id or 0, visible = m.valid_target,
            -- People have a list of what they wear here. Anything else has the one number of its model.
            model = m.models and #m.models == 1 and m.models[1] or nil,
        }
    end
    return {
        world = info.server, -- the number of the server
        zone = info.zone, busy = me.status == IN_CUTSCENE,
        me = { index = me.index, x = me.x, y = me.y, z = me.z },
        entities = entities, pets = pets, map_of = map_of,
    }
end

local box = texts.new('', { bg = { alpha = 160 }, padding = 4, text = { stroke = { width = 1 } } })
texts.register_event(box, 'drag', function(_, x, y) capture:move(x, y) end)

local drawn
local function draw()
    if capture.box == drawn then return end
    drawn = capture.box
    box:visible(drawn ~= nil)
    if not drawn then return end
    local screen = windower.get_windower_settings()
    local x, y, size = capture:place(screen.ui_x_res, screen.ui_y_res)
    box:pos(x, y)
    box:size(size)
    box:text(drawn)
end

windower.register_event('prerender', function()
    capture:tick(os.clock(), read_game)
    draw()
end)
windower.register_event('addon command', function(...) capture:command(os.clock(), { ... }) end)
windower.register_event('unload', function() capture:save() end)
