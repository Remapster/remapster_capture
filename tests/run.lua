-- Tests of the core outside the game. From the repository's root, with either Lua:
--   lua5.1 tests/run.lua
--   luajit tests/run.lua
package.path = 'remapster_capture/?.lua;' .. package.path
local core = require('capture_core')

local tests = {}
local function test(name, run) tests[#tests + 1] = { name = name, run = run } end

local function eq(got, wanted, what)
    if got ~= wanted then
        error(('%s: expected %s, got %s'):format(what or 'value', tostring(wanted), tostring(got)), 2)
    end
end

local function read(path)
    local file = io.open(path, 'rb')
    if not file then return nil end
    local text = file:read('*a')
    file:close()
    return text
end

local function write(path, text)
    local file = assert(io.open(path, 'wb'))
    file:write(text)
    file:close()
end

local function list(dir)
    local names = {}
    local pipe = io.popen('ls "' .. dir .. '" 2>/dev/null')
    for name in pipe:lines() do names[#names + 1] = name end
    pipe:close()
    return names
end

-- ------------------------------------------------------------------------------------------------ a small game

local ZONE = 100
local function id_of(index, zone) return 0x1000000 + (zone or ZONE) * 0x1000 + index end

local function monster(index, fields)
    local e = { index = index, id = id_of(index), name = 'Wild Rabbit', spawn_type = 16, x = 10, y = 20, z = -5, hpp = 100,
        status = 0, claim = 0, visible = true, model = 268 }
    for k, v in pairs(fields or {}) do e[k] = v end
    return e
end

local function npc(index, name, fields)
    local e = monster(index, { name = name, spawn_type = 2, model = 51 })
    for k, v in pairs(fields or {}) do e[k] = v end
    return e
end

local RECORDING = 'Recording on Asura. /x/rcap off stops it, /x/rcap missing shows what is still missing here.'

local WANTED = { names = { 'Home Point #1', '???' }, patterns = { '^Waypoint' }, ids = { id_of(77) } }

-- A capture in a folder of its own, with a clock and a game that the test moves on.
local function start(dir, wanted, missing)
    if not dir then
        dir = os.tmpname()
        os.remove(dir)
        os.execute('mkdir -p "' .. dir .. '"')
        dir = dir .. '/'
    end
    local t = { dir = dir, said = {}, now = 0 }
    t.game = { world = 31, zone = ZONE, me = { x = 1, y = 2, z = 3 }, pets = {}, entities = {} }
    t.capture = core.new({
        dir = dir, loader = 'Test', slash = '/x/', version = '9.9', wanted = wanted or WANTED, missing = missing or {},
        list = list,
        make_dir = function(path) os.execute('mkdir -p "' .. path .. '"') end,
        say = function(line) t.said[#t.said + 1] = line end,
    })
    -- Lets so many seconds of the game go by, with these entities in it.
    function t.play(seconds, entities)
        if entities then t.game.entities = entities end
        local stop = t.now + seconds
        while t.now < stop do
            t.now = t.now + 0.5
            t.capture:tick(t.now, function() return t.game, t.title end)
        end
    end
    function t.command(...) t.capture:command(t.now, { ... }) end
    -- Everything stored so far, read back from the files as a player would find them.
    function t.records()
        t.capture:save()
        local out = {}
        for line in (read(dir .. 'new.txt') or ''):gmatch('[^\n]+') do
            if line:sub(1, 1) ~= '#' then out[#out + 1] = line end
        end
        return out
    end
    function t.heard(what)
        local n = 0
        for _, line in ipairs(t.said) do
            if line:find(what, 1, true) then n = n + 1 end
        end
        return n
    end
    return t
end

-- ------------------------------------------------------------------------------------------------ what is recorded

test('an idle monster is recorded once, with all its fields', function()
    local t = start()
    t.play(10, { monster(5) })
    local r = t.records()
    eq(#r, 1)
    local time = r[1]:match('\t([^\t]*)$')
    eq(r[1], table.concat({ 'monster', 100, id_of(5), 'Wild Rabbit', '10.000', '20.000', '-5.000', '', 268, time }, '\t'))
    eq(time:find('^%d%d%d%d%-%d%d%-%d%dT%d%d:%d%d:%d%dZ$'), 1, 'time')
end)

test('a map number is asked for only when something is recorded', function()
    local t, asked = start(), 0
    t.game.map_of = function() asked = asked + 1; return 3 end
    t.play(10, { monster(5), npc(6, 'Nobody') })
    eq(asked, 1)
    eq(core.parse(t.records()[1]).map, 3)
end)

test('NPCs and objects are recorded by name, pattern or id, and no others', function()
    local t = start()
    t.play(5, { npc(1, 'Home Point #1'), npc(2, 'Waypoint'), npc(77, 'Whoever'), npc(4, 'Faustin'), npc(5, '???', { spawn_type = 34 }) })
    local kinds = {}
    for _, line in ipairs(t.records()) do
        local r = core.parse(line)
        kinds[r.name] = r.kind
    end
    eq(kinds['Home Point #1'], 'npc')
    eq(kinds['Waypoint'], 'npc')
    eq(kinds['Whoever'], 'npc')
    eq(kinds['???'], 'object')
    eq(kinds['Faustin'], nil)
end)

test('players, trusts, pets and one\'s own character are never recorded', function()
    local t = start(nil, { names = { 'Playername' }, patterns = { '.' }, ids = { 1234 } })
    local entities = {
        monster(0x400, { id = 1234, name = 'Playername', spawn_type = 1 }),
        monster(0x401, { id = 1235, name = 'Playername', spawn_type = 9 }),
        monster(0x402, { id = 1236, name = 'Playername', spawn_type = 13 }),
        monster(0x700, { name = 'Shantotto', spawn_type = 14 }),
        monster(0x701, { name = 'Carbuncle', spawn_type = 2 }),
        monster(0x702, { name = 'CrabFamiliar', spawn_type = 16 }),
        -- A player in a slot or with a type that is not theirs is still no thing of the zone.
        monster(0x403, { id = 1237, name = 'Playername', spawn_type = 16 }),
        monster(9, { id = 1238, name = 'Playername', spawn_type = 2 }),
        monster(10, { name = 'Playername', spawn_type = 1 }),
        -- A charmed monster keeps its slot.
        monster(11, { name = 'Sheep' }),
    }
    t.game.pets[11] = true
    t.play(30, entities)
    eq(#t.records(), 0)
    t.command('status')
    t.command('mark', 'here')
    eq(#t.records(), 1, 'only the mark')
    eq((read(t.dir .. 'new.txt')):find('Playername', 1, true), nil)
end)

test('slots that are empty, left over from another zone or without a position are not recorded', function()
    local t = start()
    t.play(10, {
        monster(1, { spawn_type = 0 }),
        monster(2, { id = id_of(2, 101) }),
        monster(3, { x = 0, y = 0, z = 0 }),
        monster(4, { x = 0 / 0 }),
        monster(8, { y = false }),
        monster(5, { visible = false }),
        monster(6, { hpp = 0 }),
        monster(7, { spawn_type = 130 }),
    })
    eq(#t.records(), 0)
end)

test('nothing is recorded in the first moments, in a cutscene or while zoning', function()
    local t = start()
    t.play(1, { monster(1) })
    eq(#t.records(), 0, 'too early')
    t.game.busy = true
    t.play(20)
    eq(#t.records(), 0, 'cutscene')
    t.game.busy = false
    t.play(1)
    eq(#t.records(), 0, 'just after it')
    t.play(5)
    eq(#t.records(), 1, 'later')
end)

-- ------------------------------------------------------------------------------------------------ the 1-yalm rule

test('another position of the same one is stored only more than a yalm away from all, height included', function()
    local t = start()
    local function appear(x, y, z)
        t.play(5, { monster(5, { x = x, y = y, z = z }) })
        t.play(core.GONE + 5, {})
    end
    appear(10, 20, -5)
    appear(10.6, 20.6, -5)
    eq(#t.records(), 1, 'within a yalm')
    appear(10, 20, -6.5)
    eq(#t.records(), 2, 'higher up')
    appear(12, 20, -5)
    eq(#t.records(), 3, 'to the side')
    appear(11.5, 20, -5)
    eq(#t.records(), 3, 'near one of the older ones')
end)

test('another id or another name at the same spot is somebody else', function()
    local t = start()
    t.play(5, { monster(5), monster(6) })
    t.play(core.GONE + 5, {})
    t.play(5, { monster(5, { name = 'Forest Hare' }) })
    eq(#t.records(), 3)
end)

test('one that walks leaves one position each time it appears, not a trail', function()
    local t = start()
    for step = 1, 60 do
        t.play(1, { monster(5, { x = step * 3 }), npc(2, 'Waypoint', { x = step * 3 }) })
    end
    eq(#t.records(), 2)
    t.play(core.GONE / 2, {})
    t.play(5, { monster(5, { x = 300 }) })
    eq(#t.records(), 2, 'out of sight for a moment only')
    t.play(core.GONE + 5, {})
    t.play(5, { monster(5, { x = 300 }) })
    eq(#t.records(), 3, 'a new appearance')
end)

-- ------------------------------------------------------------------------------------------------ monsters after a fight

for what, fields in pairs({ fighting = { status = 1 }, claimed = { claim = 1234 }, hurt = { hpp = 99 } }) do
    test('a monster once seen ' .. what .. ' is ignored, also when it comes back into sight', function()
        local t = start()
        t.play(1, { monster(5, fields) })
        t.play(30, { monster(5) })
        t.play(core.GONE + 5, {})
        t.play(30, { monster(5, { x = 50 }) })
        t.play(core.GONE + 5, { monster(5, { visible = false }) })
        t.play(30, { monster(5, { x = 90 }) })
        eq(#t.records(), 0)
    end)
end

test('a fight counts also when the monster is out of sight', function()
    local t = start()
    t.play(1, { monster(5, { status = 1, visible = false }) })
    t.play(30, { monster(5) })
    eq(#t.records(), 0)
end)

test('a monster that died and appears again counts as new', function()
    local t = start()
    t.play(1, { monster(5, { status = 1, claim = 1234, hpp = 40 }) })
    t.play(5, { monster(5, { status = 3, claim = 1234, hpp = 0 }) })
    t.play(5, { monster(5, { status = 3, claim = 1234, hpp = 0, visible = false }) })
    eq(#t.records(), 0, 'the corpse')
    t.play(5, { monster(5, { x = 60 }) })
    eq(#t.records(), 1, 'the next one')
end)

test('an empty slot is no death', function()
    local t = start()
    t.play(1, { monster(5, { status = 1 }) })
    t.play(5, { monster(5, { status = 0, hpp = 0 }) })
    t.play(30, { monster(5) })
    eq(#t.records(), 0)
end)

test('a charmed monster is ignored after it is let go', function()
    local t = start()
    t.game.pets[5] = true
    t.play(5, { monster(5) })
    t.game.pets = {}
    t.play(30)
    eq(#t.records(), 0)
end)

test('a fight is remembered through a change of zone', function()
    local t = start()
    t.play(1, { monster(5, { status = 1 }) })
    t.game.zone = 101
    t.play(100, {})
    t.game.zone = ZONE
    t.play(10, { monster(5) })
    eq(#t.records(), 0)
end)

test('a fight during a cutscene counts, and a cutscene is no absence', function()
    local t = start()
    t.play(5, { monster(6) })
    t.game.busy = true
    t.play(core.GONE + 10, { monster(5, { status = 1, claim = 1 }), monster(6, { x = 40 }) })
    t.game.busy = false
    t.play(20, { monster(5), monster(6, { x = 40 }) })
    eq(#t.records(), 1)
end)

-- ------------------------------------------------------------------------------------------------ retail only

test('nothing is recorded when the server is not surely a retail one, and it is said once', function()
    for _, world in ipairs({ 'none', 0, 100, 127, -96 }) do
        local t = start()
        t.game.world = tonumber(world)
        t.play(100, { monster(5), npc(1, 'Home Point #1') })
        t.command('mark', 'a note')
        eq(#t.records(), 0, 'stored on ' .. world)
        eq(t.heard('Not recording: this is not surely a retail server.'), 1, 'said')
    end
end)

test('the lobby has other numbers for the worlds, and there the name has to fit too', function()
    eq(core.world_of_lobby(127, 'Asura'), 31)
    eq(core.world_of_lobby(100, 'Bahamut'), 4)
    for _, lobby in ipairs({ { 31, 'Asura' }, { 0, 'Asura' }, { 0, 'LandSandBoat' }, { 0, '' }, { 96, '' }, { 127, 'Bahamut' },
        { 127, 'LandSandBoat' }, { 127, '' }, { 127 }, { nil, 'Asura' }, {} }) do
        eq(core.world_of_lobby(lobby[1], lobby[2]), nil, tostring(lobby[1]) .. ' ' .. tostring(lobby[2]))
    end
end)

test('the head of the file says format, addon, loader and server, and a change of server is written down', function()
    local t = start()
    t.play(5, { monster(5) })
    t.game.world = 28
    t.play(5, { monster(6) })
    t.records()
    local text = read(t.dir .. 'new.txt')
    eq(text:find('# format: remapster-capture/2\n', 1, true) ~= nil, true, 'format')
    eq(text:find('# addon: remapster_capture 9.9\n', 1, true) ~= nil, true, 'addon')
    eq(text:find('# loader: Test\n', 1, true) ~= nil, true, 'loader')
    local first, second = text:find('# server: 31 Asura\n', 1, true), text:find('# server: 28 Bismarck\n', 1, true)
    eq(first and second and first < second, true, 'servers')
end)

-- ------------------------------------------------------------------------------------------------ the first line, off and on

test('it says once for each load or login that it records, not for each zone', function()
    local t = start()
    local function recording() return t.heard(RECORDING) end
    local game = t.game
    t.game, t.title = nil, true
    t.play(5)
    eq(#t.said, 0, 'at the title')
    t.game, t.title = game, nil
    t.game.busy = true
    t.play(5)
    eq(#t.said, 0, 'in a cutscene')
    t.game.busy = false
    t.play(5)
    eq(recording(), 1, 'logged in')
    for zone = 101, 103 do
        t.game = nil
        t.play(5)
        t.game = game
        t.game.zone = zone
        t.play(5)
    end
    eq(recording(), 1, 'other zones')
    t.game, t.title = nil, true
    t.play(5)
    t.game, t.title = game, nil
    t.play(5)
    eq(recording(), 2, 'logged in again')
    eq(#t.said, 2, 'nothing else')
end)

test('without a retail server it says only that', function()
    local t = start()
    t.game.world = 0
    t.play(100, { monster(5) })
    eq(#t.said, 1)
    eq(t.said[1], 'Not recording: this is not surely a retail server.')
    t.command('on')
    eq(t.said[2], t.said[1], 'on does not help')
    t.command('off')
    eq(t.said[3], t.said[1], 'off')
end)

test('off stores nothing, on starts again', function()
    local t = start()
    local off = 'Not recording: you turned it off. /x/rcap on starts it.'
    t.play(5, { monster(5) })
    t.command('off')
    eq(t.said[#t.said], off)
    t.command('mark', 'a note')
    eq(t.said[#t.said], 'Not marked: you turned it off. /x/rcap on starts it.')
    t.play(100, { monster(6), npc(1, 'Home Point #1') })
    eq(#t.records(), 1, 'while off')
    t.command('status')
    eq(t.heard(off), 2)
    t.command('pack')
    eq(t.heard('Packed 1 positions'), 1)
    t.command('on')
    eq(t.said[#t.said], RECORDING)
    t.play(5)
    eq(#t.records(), 2, 'on again')
end)

test('a fight while it is off counts', function()
    local t = start()
    t.play(1, {})
    t.command('off')
    t.play(5, { monster(5, { status = 1, claim = 1, hpp = 50 }), monster(6) })
    t.play(5, { monster(5), monster(6) })
    t.command('on')
    t.play(10)
    eq(#t.records(), 1, 'only the other one')
end)

test('off holds for another character, and is over with the next load', function()
    local t = start()
    t.play(5, {})
    t.command('off')
    local game = t.game
    t.game, t.title = nil, true
    t.play(5)
    t.game, t.title = game, nil
    t.play(10, { monster(5) })
    eq(#t.records(), 0)
    eq(t.heard('you turned it off'), 2, 'said again after the login')
    eq(t.heard('Recording'), 1)
    local again = start(t.dir)
    again.play(5, { monster(5) })
    eq(#again.records(), 1)
end)

-- ------------------------------------------------------------------------------------------------ what is missing

local MISSING = {
    [ZONE] = { zone = 'West Ronfaure', { 'Home Point #1', 1 }, { 'Waypoint', 3 } },
    [101] = { zone = 'East Ronfaure', { 'Home Point #1', 1 } },
}
local HINT = '\n/x/rcap missing hides this'

-- With the box on, as the player left it.
local function with_list(dir, missing)
    local t = start(dir, nil, missing or MISSING)
    if not dir then t.capture.settings.missing, t.capture.changed = 'on', true end
    return t
end

test('there is no box until it is switched on, and the first line tells of it', function()
    local t = start(nil, nil, MISSING)
    t.play(5, { npc(1, 'Home Point #1') })
    eq(t.capture.box, nil)
    eq(table.concat(t.said, '|'), RECORDING)
    t.command('missing')
    eq(t.capture.box, 'West Ronfaure: 1 of 4 recorded. Still missing:\nWaypoint (3)' .. HINT)
    t.capture:save()
    t = start(t.dir, nil, MISSING)
    t.play(1, {})
    eq(t.capture.box ~= nil, true, 'after a load')
    eq(table.concat(t.said, '|'), 'Recording on Asura. /x/rcap off stops it.')
end)

test('the box says what is missing, and what is recorded goes from it', function()
    local t = with_list()
    t.play(1, {})
    eq(t.capture.box, 'West Ronfaure: 0 of 4 recorded. Still missing:\nHome Point #1\nWaypoint (3)' .. HINT)
    t.play(5, { npc(1, 'Home Point #1'), npc(2, 'Waypoint', { x = 50 }) })
    eq(t.capture.box, 'West Ronfaure: 2 of 4 recorded. Still missing:\nWaypoint (2)' .. HINT)
    t.command('pack')
    t = with_list(t.dir)
    t.play(1, {})
    eq(t.capture.box, 'West Ronfaure: 2 of 4 recorded. Still missing:\nWaypoint (2)' .. HINT, 'from the archive')
end)

test('a complete zone has no box, and it is said once', function()
    local t = with_list()
    t.play(5, { npc(1, 'Home Point #1'), npc(2, 'Waypoint', { x = 50 }), npc(3, 'Waypoint', { x = 60 }) })
    eq(t.heard('West Ronfaure'), 0)
    t.play(5, { npc(4, 'Waypoint', { x = 70 }), npc(5, 'Waypoint', { x = 80 }) })
    eq(t.capture.box, nil)
    eq(t.heard('You have recorded everything on the list for West Ronfaure. /x/rcap pack makes the file to send.'), 1)
    t.game.zone = 101
    t.play(5, {})
    eq(t.capture.box, 'East Ronfaure: 0 of 1 recorded. Still missing:\nHome Point #1' .. HINT)
    t.game.zone = ZONE
    t.play(5, {})
    eq(t.capture.box, nil)
    eq(t.heard('You have recorded everything'), 1, 'once')
    t.game.zone = 102
    t.play(5, {})
    eq(t.capture.box, nil, 'nothing is known of this zone')
end)

test('after an update of the game the same thing with another id counts once', function()
    local t = with_list()
    t.play(5, { npc(2, 'Waypoint') })
    t.play(5, { npc(3, 'Waypoint') })
    eq(t.capture.box:match('%d of %d'), '1 of 4')
    t.play(5, { npc(3, 'Waypoint', { x = 50 }) })
    eq(t.capture.box:match('%d of %d'), '1 of 4', 'one that has moved')
    t.play(5, { npc(1, 'Waypoint #9'), npc(1, 'Somebody') })
    t.command('mark', 'Home', 'Point', '#1')
    t.play(1)
    eq(t.capture.box:match('%d of %d'), '1 of 4', 'other names, and a mark')
end)

test('a long list is cut, and a name that is not wanted is not on it', function()
    local list = { zone = 'X', { 'Nobody', 1 }, { 'Home Point #1', 1 } }
    for i = 1, 5 do list[#list + 1] = { ' Waypoint ' .. i, 1 } end
    local t = with_list(nil, { [ZONE] = list })
    t.capture.wants = function(_, name) return name ~= 'Nobody' end
    t.play(1, {})
    eq(t.capture.box, 'X: 0 of 6 recorded. Still missing:\nHome Point #1\nWaypoint 1\nWaypoint 2\nWaypoint 3\nWaypoint 4\nWaypoint 5' .. HINT)
    list[#list + 1] = { 'Waypoint 6', 3 }
    t = with_list(nil, { [ZONE] = list })
    t.capture.wants = function(_, name) return name ~= 'Nobody' end
    t.play(1, {})
    eq(t.capture.box, 'X: 0 of 9 recorded. Still missing:\nHome Point #1\nWaypoint 1\nWaypoint 2\nWaypoint 3\nWaypoint 4\nand 4 more' .. HINT)
end)

test('there is no box while it does not record', function()
    local t = with_list()
    local function box() t.play(1) return t.capture.box ~= nil end
    eq(box(), true)
    t.game.busy = true
    eq(box(), false, 'cutscene')
    t.game.busy = false
    eq(box(), true)
    local game = t.game
    t.game = nil
    eq(box(), false, 'zoning')
    t.game = game
    t.command('off')
    eq(t.capture.box, nil, 'off')
    eq(box(), false, 'off')
    t.command('on')
    eq(t.capture.box ~= nil, true, 'on')
    t.game.world = 0
    eq(box(), false, 'not retail')
    t.game.world = 31
    eq(box(), true)
    t.capture:tick(t.now + 1, function() error('no game') end)
    eq(t.capture.box, nil, 'after an error')
end)

test('missing switches the box, and that and its place are kept', function()
    local t = with_list()
    t.play(1, {})
    t.command('missing')
    eq(t.capture.box, nil)
    eq(t.said[#t.said], 'The box with what is missing in your zone is off. /x/rcap missing shows it again.')
    t.capture:save()
    t = with_list(t.dir)
    t.play(5, { npc(1, 'Home Point #1'), npc(4, 'Waypoint', { x = 70 }), npc(5, 'Waypoint', { x = 80 }), npc(6, 'Waypoint', { x = 90 }) })
    eq(t.capture.box, nil, 'after a load')
    eq(t.heard('You have recorded everything'), 0)
    t.command('missing')
    eq(t.said[#t.said], 'The box with what is missing in your zone is on. In this zone you have recorded everything on the list.')
    t.game.zone = 102
    t.play(1, {})
    t.command('missing')
    t.command('missing')
    eq(t.said[#t.said], 'The box with what is missing in your zone is on. In this zone nothing is on the list.')
    t.capture:move(300, 200.4)
    t.capture:save()
    t.command('off')
    t.command('missing')
    t.command('missing')
    eq(t.said[#t.said], 'Not recording: you turned it off. /x/rcap on starts it.')
    t = with_list(t.dir)
    t.game.zone = 101
    t.play(1, {})
    eq(t.capture.box ~= nil, true, 'on again')
    eq(table.concat({ t.capture:place(1920, 1080) }, ' '), '300 200 12')
end)

test('the box fits the screen', function()
    local t = with_list()
    eq(table.concat({ t.capture:place(1280, 720) }, ' '), '25 144 10')
    eq(table.concat({ t.capture:place(3840, 2160) }, ' '), '76 432 24')
    t.capture:move(3000, 1000)
    eq(table.concat({ t.capture:place(3840, 2160) }, ' '), '3000 1000 24')
    eq(table.concat({ t.capture:place(1920, 1080) }, ' '), '38 216 12', 'it would be off the screen')
    t.capture:move(-30, 20)
    eq(table.concat({ t.capture:place(1920, 1080) }, ' '), '0 20 12', 'a little over the edge')
end)

test('a damaged settings.txt does no harm', function()
    local t = with_list()
    local file = io.open(t.dir .. 'settings.txt', 'wb')
    file:write('missing = on\nx = abc\ny = 5\n\0\n= = =')
    file:close()
    t = with_list(t.dir)
    t.play(1, {})
    eq(t.capture.box ~= nil, true)
    eq(table.concat({ t.capture:place(1920, 1080) }, ' '), '38 216 12')
end)

test('the list in the addon has only what is recorded, and the names of zones', function()
    local wants, things = core.matcher(require('wanted'), error), 0
    for zone, list in pairs(require('missing')) do
        eq(type(zone) .. type(list.zone), 'numberstring')
        for _, thing in ipairs(list) do
            eq(wants(0, thing[1]), true, thing[1])
            things = things + thing[2]
        end
    end
    eq(things > 100, true)
end)

-- ------------------------------------------------------------------------------------------------ marks

test('a mark stores the player\'s own place with its note', function()
    local t = start()
    t.play(1, {})
    t.game.map_of = function(e) return e == t.game.me and 7 end
    t.command('mark', 'hidden', 'passage')
    local r = core.parse(t.records()[1])
    eq(r.kind, 'mark')
    eq(r.name, 'hidden passage')
    eq(r.id, 0)
    eq(r.x, 1)
    eq(r.map, 7)
    t.command('mark', 'hidden', 'passage')
    eq(#t.records(), 1, 'the same again')
    t.command('mark', 'another thing')
    eq(#t.records(), 2, 'another note')
    t.command('mark')
    eq(#t.records(), 2, 'no note')
end)

test('odd characters cannot break a line', function()
    local t = start()
    t.play(1, {})
    t.command('mark', 'a\tb\nc\\d\227\129')
    local r = t.records()
    eq(#r, 1)
    eq(core.parse(r[1]).name, 'a b c\\\\d\\xE3\\x81')
end)

-- ------------------------------------------------------------------------------------------------ files

test('files are written seldom, and when the character leaves the game', function()
    local t = start()
    t.play(5, { monster(5) })
    eq(read(t.dir .. 'new.txt'), nil, 'not at once')
    t.play(core.SAVE)
    eq(read(t.dir .. 'new.txt') ~= nil, true, 'after a minute')
    local before = read(t.dir .. 'new.txt')
    t.play(3, { monster(6) })
    eq(read(t.dir .. 'new.txt'), before, 'not at once')
    local game = t.game
    t.game = nil
    t.play(1)
    eq(read(t.dir .. 'new.txt') ~= before, true, 'logged out')
    t.game = game
end)

test('what is stored is known again after a restart', function()
    local t = start()
    t.play(5, { monster(5) })
    t.capture:save()
    local again = start(t.dir)
    again.play(5, { monster(5), monster(6) })
    eq(#again.records(), 2)
end)

test('a damaged file loses nothing but its damaged lines', function()
    local t = start()
    t.play(5, { monster(5), monster(6) })
    t.records()
    local good = read(t.dir .. 'new.txt')
    local half = good:match('(monster[^\n]*)\n$'):sub(1, -5)
    local damaged = 'rubbish\0\0\n' .. good .. 'monster\t100\tx\ty\n' .. half:gsub(tostring(id_of(6)), tostring(id_of(7)))
    write(t.dir .. 'new.txt', damaged)
    local again = start(t.dir)
    eq(again.heard('3 damaged lines'), 1, 'said')
    again.play(5, { monster(5), monster(6), monster(7) })
    again.capture:save()
    local text = read(t.dir .. 'new.txt')
    eq(text:sub(1, #damaged), damaged, 'the old bytes')
    eq(text:sub(#damaged + 1, #damaged + 3), '\n# ', 'a line of its own')
    local third = start(t.dir)
    third.play(5, { monster(5), monster(6), monster(7) })
    third.capture:save()
    eq(read(t.dir .. 'new.txt'), text, 'nothing is stored twice')
end)

test('a file cut off at any byte is read without an error, and is never shortened', function()
    local t = start()
    t.play(5, { monster(5), npc(1, 'Home Point #1') })
    t.records()
    local good = read(t.dir .. 'new.txt')
    for cut = 0, #good do
        write(t.dir .. 'new.txt', good:sub(1, cut))
        local again = start(t.dir)
        again.play(3, { monster(5), npc(1, 'Home Point #1') })
        again.capture:save()
        local text = read(t.dir .. 'new.txt')
        eq(text:sub(1, cut), good:sub(1, cut), 'the start')
        local whole = {}
        for line in text:gmatch('[^\n]+') do
            local r = core.parse(line)
            if r then whole[r.name] = (whole[r.name] or 0) + 1 end
        end
        eq(whole['Wild Rabbit'], 1, 'rabbit, cut at ' .. cut)
        eq(whole['Home Point #1'], 1, 'home point, cut at ' .. cut)
    end
end)

test('a file that cannot be written is said once, and its records are kept for later', function()
    local t = start()
    os.execute('mkdir -p "' .. t.dir .. 'new.txt"') -- a folder in its place
    t.play(5, { monster(5) })
    t.play(core.SAVE * 3)
    eq(t.heard('cannot write'), 1)
    os.execute('rmdir "' .. t.dir .. 'new.txt"')
    t.play(core.SAVE + 1)
    eq(#t.records(), 1)
end)

test('an error stops the recording and is said once', function()
    local t = start()
    for i = 1, 20 do
        t.capture:tick(i, function() error('broken') end)
    end
    eq(t.heard('Stopped'), 1)
    t.command('status')
    t.command('on')
    eq(t.heard('Not recording: an error stopped it.'), 2)
end)

-- ------------------------------------------------------------------------------------------------ pack and clear

local function packed(t)
    local names = list(t.dir .. 'archive')
    return names, names[1] and t.dir .. 'archive/' .. names[1]
end

test('pack makes one file, says where it is and starts fresh', function()
    local t = start()
    t.play(5, { monster(5) })
    t.command('pack')
    local names, path = packed(t)
    eq(#names, 1)
    eq(names[1]:find('^remapster_capture_%d+%-%d+%-%d+_%d+%.txt$'), 1, 'name')
    eq(t.heard((path:gsub('/', '\\'))), 1, 'path')
    eq(read(t.dir .. 'new.txt'), nil)
    local text = read(path)
    eq(text:sub(1, 2), '# ')
    eq(text:find('Wild Rabbit', 1, true) ~= nil, true)
    eq(text:sub(-15), '\n# end of file\n')
    t.command('pack')
    eq(#packed(t), 1, 'nothing to pack')
end)

test('archived positions keep their spot, now and after a restart', function()
    local t = start()
    t.play(5, { monster(5) })
    t.command('pack')
    t.play(core.GONE + 5, {})
    t.play(5, { monster(5) })
    eq(#t.records(), 0)
    local again = start(t.dir)
    again.play(5, { monster(5) })
    eq(#again.records(), 0)
    again.play(core.GONE + 5, {})
    again.play(5, { monster(5, { x = 40 }) })
    eq(#again.records(), 1)
    eq(again.records()[1]:find('monster', 1, true), 1)
    eq(read(t.dir .. 'new.txt'):sub(1, 2), '# ', 'the new file has a head too')
end)

test('pack leaves a last line without its line end whole', function()
    local t = start()
    t.play(5, { monster(5) })
    t.records()
    write(t.dir .. 'new.txt', (read(t.dir .. 'new.txt'):gsub('\n$', '')))
    local again = start(t.dir)
    again.command('pack')
    local _, path = packed(again)
    eq(read(path):match('([^\n]*)\n# end of file\n$'):sub(1, 7), 'monster')
end)

test('pack says so when it cannot write, each time', function()
    local t = start()
    os.execute('mkdir -p "' .. t.dir .. 'new.txt"')
    t.play(5, { monster(5) })
    t.command('pack')
    t.command('pack')
    eq(t.heard('It cannot pack'), 2)
end)

test('clear says so when a file stays', function()
    local t = start()
    os.execute('mkdir -p "' .. t.dir .. 'new.txt/x"') -- a folder that is not empty cannot be deleted
    t.command('clear')
    t.command('yes')
    eq(t.heard('It cannot delete'), 1)
    eq(t.heard('is deleted'), 0)
end)

test('clear needs a yes, warns of duplicates and keeps the archive', function()
    local t = start()
    t.play(5, { monster(5) })
    t.command('pack')
    t.play(5, { monster(6) })
    t.command('yes')
    eq(#t.records(), 1, 'a yes to nothing')
    t.command('clear')
    eq(t.heard('duplicates'), 1)
    eq(#t.records(), 1, 'not yet')
    t.command('yes')
    eq(#packed(t), 1)
    t.play(5, { monster(5), monster(6) })
    eq(#t.records(), 1, 'only what is not in the archive')
end)

test('clear all removes the archive too, but no file that is not ours', function()
    local t = start()
    t.play(5, { monster(5) })
    t.command('pack')
    write(t.dir .. 'archive/mine.txt', 'my own notes')
    t.command('clear', 'all')
    eq(t.heard('duplicates'), 1)
    t.command('yes')
    eq(#packed(t), 1)
    eq(read(t.dir .. 'archive/mine.txt'), 'my own notes')
    t.play(5, { monster(5) })
    eq(#t.records(), 1)
end)

test('a yes counts only right after its question', function()
    local t = start()
    t.play(5, { monster(5) })
    t.command('clear')
    t.play(core.CONFIRM + 1)
    t.command('yes')
    eq(#t.records(), 1, 'too late')
    t.command('clear')
    t.command('status')
    t.command('yes')
    eq(#t.records(), 1, 'something else came between')
end)

test('a fight is not forgotten by clear', function()
    local t = start()
    t.play(1, { monster(5, { status = 1 }) })
    t.command('clear')
    t.command('yes')
    t.play(10, { monster(5) })
    eq(#t.records(), 0)
end)

test('status counts this zone and this session', function()
    local t = start()
    t.play(5, { monster(5), monster(6) })
    t.command('pack')
    t.play(5, { monster(7) })
    t.command()
    eq(t.heard(RECORDING), 2, 'at the start and now')
    eq(t.heard('This zone: 3 positions. This session: 3 new ones. Not packed yet: 1.'), 1)
    t.command('nonsense')
    eq(t.heard('rcap help'), 1)
end)

test('the old recorder\'s files stay as they are', function()
    local t = start()
    os.execute('mkdir -p "' .. t.dir .. 'captures"')
    write(t.dir .. 'captures/100.json', '{"format": "remapster-capture/1"}')
    write(t.dir .. 'settings.xml', '<settings/>')
    local again = start(t.dir)
    again.play(5, { monster(5) })
    again.command('pack')
    again.command('clear', 'all')
    again.command('yes')
    eq(read(t.dir .. 'captures/100.json'), '{"format": "remapster-capture/1"}')
    eq(read(t.dir .. 'settings.xml'), '<settings/>')
end)

-- ------------------------------------------------------------------------------------------------ two clients, one folder

test('two clients that see the same thing store it once', function()
    local a = start()
    local b = start(a.dir)
    for _ = 1, 2 do
        a.play(5, { monster(5), monster(6) })
        b.play(5, { monster(5), monster(6), monster(7) })
        a.capture:save()
        b.capture:save()
    end
    eq(#a.records(), 3)
    b.command('status')
    eq(b.heard('This session: 1 new ones. Not packed yet: 3.'), 1)
end)

test('two clients on two servers: each record stands below the right head', function()
    local a = start()
    local b = start(a.dir)
    b.game.world = 28
    a.play(5, { monster(5) }) a.capture:save()
    b.play(5, { monster(6) }) b.capture:save()
    a.play(5, { monster(7) }) a.capture:save()
    a.command('pack')
    b.play(5, { monster(8) }) b.capture:save()
    local server, found = nil, {}
    local names = list(a.dir .. 'archive')
    for line in (read(a.dir .. 'archive/' .. names[1]) .. '# server: none\n' .. read(a.dir .. 'new.txt')):gmatch('[^\n]+') do
        server = line:match('^# server: (.*)') or server
        local r = core.parse(line)
        if r then found[r.id % 0x1000] = server end
    end
    eq(found[5], '31 Asura') eq(found[6], '28 Bismarck') eq(found[7], '31 Asura') eq(found[8], '28 Bismarck')
end)

test('one client packs what the other wrote', function()
    local a = start()
    local b = start(a.dir)
    a.play(5, { monster(5) }) a.capture:save()
    b.command('pack')
    eq(b.heard('Packed 1 positions'), 1)
    a.command('pack')
    eq(a.heard('There is nothing to pack'), 1)
end)

-- ------------------------------------------------------------------------------------------------ the list that ships

test('the list of names is sound', function()
    local wanted = require('wanted')
    local wants = core.matcher(wanted)
    for _, name in ipairs({ 'Home Point #1', 'Home Point #5', 'Survival Guide', 'Waypoint', 'Proto-Waypoint', '???', 'Rabid Wolf, I.M.',
        'Eschan Portal #15', 'Veridical Conflux #01', ' Veridical Conflux #01', 'TR-08 Martello', 'Treasure Coffer' }) do
        eq(wants(1, name), true, name)
    end
    for _, name in ipairs({ 'Faustin', '', 'Moogle', 'Door:House' }) do
        eq(wants(1, name), false, name)
    end
end)

test('a mistake in the list is said, and monsters are recorded all the same', function()
    for _, wanted in ipairs({ { patterns = { '[' } }, { patterns = { '^Home (' } }, { names = 'Home Point #1' }, 'rubbish' }) do
        local t = start(nil, wanted)
        t.play(5, { monster(5), npc(1, 'Home Point #1'), npc(2, 'Home Point #2') })
        eq(t.heard('wanted.lua'), 1, 'said')
        eq(#t.records(), 1)
    end
end)

test('the commands in the texts are written as this loader wants them', function()
    local t = start()
    t.command('help')
    eq(t.heard('/x/rcap mark <note>'), 1)
end)

local failed = 0
for _, t in ipairs(tests) do
    local ok, problem = xpcall(t.run, debug.traceback)
    if not ok then
        failed = failed + 1
        print('FAILED  ' .. t.name .. '\n        ' .. problem)
    end
end
print(('%d tests, %d failed (%s)'):format(#tests, failed, jit and jit.version or _VERSION))
os.exit(failed == 0 and 0 or 1)
