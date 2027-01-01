# The file format: remapster-capture/2

A text file in ASCII, one record per line, with tabs between the fields. Lines end with a line feed. `new.txt` and the packed files look the same.

```
# format: remapster-capture/2
# addon: remapster_capture 2.2.0
# loader: Windower 4
# server: 31 Asura
# fields: kind, zone, id, name, x, y, z, map, model, time
npc	234	17735749	Home Point #2	118.000	-58.000	0.994	0	51	2027-01-01T12:00:00Z
mark	234	0	drop to the lower floor	114.000	-84.000	0.994	0		2027-01-01T12:01:00Z
# end of file
```

## Lines with a #

They begin with `# `. Those at the top hold for all records below them, until the next ones: the addon writes them again for each session and server, and also in between. `server` is the number and name of the retail server, the same from both loaders. `# end of file` closes a packed file. If it is missing, the file was cut off.

## Fields

| field | what it is |
|---|---|
| `kind` | `npc`, `object` (doors and the like), `monster` or `mark` (a place that the player marked) |
| `zone` | the number of the zone |
| `id` | the game's id: 16777216 + zone * 4096 + the place in the zone's table. It can change with an update of the game. 0 for a mark |
| `name` | the name in the game, which can be empty. For a mark, the player's note |
| `x`, `y`, `z` | the game's own coordinates in yalms, the same with both loaders. `x` is east, `y` is north, **`z` is the height**, and a smaller `z` is higher up |
| `map` | the number of the map (floor), a hint only. Windower gives it, Ashita does not, so it is empty there |
| `model` | the number of the model. Empty for people who have a face and clothes |
| `time` | when it was recorded, in UTC |

In `name`, a backslash is written as `\\`, and any byte that is not ASCII as `\xE3`. Tabs and line ends become spaces.

## Rules for reading

- A line that does not have all ten fields, or no complete time at its end, is damaged. Skip it, the others are fine.
- The same thing can have several positions. In the files of one player they are more than 1 yalm apart, but for rare duplicates when two games ran at once.
- Nothing proves that a file is true. Anyone can write one.
