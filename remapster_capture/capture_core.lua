-- Everything that remapster_capture decides: what is recorded, when, and how the files look. It asks nothing of the game itself.
-- on_windower.lua and on_ashita.lua read the game and hand over what they see.
--
-- No network, no packets. The only files it touches are new.txt, settings.txt and the folder archive, in the folder it is given.

local core = {}

core.NAME = 'remapster_capture'
core.COMMAND = 'rcap'
core.VERSION = '2.2.0'
core.FORMAT = 'remapster-capture/2' -- FORMAT.md describes it

-- All in seconds, but the first.
core.SPOT = 1     -- yalms: a position this near to a stored one of the same thing is not stored again
core.SCAN = 0.5   -- between two looks at the game
core.SETTLE = 2   -- something has to be in sight this long before its position counts
core.GONE = 60    -- out of sight this long, it counts as appearing anew
core.SAVE = 60    -- between two writes of the file
core.CONFIRM = 30 -- in which "yes" answers a question
core.LINES = 6    -- and this is how many lines of names the box has at most

-- The retail worlds by their number. A private server gives another number: LandSandBoat, which most of them are made from, gives 0.
local WORLDS = {
    [2] = 'Undine', [4] = 'Bahamut', [5] = 'Shiva', [8] = 'Phoenix', [9] = 'Carbuncle', [10] = 'Fenrir', [11] = 'Sylph',
    [12] = 'Valefor', [14] = 'Leviathan', [15] = 'Odin', [19] = 'Quetzalcoatl', [20] = 'Siren', [23] = 'Ragnarok', [26] = 'Cerberus',
    [28] = 'Bismarck', [30] = 'Lakshmi', [31] = 'Asura',
}

-- The lobby, where you choose a character, has the same numbers plus this. Seen on retail on 2026-12-31 for two worlds: Asura is
-- 127 there and Bahamut 100.
local LOBBY = 96

-- The number of the world for its number and name in the lobby, or nil if the two do not belong to the same retail world.
function core.world_of_lobby(id, name)
    local world = id and id - LOBBY
    return name and WORLDS[world] == name and world or nil
end

-- What the game says that something is. It has other numbers for players, trusts and ships, and 0 for a slot not filled in yet.
local KINDS = { [2] = 'npc', [34] = 'object', [16] = 'monster' }
local KIND_NAMES = { npc = true, object = true, monster = true, mark = true }

local FIGHTING = 1
local DEAD = { [2] = true, [3] = true }

local FIELDS = { 'kind', 'zone', 'id', 'name', 'x', 'y', 'z', 'map', 'model', 'time' }

-- ------------------------------------------------------------------------------------------------ what to record

-- The kind of an entity, or nil for one that is never recorded. The things that belong to a zone have places below 0x400 in the
-- game's table, and an id made of the zone and that place. Players come after them, then trusts, pets and the like. So this one
-- check keeps out all of these, and also what is left over from the zone before.
local function kind_of(e, zone)
    if e.index < 0x400 and e.id == 0x1000000 + zone * 0x1000 + e.index then
        return KINDS[e.spawn_type]
    end
end

local function has_position(e)
    for _, axis in ipairs({ 'x', 'y', 'z' }) do
        local n = e[axis]
        if type(n) ~= 'number' or n ~= n or math.abs(n) > 100000 then return false end
    end
    return not (e.x == 0 and e.y == 0 and e.z == 0)
end

-- A function that says whether an NPC or object is on the list (wanted.lua).
function core.matcher(wanted, say)
    if type(wanted) ~= 'table' then error('it does not return a table', 0) end
    local ids, names, wrong = {}, {}, {}
    for _, id in ipairs(wanted.ids or {}) do ids[id] = true end
    for _, name in ipairs(wanted.names or {}) do names[name] = true end
    local function fits(name, pattern)
        local fine, found = pcall(string.find, name, pattern)
        if not fine and not wrong[pattern] then
            wrong[pattern] = true
            say('A pattern in wanted.lua has a mistake and is left out: ' .. pattern .. ' (' .. found .. ')')
        end
        return fine and found ~= nil
    end
    return function(id, name)
        if names[name] == nil then
            names[name] = false
            for _, pattern in ipairs(wanted.patterns or {}) do
                names[name] = names[name] or fits(name, pattern)
            end
        end
        return ids[id] or names[name]
    end
end

-- ------------------------------------------------------------------------------------------------ lines of the file

-- Text for one field: no tabs or line ends, and plain ASCII. The game's text can have other bytes; they become \xE3 and so on.
local function clean(text)
    return (text:gsub('\\', '\\\\'):gsub('%c', ' '):gsub('[\128-\255]', function(c) return ('\\x%02X'):format(c:byte()) end))
end

local function line_of(r)
    return table.concat({ r.kind, r.zone, r.id, r.name, ('%.3f'):format(r.x), ('%.3f'):format(r.y), ('%.3f'):format(r.z),
        r.map or '', r.model or '', r.time }, '\t')
end

-- A line as a record, or nil if it is damaged. The time stands last and always has the same length, so a line that was cut off
-- anywhere is noticed.
function core.parse(line)
    local r, n = {}, 0
    for value in (line .. '\t'):gmatch('([^\t]*)\t') do
        n = n + 1
        if FIELDS[n] then r[FIELDS[n]] = value end
    end
    if n ~= #FIELDS or not KIND_NAMES[r.kind] or not r.time:find('^%d%d%d%d%-%d%d%-%d%dT%d%d:%d%d:%d%dZ$') then return nil end
    for _, field in ipairs({ 'x', 'y', 'z' }) do
        if not r[field]:find('^%-?%d+%.%d+$') then return nil end
        r[field] = tonumber(r[field])
    end
    for _, field in ipairs({ 'zone', 'id' }) do
        if not r[field]:find('^%d+$') then return nil end
        r[field] = tonumber(r[field])
    end
    r.map, r.model = tonumber(r.map), tonumber(r.model)
    return r
end

-- ------------------------------------------------------------------------------------------------ the capture

local Capture = {}
Capture.__index = Capture

-- `o` has: dir (the folder of the data, with a / at its end), loader (its name), slash (what stands before a command), and three
-- functions: list(folder) gives the names of the files in it, make_dir(folder) makes it, say(line) writes a line to the chat. The tests also
-- give it a version and lists of their own.
function core.new(o)
    local self = setmetatable({
        dir = o.dir, loader = o.loader, version = o.version or core.VERSION, list = o.list, make_dir = o.make_dir, say = o.say,
        typed = o.slash .. core.COMMAND,
        seen = {},        -- by id: what is known about each thing in this session
        session = 0,      -- how many positions are new in this session
        why = 'the character is not in the game', -- why it does not record, nil while it does
        clear_since = 0,  -- when it last had a reason not to record
        next_scan = 0, next_save = 0,
    }, Capture)
    local fine, wants = pcall(function() return core.matcher(o.wanted or require('wanted'), o.say) end)
    if not fine then
        self.say('There is a mistake in wanted.lua, so only monsters are recorded: ' .. tostring(wants))
    end
    self.wants = fine and wants or core.matcher({})
    self.lists = o.missing or require('missing')
    self.make_dir(self.dir)
    self:load_settings()
    self:load()
    return self
end

-- A path as Windows shows it.
local function on_windows(path) return (path:gsub('/', '\\')) end

function Capture:new_file() return self.dir .. 'new.txt' end
function Capture:archive() return self.dir .. 'archive/' end

-- The files in the archive that are ours.
function Capture:archived()
    local paths = {}
    for _, name in ipairs(self.list(self:archive()) or {}) do
        if name:find('^' .. core.NAME .. '_.*%.txt$') then paths[#paths + 1] = self:archive() .. name end
    end
    return paths
end

-- Takes the spots of all records in a text. Gives the number of records and of damaged lines.
function Capture:read(text)
    local good, damaged = 0, 0
    for line in text:gmatch('[^\r\n]+') do
        local r = core.parse(line)
        if r then
            good = good + 1
            if not self:claim(r) then self:drop(r) end
        elseif line:sub(1, 1) ~= '#' then
            damaged = damaged + 1
        end
    end
    return good, damaged
end

-- Reads all files again: which spots are taken, and how much is not packed yet.
function Capture:load()
    self.spots = {}   -- by zone, then by id and name: a list of positions
    self.pending = {} -- records that are not written yet
    self.size = 0     -- how much of new.txt is known
    self.unpacked = 0 -- how many records are in it
    self.progress = nil
    local damaged = 0
    for _, path in ipairs(self:archived()) do
        local file = io.open(path, 'rb')
        if file then
            local _, bad = self:read(file:read('*a') or '')
            damaged = damaged + bad
            file:close()
        end
    end
    damaged = damaged + self:catch_up()
    if damaged > 0 then
        self.say(damaged .. ' damaged lines in the files were skipped. They stay in the files, and all others are fine.')
    end
end

-- Reads what is in new.txt and not known yet: all of it at the start, and later what a second game on this computer has added.
-- Gives the number of damaged lines.
function Capture:catch_up()
    local file = io.open(self:new_file(), 'rb')
    local size = file and file:seek('end') or 0
    local damaged = 0
    if size ~= self.size then
        self.last_head = nil
        if size < self.size then self.size, self.unpacked = 0, 0 end -- the other one has packed or cleared
        if file then
            file:seek('set', self.size)
            local good
            good, damaged = self:read(file:read('*a') or '')
            self.unpacked = self.unpacked + good
        end
        self.size = size
    end
    if file then file:close() end
    return damaged
end

local function near(a, b)
    return (a.x - b.x) ^ 2 + (a.y - b.y) ^ 2 + (a.z - b.z) ^ 2 <= core.SPOT ^ 2
end

-- Takes the spot of a record. False if the same thing has one there already.
function Capture:claim(r)
    local zone = self.spots[r.zone] or {}
    self.spots[r.zone] = zone
    local key = r.id .. ' ' .. r.name
    local spots = zone[key] or {}
    zone[key] = spots
    for _, s in ipairs(spots) do
        if near(s, r) then return false end
    end
    spots[#spots + 1] = { x = r.x, y = r.y, z = r.z }
    self.progress = nil
    return true
end

-- Drops what is not written yet, if the other game was faster with the same.
function Capture:drop(r)
    for i = #self.pending, 1, -1 do
        local p = self.pending[i]
        if p.zone == r.zone and p.id == r.id and p.name == r.name and near(p, r) then
            table.remove(self.pending, i)
            self.session = self.session - 1
        end
    end
end

function Capture:head()
    return table.concat({
        '# format: ' .. core.FORMAT,
        '# addon: ' .. core.NAME .. ' ' .. self.version,
        '# loader: ' .. self.loader,
        '# server: ' .. self.game.world .. ' ' .. WORLDS[self.game.world],
        '# fields: ' .. table.concat(FIELDS, ', '),
    }, '\n')
end

-- Stores a record, if its spot is free. It is written with the next save.
function Capture:store(r)
    r.name = clean(r.name)
    if not self:claim(r) then return false end
    r.time = os.date('!%Y-%m-%dT%H:%M:%SZ')
    r.head = self:head()
    self.pending[#self.pending + 1] = r
    self.session = self.session + 1
    return true
end

-- Adds a text to the end of a file, or gives false and the reason. A last line that was cut off, by a crash for example, must not
-- swallow the new text.
local function append(path, text)
    local file, problem = io.open(path, 'a+b')
    if not file then return false, problem end
    if (file:seek('end') or 0) > 0 and file:seek('end', -1) and file:read(1) ~= '\n' then text = '\n' .. text end
    file:seek('end')
    local written, why = file:write(text)
    local closed, why_not = file:close()
    return written and closed and #text, why or why_not
end

-- Adds the new records to the end of new.txt. What is in the file already is never written again, so it cannot be lost here.
function Capture:save()
    self:save_settings()
    self:catch_up()
    if #self.pending == 0 then return true end
    local lines, head = {}, self.last_head
    for _, r in ipairs(self.pending) do
        if r.head ~= head then
            head = r.head
            lines[#lines + 1] = head
        end
        lines[#lines + 1] = line_of(r)
    end
    local added, problem = append(self:new_file(), table.concat(lines, '\n') .. '\n')
    if not added then
        if not self.failed then
            self.say('It cannot write ' .. on_windows(self:new_file()) .. ' (' .. tostring(problem) .. '). It will try again.')
        end
        self.failed = true
        return false
    end
    self.size, self.unpacked = self.size + added, self.unpacked + #self.pending
    self.last_head, self.pending, self.failed = head, {}, false
    return true
end

-- ------------------------------------------------------------------------------------------------ the box with what is missing

-- `box` is its text, or nil while there is none. The loaders draw it.

function Capture:load_settings()
    self.settings = { missing = 'off' } -- and x and y, once it was moved
    local file = io.open(self.dir .. 'settings.txt', 'rb')
    if not file then return end
    for name, value in (file:read('*a') or ''):gmatch('(%l+) = (%w+)') do self.settings[name] = tonumber(value) or value end
    file:close()
end

function Capture:save_settings()
    if not self.changed then return end
    self.changed = false
    local file = io.open(self.dir .. 'settings.txt', 'wb')
    if not file then return end
    for name, value in pairs(self.settings) do file:write(name, ' = ', value, '\n') end
    file:close()
end

function Capture:move(x, y)
    self.settings.x, self.settings.y = math.max(0, math.floor(x)), math.max(0, math.floor(y))
    self.changed = true
end

-- Where the box goes on a screen of this size, and the size of its letters. In the places it has at first, at the left and above
-- the middle, the game itself shows nothing.
function Capture:place(width, height)
    local x, y, size = tonumber(self.settings.x), tonumber(self.settings.y), math.max(10, math.floor(height / 90))
    if not x or not y or x > width - 5 * size or y > height - 2 * size then
        x, y = math.floor(width / 50), math.floor(height / 5)
    end
    return x, y, size
end

-- How many things with each name are recorded in a zone. What stands where another one of the same name does is that one: an update
-- of the game gives things other ids.
function Capture:recorded(zone)
    local places = {}
    for key, spots in pairs(self.spots[zone] or {}) do
        local id, name = key:match('^(%d+) (.*)$')
        local others, new = places[name] or {}, id ~= '0' -- 0 is a mark
        places[name] = others
        for _, other in ipairs(others) do new = new and not near(other, spots[1]) end
        if new then others[#others + 1] = spots[1] end
    end
    return places
end

-- What is on the list for this zone (missing.lua), or nil: how many, how many of them are recorded, and lines with the names of
-- the others. The list goes by names, and not by ids, which change with updates of the game.
function Capture:look_up(zone)
    local list = self.lists[zone]
    if not list then return nil end
    local p = { zone = zone, name = list.zone, all = 0, done = 0, lines = {}, left = {} }
    local recorded = self:recorded(zone)
    for _, thing in ipairs(list) do
        local name, many = thing[1], thing[2]
        if self.wants(0, name) then
            local left = math.max(0, many - #(recorded[name] or {}))
            p.all, p.done = p.all + many, p.done + many - left
            if left > 0 then
                p.lines[#p.lines + 1] = name:gsub('^ ', '') .. (many > 1 and ' (' .. left .. ')' or '')
                p.left[#p.left + 1] = left
            end
        end
    end
    return p.all > 0 and p or nil
end

function Capture:fill_box()
    self.box = nil
    if self.why or self.settings.missing ~= 'on' then return end
    local zone, before = self.game.zone, self.last
    if not self.progress or self.progress.zone ~= zone then
        self.progress = self:look_up(zone) or { zone = zone, all = 0, done = 0 }
    end
    local p = self.progress
    self.last = p
    if p.done == p.all then
        if before and before.zone == zone and before.done < before.all then
            self.say(('You have recorded everything on the list for %s. %s pack makes the file to send.'):format(p.name, self.typed))
        end
        return
    end
    if not p.text then
        local lines, more = { ('%s: %d of %d recorded. Still missing:'):format(p.name, p.done, p.all) }, 0
        local shown = #p.lines <= core.LINES and #p.lines or core.LINES - 1
        for i, line in ipairs(p.lines) do
            if i <= shown then lines[#lines + 1] = line else more = more + p.left[i] end
        end
        if more > 0 then lines[#lines + 1] = 'and ' .. more .. ' more' end
        lines[#lines + 1] = self.typed .. ' missing hides this'
        p.text = table.concat(lines, '\n')
    end
    self.box = p.text
end

-- ------------------------------------------------------------------------------------------------ looking at the game

-- Whether a monster stands where it belongs. One that has fought may be on its way home, so once it was seen fighting, claimed,
-- hurt or charmed, it is ignored until it was seen dead. Only then the next one with its id is a new one.
local function is_idle(s, e, pet)
    if e.hpp == 0 then
        -- Without the status of a dead one this is a slot that is not filled in yet.
        if DEAD[e.status] then s.chased, s.last = false, nil end
        return false
    end
    if e.status == FIGHTING or e.claim ~= 0 or e.hpp < 100 or pet then s.chased = true end
    return e.status == 0 and not s.chased
end

function Capture:look_at(now, e)
    local kind = kind_of(e, self.game.zone)
    if not kind or kind ~= 'monster' and not self.wants(e.id, e.name) then return end
    local s = self.seen[e.id] or {}
    self.seen[e.id] = s
    local idle = kind ~= 'monster' or is_idle(s, e, self.game.pets[e.index])
    if not e.visible or e.hpp == 0 and kind == 'monster' then return end
    if not s.last or now - s.last > core.GONE then s.since, s.done = now, false end
    s.last = now
    if s.done or not idle or not has_position(e) or now - math.max(s.since, self.clear_since) < core.SETTLE then return end
    s.done = true
    self:store({ kind = kind, zone = self.game.zone, id = e.id, name = e.name, x = e.x, y = e.y, z = e.z,
        map = self:map_of(e), model = e.model })
end

function Capture:map_of(e)
    return self.game.map_of and self.game.map_of(e)
end

-- Why it does not record, or nil if it does.
function Capture:reason()
    local game = self.game
    if self.broken then return 'an error stopped it' end
    if game and not WORLDS[game.world] then
        return 'this is not surely a retail server'
    end
    if self.off then return 'you turned it off. ' .. self.typed .. ' on starts it' end
    if not game then return 'the character is not in the game' end
    if game.busy then return 'a cutscene is running' end
end

function Capture:say_whether()
    if self.why then
        self.say('Not recording: ' .. self.why .. '.')
    else
        self.say('Recording on ' .. WORLDS[self.game.world] .. '. ' .. self.typed .. ' off stops it'
            .. (self.settings.missing == 'on' and '.' or ', ' .. self.typed .. ' missing shows what is still missing here.'))
    end
end

-- `game` is nil while the character is not in the game. Else it has: world (the number of the server, nil if the loader is
-- not sure of it), zone, busy (in a cutscene), me (x, y, z, index), entities, pets (which places in the table are pets), and
-- map_of(entity), if the loader can tell the map. `logged_out` tells the title screen from a change of zone, as both have no game.
function Capture:scan(now, game, logged_out)
    self.game, self.box = game, nil
    self.why = self:reason()
    -- Nothing is stored until SETTLE is over after this. But it still looks, as a fight counts also in a cutscene or while it is off.
    if self.why then self.clear_since = now end
    if logged_out then self.announced = false end
    if not game then
        if #self.pending > 0 then self:save() end
        return
    end
    -- Once for each load or login. A cutscene will be over soon, so that is not worth a line.
    if not self.announced and not (self.why and game.busy) then
        self.announced = true
        self:say_whether()
    end
    for _, e in ipairs(game.entities) do self:look_at(now, e) end
    self:fill_box()
end

-- For every frame. `read` gives the game, see scan. An error must not come again with every frame, so the first one ends it.
function Capture:tick(now, read)
    if self.broken or now < self.next_scan then return end
    self.next_scan = now + core.SCAN
    local fine, problem = pcall(function()
        self:scan(now, read())
        if now >= self.next_save then
            self.next_save = now + core.SAVE
            self:save()
        end
    end)
    if not fine then
        self.broken, self.box = true, nil
        self.why = self:reason()
        self.say('Stopped after an error: ' .. tostring(problem))
    end
end

-- ------------------------------------------------------------------------------------------------ commands

local commands = {}

function commands.status(self)
    self:say_whether()
    local here = 0
    for _, spots in pairs(self.game and self.spots[self.game.zone] or {}) do here = here + #spots end
    self.say(('This zone: %d positions. This session: %d new ones. Not packed yet: %d.'):format(here, self.session, self.unpacked + #self.pending))
end

-- This is not saved: each load starts with recording.
function Capture:switch(off)
    self.off = off
    self.why = self:reason()
    self:fill_box()
    self:say_whether()
end

function commands.off(self)
    self:switch(true)
end

function commands.on(self)
    self:switch(false)
end

function commands.missing(self)
    self.settings.missing = self.settings.missing == 'on' and 'off' or 'on'
    self.changed = true
    self:fill_box()
    if self.settings.missing == 'off' then
        self.say('The box with what is missing in your zone is off. ' .. self.typed .. ' missing shows it again.')
        return
    end
    self.say('The box with what is missing in your zone is on.'
        .. (self.why and ' It shows once the addon records.' or self.box and '' or self.progress.all > 0
            and ' In this zone you have recorded everything on the list.' or ' In this zone nothing is on the list.'))
    if self.why then self:say_whether() end
end

function commands.mark(self, _, ...)
    local note = table.concat({ ... }, ' ')
    if self.why then
        self.say('Not marked: ' .. self.why .. '.')
    elseif note == '' then
        self.say('Say what is here: ' .. self.typed .. ' mark <note>')
    else
        local me = self.game.me
        local new = self:store({ kind = 'mark', zone = self.game.zone, id = 0, name = note, x = me.x, y = me.y, z = me.z,
            map = self:map_of(me) })
        self.say(new and 'Marked where you stand: ' .. note or 'This mark is there already.')
    end
end

-- The file moves as it is, so nothing can get lost on the way.
function commands.pack(self)
    if not self:save() then
        self.say('It cannot pack, because it cannot write ' .. on_windows(self:new_file()) .. '.')
        return
    end
    if self.unpacked == 0 then
        self.say('There is nothing to pack.')
        return
    end
    self.make_dir(self:archive())
    local path = self:archive() .. core.NAME .. os.date('!_%Y-%m-%d_%H%M%S') .. '.txt'
    local moved, problem = os.rename(self:new_file(), path)
    if not moved then
        self.say('It cannot pack: ' .. tostring(problem))
        return
    end
    append(path, '# end of file\n')
    self.say(('Packed %d positions. Attach this file to an issue on GitHub: %s'):format(self.unpacked, on_windows(path)))
    self.unpacked, self.size, self.last_head = 0, 0, nil
end

function commands.clear(self, now, what)
    local all = what == 'all'
    self.question = { all = all, till = now + core.CONFIRM }
    self.say((all and 'This deletes all data, also the archive of what you packed.' or 'This deletes the data that is not packed yet.')
        .. ' The same positions will then be recorded again, which leads to duplicates if you sent them already.')
    self.say('If you are sure, type within ' .. core.CONFIRM .. ' seconds: ' .. self.typed .. ' yes')
end

function commands.yes(self, now)
    local question = self.question
    if not question or now > question.till then
        self.say('There is no question to answer.')
        return
    end
    local paths = question.all and self:archived() or {}
    paths[#paths + 1] = self:new_file()
    local all_gone = true
    for _, path in ipairs(paths) do
        os.remove(path)
        local file = io.open(path, 'rb')
        if file then
            file:close()
            all_gone = false
            self.say('It cannot delete ' .. on_windows(path) .. '. Is it open in another program?')
        end
    end
    self:load()
    -- What is in sight may be recorded again. Who has fought stays ignored.
    for _, s in pairs(self.seen) do s.last = nil end
    if not all_gone then return end
    self.say(question.all and 'All data is deleted.' or 'The data that was not packed is deleted.')
end

function commands.help(self)
    self.say(self.typed .. ': whether it records, and how much')
    self.say(self.typed .. ' off: stops recording, until you load the addon again or type ' .. self.typed .. ' on')
    self.say(self.typed .. ' missing: shows or hides the box with what is missing in your zone')
    self.say(self.typed .. ' mark <note>: records where you stand, with your note')
    self.say(self.typed .. ' pack: makes a file of the new data for you to send, and starts a new one')
    self.say(self.typed .. ' clear: deletes the data that is not packed. ' .. self.typed .. ' clear all: also the archive')
end

function Capture:command(now, words)
    local name = (words[1] or 'status'):lower()
    local run = commands[name]
    if not run then
        self.say('There is no command ' .. name .. '. See: ' .. self.typed .. ' help')
        return
    end
    run(self, now, unpack(words, 2))
    if name ~= 'clear' then self.question = nil end
end

return core
