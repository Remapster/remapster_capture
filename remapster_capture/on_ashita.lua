-- The part for Ashita v4: hands the core what the game shows. It only reads.

local core = require('capture_core')

addon.name = core.NAME
addon.author = 'Akaden'
addon.version = core.VERSION
addon.desc = 'Records where NPCs, objects and idle monsters stand, for the maps of Remapster.'
addon.link = 'https://github.com/Remapster/remapster_capture'

require('common')
local bit = require('bit')
local chat = require('chat')
local fonts = require('fonts')
local imgui = require('imgui')
-- Ashita's own library. It has names of characters and accounts too, but only the server is asked for here.
local has_account, account = pcall(require, 'ffxi.account')

local IN_CUTSCENE = 4
local LOGGED_OUT, LOGGED_IN = 0, 2 -- it is 1 on the way into the game, and while the zone changes
local FIXED_MODEL = 2 -- the type of what has one model, and not a face and clothes
local SHOWN, HIDDEN = 0x200, 0x4000
local MOUSE_MOVE, LEFT_DOWN, LEFT_UP = 0x200, 0x201, 0x202

local capture = core.new({
    dir = AshitaCore:GetInstallPath():gsub('[/\\]*$', '') .. '/config/addons/' .. core.NAME .. '/',
    loader = 'Ashita 4',
    slash = '/',
    list = function(folder) return ashita.fs.get_dir(folder, '.*', false) end, -- without a pattern it finds nothing
    make_dir = ashita.fs.create_directory,
    say = function(line) print(chat.header(core.NAME):append(chat.message(line))) end,
})

local function read_game()
    local memory = AshitaCore:GetMemoryManager()
    local all, party, player = memory:GetEntity(), memory:GetParty(), memory:GetPlayer()
    local me = party:GetMemberTargetIndex(0)
    local login = player:GetLoginStatus()
    if login ~= LOGGED_IN or player:GetIsZoning() ~= 0 then return nil, login == LOGGED_OUT end
    if me == 0 or all:GetRawEntity(me) == nil then return nil end
    local entities, pets = {}, {}
    for index = 0, all:GetEntityMapSize() - 1 do
        if all:GetRawEntity(index) ~= nil then
            pets[all:GetPetTargetIndex(index)] = true
            local shown = all:GetRenderFlags0(index)
            entities[#entities + 1] = {
                index = index, id = all:GetServerId(index), name = all:GetName(index) or '', spawn_type = all:GetSpawnFlags(index),
                -- x is east, y is north, z is the height
                x = all:GetLocalPositionX(index), y = all:GetLocalPositionY(index), z = all:GetLocalPositionZ(index),
                hpp = all:GetHPPercent(index), status = all:GetStatus(index), claim = all:GetClaimStatus(index),
                visible = bit.band(shown, SHOWN) ~= 0 and bit.band(shown, HIDDEN) == 0,
                model = all:GetType(index) == FIXED_MODEL and all:GetLookHair(index) or nil,
            }
        end
    end
    local character = has_account and account.get_selected_character_index()
    return {
        world = has_account
            and core.world_of_lobby(account.get_login_world_id(character), account.get_login_world_name(character)) or nil,
        zone = party:GetMemberZone(0),
        busy = all:GetStatusServer(me) == IN_CUTSCENE or all:GetStatus(me) == IN_CUTSCENE, -- the second can be late
        me = { x = all:GetLocalPositionX(me), y = all:GetLocalPositionY(me), z = all:GetLocalPositionZ(me) },
        entities = entities, pets = pets, -- Ashita does not tell the map
    }
end

local box = fonts.new({
    visible = false, locked = true, color = 0xFFFFFFFF, color_outline = 0xFF000000, padding = 4, background = { visible = true, color = 0xA0000000 },
})

local drawn
local function draw()
    if capture.box == drawn then return end
    drawn = capture.box
    box.visible = drawn ~= nil
    if not drawn then return end
    local screen = imgui.GetIO().DisplaySize
    box.position_x, box.position_y, box.font_height = capture:place(screen.x, screen.y)
    box.text = drawn
end

-- Dragging, as in Windower. Ashita's own way needs the Shift key, which nobody would guess.
local held_x, held_y -- where on the box the mouse holds it
ashita.events.register('mouse', core.NAME .. '_mouse', function(e)
    if e.message == LEFT_DOWN and drawn and not e.blocked and box:hit_test(e.x, e.y) then
        held_x, held_y = e.x - box.position_x, e.y - box.position_y
    elseif held_x and e.message == MOUSE_MOVE then
        box.position_x, box.position_y = e.x - held_x, e.y - held_y
    elseif held_x and e.message == LEFT_UP then
        held_x = nil
        capture:move(box.position_x, box.position_y)
    else
        return
    end
    e.blocked = true -- else the game turns the camera
end)

ashita.events.register('d3d_present', core.NAME .. '_present', function()
    capture:tick(os.clock(), read_game)
    draw()
end)

ashita.events.register('command', core.NAME .. '_command', function(e)
    local words = e.command:args()
    local first = (words[1] or ''):lower()
    if first ~= '/' .. core.COMMAND and first ~= '/' .. core.NAME then return end
    e.blocked = true
    table.remove(words, 1)
    capture:command(os.clock(), words)
end)

ashita.events.register('unload', core.NAME .. '_unload', function()
    capture:save()
    box:destroy()
end)
