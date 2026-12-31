-- Which NPCs and objects are recorded. Everything else that is not a monster is left out. Change it as you like, then load the addon
-- again. The names are the game's own, in English, and capital letters count.
--
-- Monsters are not on this list: all idle ones are recorded.

return {
    -- Whole names.
    names = {
        -- What takes you somewhere
        'Home Point #1', 'Home Point #2', 'Home Point #3', 'Home Point #4', 'Home Point #5',
        'Survival Guide',
        'Waypoint', 'Proto-Waypoint', 'Geomagnetic Fount',
        'Ethereal Junction',
        'Telepoint', 'Shattered Telepoint', 'Dimensional Portal', 'Undulating Confluence',
        'Cavernous Maw', 'Veridical Conflux', 'Swirling Vortex',
        'Ethereal Ingress', 'Translocator', 'Pincerstone', 'Runic Portal', 'Scalable Area',
        'Teleporter', 'Teleporter2', 'Diaphanous Transposer', 'Erupting Geyser', 'Memory Receptacle',

        -- Ways into a battle or an event
        'Runic Seal', 'Ambuscade Tome', 'Burning Circle', 'Planar Rift', 'Ergon Locus',
        'Hieroglyphics', 'Trail Markings', 'Somnial Threshold',

        -- What you gather, open or examine
        'Harvesting Point', 'Logging Point', 'Mining Point', 'Excavation Point',
        'Treasure Chest', 'Treasure Coffer',
        '???',
        'Lost Article', 'Seed Fragment', 'Seed Afterglow', 'Geomantic Reservoir',
        'Lever', 'The Afflictor', 'The Mute', 'Strange Apparatus',

        -- Services
        'Auction Counter', 'Field Manual', 'Grounds Tome', 'Synergy Furnace',
        'Nomad Moogle', 'Porter Moogle', 'Ephemeral Moogle', 'Magian Moogle',

        -- Obstacles and nests of the reives in Adoulin
        'Knotted Root', 'Bedrock Crag', 'Broadleaf Palm', 'Grimy Boulders', 'Icy Palisade', 'Monolithic Boulder',
        'Wasp Nest', 'Nesting Hippogryph', "Bibliomaniac's Lair",
    },

    -- Patterns, as Lua writes them: ^ is the start, $ the end, %d+ a number, and a % stands before any sign that is meant as it is.
    patterns = {
        '^ ?Veridical Conflux #%d+$', -- some have a space before their name
        '^Eschan Portal #%d+$',
        '^Ethereal Ingress #%d+$',
        '^Rune of Transfer',
        '^Bivouac ?#%d',
        '^Enigmatic Footprints',
        ' Protocrystal$',
        '^%u%u%-%d%d Martello$',
        '^Door:Departures Entrance$', '^Door:Arrivals Exit$', -- at the airships

        -- Conquest guards: they stand at the outposts, and in the cities
        ', [TR]%.K%.$', ', I%.M%.$', ', W%.W%.$',
    },

    -- Ids, for what has no name of its own. They change with updates of the game, so a name is better. For example:
    -- 17735749, -- a Home Point in Bastok Mines
    ids = {
    },
}
