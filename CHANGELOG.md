# Changelog

## 0.3.3

- LFG - How It Should Be 1.9.10 and later end the listing tooltip with click hints
  ("Shift + click to invite", "Ctrl + click to hide listing", "Right click for more options").
  The "Played with" section now goes above those hints again instead of below them. This also
  works when LFG - How It Should Be runs in another language. Without hints, the section stays
  at the end as before.
- Checked against LFG - How It Should Be 1.9.12 and ForeverDungeonJournal 3.0.6.

## 0.3.2

- The version is shown in every window's header (player list: `LFG - Player Notes v0.3.2`;
  the group window also names the add-on).

## 0.3.1

- Player list: class filter. Tick one or more classes (only classes in your list are offered,
  with their count). Right-click the button or choose "All classes" to show everyone again.

## 0.3.0

- Gear score: the last gear score seen for every player, with the date. Group members are
  checked automatically when they are in inspect range, and so are players you mouse over or
  target (setting). Inspections by other add-ons are picked up too.
- LFG - How It Should Be: the gear score and its age after the name (`1850 3d`), and the full
  line in the tooltips, details panel and invite popup.
- Same numbers as GearScore Forever and TacoTip (GearScoreLite formula plus GearScore
  Forever's table for epics below item level 100; checked against it on 3000 random gear sets).
- Guild sync shares gear scores too. The newest value wins and names who saw it. Works next to
  0.2.0 clients, which simply do not get gear scores.
- "Your group" window (`/lfgnotes rate`, minimap menu): gear scores of the current group.
- Player list: gear score in the detail panel, sort by gear score.
- New settings: check group members, check mouseover / target, show gear score, share gear
  scores.
- Needs a full game restart after updating (new file).

## 0.2.0

- Guild sync: guild mates who use the add-on share ratings, roles and tags automatically.
  Notes are shared only when you choose to (setting, or per player). You get new ratings at
  login and live while you are online. Guild ratings show where you have none (faded icon).
  You can ignore single guild mates or forget all guild ratings.
- Minimap button (LibDBIcon): left-click opens the list, right-click opens rate group, guild
  sync and settings. `/lfgnotes minimap` shows or hides it.
- Player list: new filters "Rated by guild" and "Played with me", a guild line and a "Share
  with guild" box in the detail panel, and guild status in the footer.
- `/lfgnotes sync`.
- Needs a full game restart after updating (new files).

## 0.1.0

- First version.
- Remembers everyone you grouped with: class, level, role, place, date and how often.
- Rate players (Avoid / OK / Good / Great), set their role, tick tags and write a note.
- "Rate your group" window after dungeons (at least 5 minutes, never in combat, skipped when
  everyone is rated). `/lfgnotes rate` opens it any time.
- LFG - How It Should Be: icon after the name in Groups, Solo Players and Whispers, a
  "Played with" section in the row tooltip, and the icon in the details panel and invite popup.
- Unit tooltips and right-click menus.
- Player list with search, filter, sort, detail editor, Whisper / Invite / Add friend / Delete.
- One-time import of ForeverDungeonJournal runs per character.
