# LFG - Player Notes

An add-on for **World of Warcraft: Forever** that remembers everyone you grouped with and lets
you rate them. Your ratings show up at a glance in the Group Finder add-on
**LFG - How It Should Be** by Always Fourth (on CurseForge), in unit tooltips, and in the
add-on's own player list.

```
Groups
Grimbold Axe [x]                               60  [roles]     <- you rated a member "Avoid"
Stratholme

Lyra Dawn [*]                                  59  [roles]     <- "Great"
Scholomance
```

## What it does

- **Remembers who you played with.** Everyone in your party or raid is saved with class,
  level, role, the place (zone, or the dungeon once you enter it together), the date and how
  often you grouped. A `/reload` inside a dungeon does not lose the group.
- **Rate players:**
  - Rating: **Avoid**, **OK**, **Good**, **Great**. Click the selected one again to clear it.
  - Role: Tank, Healer, DPS. The role the group assigned is filled in for you.
  - Tags: Knows tactics, Friendly, Strong player, Fair looter, Ninja looter, Left early,
    Toxic, AFK, Reckless pulls, Weak player.
  - Free note.
- **Asks after a dungeon.** When you leave a dungeon, or the group ends inside one, after at
  least 5 minutes, a small "Rate your group" window opens with everyone who was there. It never
  opens in combat, and it does not open when everyone is already rated. You can turn it off, or
  turn it on for raids too. `/lfgnotes rate` opens it any time.
- **In LFG - How It Should Be:**
  - Groups, Solo Players and Whispers get an icon right after the name. For groups the icon
    belongs to the most notable member you know: anyone rated Avoid first, then the leader,
    then the best-rated member. Players you grouped with but did not rate get a grey dot
    (setting).
  - Hover the icon: everyone you know in that group, with rating, role, tags and note. Click
    it to open the player, right-click it to rate.
  - The row's hover tooltip gets a "Played with" section, above the host's click hints.
  - The details panel and the invite popup show the icon next to the player's name.
- **Unit tooltips:** hovering a player you know adds the rating line and the note.
- **Right-click menus** (unit frames, chat names, friends, guild): an "LFG Notes" entry to rate
  in one click or open the note.
- **Player list** (`/lfgnotes`): search by name, note or place, filter by rating and by class (one
  or more), sort by last seen, name, rating, times together or gear score. The detail panel lets you edit everything and has
  buttons for Whisper, Invite, Add friend (the rating becomes the friend note) and Delete.
  Right-click a row for the same actions. "+" adds a player by name.
- **Guild sync:** guild mates who also use the add-on share their ratings automatically.
  - Shared: rating, role, tags. Notes only when you share them: the setting "Share my notes too",
    or the "Share with guild" box per player. Guild ratings never change yours.
  - Where you have no rating yourself, the guild's shows instead (faded icon, "(guild)").
    One guild mate rating someone Avoid is enough for the Avoid icon, otherwise it is the
    average.
  - Tooltips and the player list name who rated what ("Guild: [icon] Bren Harrow (Tank)").
  - When you log in you get everything new from everyone online, and they get yours. Later
    changes go out a few seconds after your last click.
  - All your characters are one voice. Untick a guild mate under Guild sync > Guild members to
    ignore their ratings.
- **Gear score, with the date you saw it:** Forever's Group Finder sends no item level, and gear
  can only be inspected near a player. So the add-on remembers the last gear score it saw for
  everyone, with the date:
  - Group members are checked automatically when they come into inspect range (out of combat,
    a few seconds apart). Players you mouse over or target are checked too (setting).
    Inspections by other add-ons (tooltips, GearScore add-ons, the inspect window) are picked
    up as well.
  - The LFG rows show it after the name, with its age: `1850 today`, `1850 3d`, `1850 2w`. The
    tooltips show `GS 1850 · iLvl 58 · seen Dec 03 by Bren Harrow`.
  - It is the same number GearScore Forever and TacoTip show: the GearScoreLite formula, plus
    GearScore Forever's extra table for epics below item level 100.
  - Guild mates share the gear scores they saw. The newest value wins and names who saw it.
  - "Your group" (list window, minimap menu, `/lfgnotes rate`) shows the gear score of
    everyone in your group, for a quick check before the dungeon.
  - Values are kept for 90 days. Players you only inspected do not clutter your player list.
- **Minimap button:** left-click opens the list. Right-click opens a menu to rate your group,
  sync with the guild or change settings. EllesmereUI and other minimap bars collect it like
  any LibDBIcon button. `/lfgnotes minimap` shows or hides it.
- **History from day one:** if you use **ForeverDungeonJournal**, each character imports the
  runs it logged before this add-on was installed (party members per run), once.

## Commands

| Command | What it does |
|---|---|
| `/lfgnotes` | open or close the player list |
| `/lfgnotes rate` | rate your current group, or the last one |
| `/lfgnotes First Last` | open (or add) a player |
| `/lfgnotes import` | read this character's ForeverDungeonJournal runs again |
| `/lfgnotes sync` | ask your guild for new ratings now |
| `/lfgnotes minimap` | show or hide the minimap button |

## Install

1. Download `LFG_PlayerNotes-<version>-forever.zip` from the latest release.
2. Unpack it into `World of Warcraft\_forever_\Interface\AddOns\`, so that you get
   `AddOns\LFG_PlayerNotes\LFG_PlayerNotes.toc`.
3. Restart the game fully (a new add-on is only found at start-up).

LFG - How It Should Be is optional: without it you still get the tracking, the rating window,
tooltips, menus and the player list.

## Saved data

Account-wide (`LFG_PlayerNotesDB`), so all your characters share the same ratings. Each
rating remembers which of your characters made it. Names are stored as "First Last" (WoW
Forever names are unique per region).

## Notes

- Nothing in LFG - How It Should Be is changed on disk; the add-on hooks it at runtime. If a
  future version renames the hooked functions, the LFG part switches itself off with one chat
  message, and the rest keeps working.
- Inspecting is throttled (one request every 1.5 s at most), never happens in combat or while
  the inspect window is open, and skips players checked in the last 30 minutes.
- No /who lookups. The only traffic is guild sync: addon messages in the guild channel
  (AceComm, prefix `LFGPN1`), only while "Share ratings with my guild" is on. Nothing is sent
  during a chat lockdown; it goes out afterwards.
- Bundled libraries (LibStub, CallbackHandler, AceComm-3.0, ChatThrottleLib, LibDataBroker,
  LibDBIcon) are unmodified; see `Libs/THIRD_PARTY_NOTICES.txt`.

## License

GPLv3, see `LICENSE`.
