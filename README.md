# Carbonite 5.4.8 Upgraded

Carbonite (map, quests, guide, notes, warehouse) for Mists of Pandaria 5.4.8, upgraded for the **Stormgarde** private server. It is based on Carbonite 5.4.2 alpha 5 by Rythal and adds quest givers on the map, quest chains and the missing Pandaria quest data. (The WotLK 3.3.5a version lives at [Lidless-Grimfall](https://github.com/Lidless-Grimfall).)

Everything that is needed is in this repository:

| Folder | What it is |
| --- | --- |
| `Carbonite` | The map and the core. **Required** by all the others. |
| `Carbonite.Quests` | Quest log, watch list, quest givers. **Required** for everything listed under "What is new". |
| `Carbonite.Info` | Info bars |
| `Carbonite.Items` | Item data, loaded only when needed |
| `Carbonite.Notes` | Notes and favorites on the map |
| `Carbonite.Notes.Sample` | Sample addon for Notes (candy buckets). Needs `Carbonite.Notes`. |
| `Carbonite.Social` | Friends, guild, punks |
| `Carbonite.Transfer` | Moves Warehouse data between accounts |
| `Carbonite.Warehouse` | Items of your characters |
| `Carbonite.Weekly` | Weekly tasks |

## Installation

1. Exit the game. If you already have Carbonite, delete its old folders (or move them somewhere else). Your settings are kept, they are in the `WTF` folder.
2. Copy the `Carbonite...` folders into `Interface\AddOns\`. In a zip downloaded from GitHub they are inside the `Carbonite-5.4.8-Upgraded-main` folder: copy the folders in it, not the outer one.
3. Start the game and make sure `Carbonite` and `Carbonite Quest` are **enabled** in the AddOns list.

## What is new

### Quest givers on the map
| Icon | Meaning |
| --- | --- |
| Green **!** | The NPC has a quest for you according to the database |
| Yellow **!** | The game confirmed that the NPC is there: you talked to it, or pointed at it on the minimap |
| Blue **!** | Daily quest |
| Yellow **?** | A quest of yours can be turned in here |
| Blue **?** | A finished daily can be turned in here |
| Faded **!** or **?** | The NPC is above or below you, or not here now |

- Turn them on or off with the button of the Watch List, or right click on the map → **Show...** → **Show Quest Givers** / **Show Daily Quest Givers Only**. If the map is empty, check that *Daily ... Only* is not on.
- The **!** goes away when the quest is in your log or done, and while a quest can be turned in at the same NPC. If an earlier step of a chain is in your log, the later steps do not keep the **!** either.
- "Report to..." quests, which have no objective, count as ready to turn in.
- The **!** is as big as the **?** and does not grow when you zoom in.
- **Learned quest givers**: when you open a quest at an NPC that the database does not know, the addon remembers it.

The **!** is green on purpose: it comes from a database, so a quest can be shown that the game does not offer you yet (a hidden requirement, for example). What you see above the NPC is always right.

Quests too low or too high for you are hidden by the level filter in the Carbonite options. Set it as you like.

### Above or below you
Move the mouse over an NPC on the **minimap**. If the game shows an arrow before its name, the NPC is on another level (in a cave, up in a tower), and its icon on the Carbonite map is faded. The tooltip of the icon says **Below you** or **Above you**.

It also works without the mouse when you are within 25 yards: if the NPC has no name plate there, its icon is faded. This needs the name plates of friendly units to be on.

The icon is bright again when you see the name plate of the NPC, or when you go in or out of the cave.

The minimap does not tell what kind of icon is under the mouse, so an NPC that is there for another reason (a trainer, for example) can get a yellow **!** too.

### Quest Info and quest chains
A window with the details of the quest and its whole chain, showing which steps are done, in your log or still ahead. Open it with a right click on:
- a quest giver icon → **Quest Info (click a quest)...**
- a quest in the Watch List or in the quest log list → **Quest Info, Chain...**

### Quest Completion
Right click on a quest giver icon → **Quest Completion...** marks a quest done by hand. It asks before it changes anything and tells how many earlier steps of the chain will be marked too. Quests that are completed according to the server cannot be unmarked.

### Quest data for level 86-90
The original file was empty. 1769 Pandaria quests were added, 1418 of them with a quest giver.

### Starting zone of the pandaren
The Wandering Isle had no quests in the database at all. Its 72 quests are added, with quest givers, turn ins, targets and chains. Part of the missing quests comes from the database of [Questie](https://github.com/Questie/QuestieDB).

### Login or reload in combat
The client stopped the loading of the quests in combat, and no quest was shown until the next reload. Now the Quests and Social modules wait for the end of the combat, and the quests load faster.

### Starting zones of the goblins and the worgen
The Lost Isles and Gilneas were empty: their quests were stored under a map number that Carbonite does not know. Now they are on the map.

### Caves
In a cave that has its own map there were no quest givers, and the targets were in the wrong place. Now the cave is drawn at its real place in the zone, so everything is where it should be, and the distances are right too. The coordinates of Carbonite are those of the zone there. A quest giver on the surface above the cave can also appear: the database does not know the height.

### Instances
The original showed no map in some instances (Wailing Caverns, for example), because the server calls them by another name. Now:
- Every instance that has a map in the game has it in Carbonite too. On entry, and on the big map, you see the whole floor.
- **Bosses** are on the map with their picture. A killed one is gray with a check mark. Right click → **Goto** or **Mark as killed / alive**. The marks are cleared when the instance is reset, when your group breaks up, or when you have not been there for half an hour (raids: a week).
- A quest that asks for a boss points to the place where the game's own map has it, not to the place in the database, which was sometimes wrong. The addon learns the bosses of an instance when you are in it for the first time.
- **Floors**: the database does not know them, so every quest icon was on the first floor. Now the addon learns the floor when you talk to somebody, target them from near, or get further with an objective, and remembers it for all your characters. Until then the icon is on the floor you are on.
- Distances are in real yards.
- Quests of the zone outside are not drawn over the instance map, and a target outside does not pull the view away.

Other targets in instances (items to collect, normal enemies) still come from the database.

### The game's own quest points
For the quests in your log, in the zone you are in, the addon compares its data with the point on the default map. If they are far from each other, it uses the point of the game.

The server can be wrong too, so for a turn in the place in the database is kept if you have already talked to the NPC there, if the points of the game contradict each other, or if the database was right about the other NPCs of the zone.

### Switches of the Watch List
The four dots at the top are gray when they are off, and their tooltip says if they are on or off: quest targets on the map (green), Auto Track (purple), quest givers (yellow), quests of your party (light blue).

### Fixes of the original
- Marking the earlier steps of a chain marked wrong quests as done. Old wrong marks are repaired once after login, from the server's list.
- The second, third... target of a quest was often missing from the map until you selected it (857 targets of 511 quests).
- The distance of targets that are a single point was wrong.
- The turn-in place of a quest was always overwritten and the name of the NPC was lost.

## Chat commands

| Command | Action |
| --- | --- |
| `/carb` | List of the Carbonite commands |
| `/carb options` | Open the options |
| `/way` | Set a waypoint on the map |

## Tested

Played on Stormgarde with low level characters, the starting zone of the pandaren included. Of the instances, Wailing Caverns (map, quest targets) and Gnomeregan (bosses, a turn in on the second floor) were seen; learning the floor of the objectives was tested in simulation only. The level 86-90 quests, the learned quest givers and the confirmation window were tested in simulation only; reports are welcome. The other modules are unchanged.

An icon can be a yard or two away from the NPC: that is the precision of the database.

## Changed files

Changed since December 2026: `Carbonite/NxMap.lua`, `Carbonite/NxMapGuide.lua`, `Carbonite.Quests/NxQuest.lua`, `Carbonite.Quests/Carbonite.Quests.toc`, `Carbonite.Quests/Data/QuestNPC.lua`, `Carbonite.Quests/Data/Quests86-90.lua`, `Carbonite.Quests/Data/Quests1-10.lua`, `Carbonite.Quests/Data/Quests11-20.lua`, `Carbonite.Social/NxSocial.lua`.
New: `Carbonite.Quests/NxQuestGivers.lua`, `Carbonite/Gfx/Map/IconExclaimG.tga`, `Carbonite/Gfx/Map/IconQuestionB.tga`.

## Credits

- **Carbonite**: Carbon Based Creations, LLC
- Mists of Pandaria version: **Rythal**
- Level 86-90 quest data: [IrcDirk/Carbonite](https://github.com/IrcDirk/Carbonite)
- Part of the missing quests (The Wandering Isle): the database of [Questie](https://github.com/Questie/QuestieDB), used under the GPLv3
- Grimfall and Stormgarde editions: **Lidless**

## License

GNU General Public License v3 or later, see [LICENSE](LICENSE) and `Carbonite/Docs/CarboniteReadMe.txt`. Carbonite is a trademark of Carbon Based Creations, LLC.

## Feedback

Bugs, ideas and questions: please open an **issue** in this repository.
