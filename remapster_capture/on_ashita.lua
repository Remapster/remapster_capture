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
-- Ashita's own library. It has names of characters and accounts too, but only the server is asked for here.
local has_account, account = pcall(require, 'ffxi.account')

local IN_CUTSCENE = 4
local LOGGED_IN = 2
local FIXED_MODEL = 2 -- the type of what has one model, and not a face and clothes
local SHOWN, HIDDEN = 0x200, 0x4000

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
    if player:GetIsZoning() ~= 0 then return nil end
    if player:GetLoginStatus() ~= LOGGED_IN then return nil, true end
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
        zone = party:GetMemberZone(0), busy = all:GetStatus(me) == IN_CUTSCENE,
        me = { x = all:GetLocalPositionX(me), y = all:GetLocalPositionY(me), z = all:GetLocalPositionZ(me) },
        entities = entities, pets = pets, -- Ashita does not tell the map
    }
end

ashita.events.register('d3d_present', core.NAME .. '_present', function() capture:tick(os.clock(), read_game) end)

ashita.events.register('command', core.NAME .. '_command', function(e)
    local words = e.command:args()
    local first = (words[1] or ''):lower()
    if first ~= '/' .. core.COMMAND and first ~= '/' .. core.NAME then return end
    e.blocked = true
    table.remove(words, 1)
    capture:command(os.clock(), words)
end)

ashita.events.register('unload', core.NAME .. '_unload', function() capture:save() end)
