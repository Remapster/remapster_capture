# remapster_capture

A small addon for FINAL FANTASY XI, for Windower 4 and Ashita v4. While you play, it writes down where NPCs, objects and idle monsters stand. We need these positions for the markers of [Remapster](https://github.com/Remapster), a map addon. If you want to help, send us your file.

## What it records

- NPCs and objects that are on the list in [`wanted.lua`](remapster_capture/wanted.lua), such as home points, waypoints, treasure chests and `???`. You can change the list.
- All monsters that stand idle, notorious monsters too.
- The place where you stand, with a note of yours, when you type `rcap mark <note>`. That is for things the game has no name for, such as a drop or a hidden passage.

Each position has the zone, the id and name of the thing, its kind, the coordinates, the number of the map if the loader gives it, the model, and the time. The file also says which server you play on, such as Asura, and which addon version and loader you use. [FORMAT.md](FORMAT.md) shows it line by line. The files are plain text, so you can read them before you send them.

## What it never does

- It never records other players, trusts, pets or chat, nor the name of your character or account. A note that you type yourself is stored as you type it, so leave names out of it.
- It never sends anything. It has no network code, and you send the file yourself if you want to.
- It never acts in the game. It sends no packets, moves nothing and targets nothing. All you see of it is lines in your chat and, if you turn it on, one small box.
- It has no DLL. All of it is the few Lua files in the folder [`remapster_capture`](remapster_capture).

## What is still missing

Type `rcap missing`, and a small box shows what we still need from the zone you are in: how many things are on the list, how many of them you have recorded, and the names of the others. What you walk past goes from the list. When you have everything, the box goes away and the chat says so.

```
Bastok Mines: 1 of 7 recorded. Still missing:
Home Point #1
Home Point #3
Survival Guide
Auction Counter
Synergy Furnace (2)
//rcap missing hides this
```

Drag it with the mouse to where you want it. Typing `rcap missing` again hides it. The addon remembers both, and starts without the box until you turn it on. The box is not there while the addon does not record, in cutscenes, while you change the zone, and in zones where nothing is on the list.

The list has only what stands in one place, what everybody can see, and what we know to be there, so you can finish it. Chests, gathering points and `???` are not on it, as they move. Monsters are not either. They are all recorded just the same when you see them, and we need them too. If you find a home point that is not on the list, all the better.

Someone else may have sent us the same things already. That is fine: we take a position only when several players agree on it.

## Where your files are

| | Windower 4 | Ashita v4 |
|---|---|---|
| the new data | `addons\remapster_capture\data\new.txt` | `config\addons\remapster_capture\new.txt` |
| what you packed | `addons\remapster_capture\data\archive` | `config\addons\remapster_capture\archive` |

The file `settings.txt` next to `new.txt` says whether the box is on and where it is. Keep the archive. The addon reads it to know what you have already, so that nothing is stored twice.

## Install

First download it: the green button "Code" on this page, then "Download ZIP". In the zip, inside `remapster_capture-master`, is a folder `remapster_capture` with the file `remapster_capture.lua` in it. That inner folder is the addon.

Windower 4:

1. Copy the folder into the folder `addons` of Windower.
2. In the game, type `//lua load remapster_capture`
3. To load it at each start, add the line `lua load remapster_capture` to `scripts\init.txt`.

Ashita v4:

1. Copy the folder into the folder `addons` of Ashita.
2. In the game, type `/addon load remapster_capture`
3. To load it at each start, add the line `/addon load remapster_capture` to `scripts\default.txt`.

To update, copy the new folder over the old one. Your data stays. If you changed `wanted.lua`, keep a copy of it first.

## Commands

The addon records from the moment you load it. It says so in one line in the chat after each load and each login, such as `Recording on Asura. //rcap off stops it, //rcap missing shows what is still missing here.` If it does not record, that line says why.

With Windower the commands begin with two slashes, as in `//rcap`. With Ashita it is one, as in `/rcap`.

| command | what it does |
|---|---|
| `rcap` or `rcap status` | says whether it records, and if not, why. Counts the positions of this zone and this session |
| `rcap off` | stops recording |
| `rcap on` | starts it again |
| `rcap missing` | shows or hides the box with what is still missing |
| `rcap mark <note>` | records the place where you stand, with your note |
| `rcap pack` | makes a file for you to send, says where it is, and starts a new one |
| `rcap clear` | deletes the data that is not packed yet |
| `rcap clear all` | deletes that and the archive |
| `rcap yes` | the answer to the question that both `clear` commands ask |
| `rcap help` | lists the commands |

`rcap off` holds until you type `rcap on` or load the addon again, also if you change the zone or log in with another character. It is not saved, so each load starts with recording. While it is off, `rcap mark` does not work either, but `rcap pack` and `rcap clear` do. The addon still watches for fights and stores nothing of them, so that it does not take a monster that was chased in the meantime for an idle one.

After a `clear` the addon records the same positions again. If you sent them already, we get them twice.

## Send your data

1. Type `rcap pack`. The chat says where the file is.
2. Open [a new issue here](../../issues/new/choose), take the form "Send data", and drop the file into it.

### Terms for your data

<!-- The same text is in .github/ISSUE_TEMPLATE/data.yml. -->
Your data is yours. Do with it what you like, and share it with other projects too if you want.

If you send it to us through an issue, you allow Remapster to use and share it as we want. We credit you by your GitHub name. We take data only through issues.

## Good to know

**Only on retail servers.** A private server can have things in other places, so there the addon records nothing. It says so once after each load or login. It goes by the number of the server that the game itself has. Ashita has that number only from the lobby, where you choose your character, so there the name has to fit too. Such a check cannot stop anyone who wants to get around it, as you can change this code. It is there against mistakes. For the same reason we do not call the data verified.

**Monsters.** A monster may be on its way home after a chase. So once the addon has seen one fight, or claimed, hurt or charmed, it ignores that one until it has seen it dead. Going out of range and coming back does not count. If it dies out of your sight, or vanishes without dying, it stays ignored until you load the addon again. Two things can still put a wrong place into the data. A monster that comes into sight on its way home, after a chase that you did not see, looks idle and is recorded. And when you load the addon again or restart the game, it has forgotten who was in a fight.

**Things that walk.** The addon stores one position each time one appears, not a trail. It counts as appearing again after a minute out of sight. A position closer than 1 yalm to one that you have already is not stored again.

**What it leaves out.** Monsters and NPCs that the game adds to a zone for a while have places in its memory like those of pets, so they are left out. The same goes for some places that exist many times at once, such as those of Odyssey.

**It is easy on the game.** It looks twice a second, and the box is drawn by the loader. It writes once a minute if there is something new, and also when you change the zone, log out or pack. If the game crashes, you lose the last minute at most.

**Two games at once.** Two characters on one computer can use the same folder. The addon looks at what the other one has written, so most things are stored once. Now and then one can be in the file twice.

**If you had the old `remapster_capture`,** our own recorder before this one: its files in `data\captures` and `data\settings.xml` stay as they are. This version does not read them.

## For developers

`capture_core.lua` decides everything, `missing.lua` is the list of what we need, made by [a script in Remapster](https://github.com/Remapster/Remapster/blob/master/tools/gatherers/missing.py), and `on_windower.lua` and `on_ashita.lua` read the game. The tests need only Lua: `lua5.1 tests/run.lua` or `luajit tests/run.lua`.

The code is under the [Apache License 2.0](LICENSE). This project is not made or approved by Square Enix. FINAL FANTASY XI is a trademark of Square Enix.
