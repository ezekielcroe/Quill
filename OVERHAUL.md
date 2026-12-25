# Quill overhaul plan

Quill helps a table follow its campaign: the calendar, the major events and threads, progress tracks that keep the group moving, and handouts from the GM. The GM banks ideas as they come and turns them into those things when they're ready.

Draft, 25 December 2026. This version reorganises the app around that description.

## Decisions so far

| Question | Decision | What follows |
|---|---|---|
| What does the table follow? | Calendar, events and threads, progress tracks, handouts | These are the only things players can be shown, apart from their own stats. |
| Where does the GM's material live? | In one bank of notes | Writing an idea down never asks what kind of thing it is. |
| How much does Quill know about characters? | Whatever stats the GM chooses, down to none | Custom sheets and formulas go. |
| What do players do? | Read only | Data flows one way, so there are no edit conflicts to resolve. |
| How do players join? | Browser page served by the GM's device | The native player mode and MultipeerConnectivity code go away. |
| Which games? | D&D, Wildsea, Daggerheart, 7th Sea, Call of Cthulhu, Cortex Prime and others | Each game is a small starter set, with no game rules in the code. |
| What is the main screen for? | Running the table | Everything else is a place to prepare for it. |
| What does the GM run it on? | iPad, Mac or an open iPhone Duo | Players on iPhones use the browser page. |
| What does the iPhone app do? | Holds the bank and nothing else, except on an open iPhone Duo | Ideas caught away from the table reach the iPad or Mac through iCloud. |
| Do players need notes between sessions? | Yes, with a way to save them | The player page has a Save button, and the GM can send the same file. |
| Does anyone play remotely? | No, everyone is at the table | No internet server and no logins. |

## Structure

```
Campaign
|- Note       the bank: text, picture, tags. Always GM only.
|
|- Calendar   months, weekdays and today's date
|- Event      on a date or a range of dates
|- Thread     a storyline, open or resolved
|- Track      segments, a number or dice, on a thread or alone
|  `- Step    what moved it, and when
|- Handout    text and a picture, on a thread or event or alone
|
|- Player     name, character and private link
|- Stat       a column the GM chose, with a value for each player
|- Tag        a name and colour for any note, event, thread or handout
`- Share history
```

That is 13 models, down from 23. An event can move several threads, and a note stays linked to whatever was made from it.

The sidebar goes from twelve rows to seven: Table, Bank, Calendar, Threads, Handouts, Players and Settings. Tracks live on the Threads and Table screens. Hosting and the sharing history move to the Table screen.

### Where the July ideas go

| July | Now |
|---|---|
| People, places and factions | Notes with a tag. To introduce one to the players, make a handout from it. |
| Secret sections on a person | A second handout, shared with whoever learns it |
| Rule references | Notes with a tag, or a handout if players need them |
| Event types | Tags |
| Cast of a thread | Notes linked to the thread |
| Clocks | Tracks. A clock that mixed successes and failures becomes two tracks. |
| Links typed inside text | Dropped. Threads, events, tracks and handouts link to each other directly. |

## Parts

Each part can be built and tested alone.

### A. Share model
Events, threads, tracks and handouts can be shared. Notes can't be, so nothing in the bank can reach a player by accident.

- Everything starts as GM only, including anything made from a note.
- Sharing records who received it and when.
- If a visibility setting can't be read, the item is treated as GM only.
- Tags stay with the GM, because a name like "secret cult" would give something away.
- A shared track or handout never names a thread the player can't see.
- The GM chooses whether players can see today's date.

### B. Player links
Each player in the roster gets a private link, shown as a QR code. The link identifies the player, so device names are no longer used. Resetting a link cuts off the old one.

Players scan again at the start of each session, because the GM device's address can change between networks.

### C. Table server
The app serves the page and keeps a live one-way stream open to each player. It uses A to decide what a player may see and B to know which player is asking. All of the filtering for players happens in `PlayerNotes.swift`, and the page, the saved file and the live updates are built from its result.

One device hosts at a time. A GM can prep on a Mac and run the session from an iPad, with iCloud carrying the campaign between them.

### D. Player page
- The newest share sits at the top, followed by the date and events, threads with their tracks, and handouts.
- A track shows how far it has come and how far is left, along with anything the GM has shown about what moved it.
- A player's own stats appear above everything else. The GM turns this on for each stat, so hit points can be shown while a hidden one stays hidden.
- When the GM shows today's date, the phase of each moon comes with it.
- If the connection drops, the page keeps its contents and catches up when it reconnects.
- Taking a share back removes it from the page, though the player may already have read it.

**Saving notes.** A Save button gives the player one file holding everything they know so far, with images included. It opens in any browser without a connection. Each save is a full copy, so the newest file replaces the older ones.

- The file holds only what was shared with that player.
- Taking a share back later doesn't change a file that was already saved.
- The GM can send the same file to any player by AirDrop or message. This covers absent players, and browsers that object to saving from a plain HTTP page.

### E. The bank
```
+----------------------------------------------------------------------+
| BANK                                                     Tags   Find |
+------------------------+---------------------------------------------+
| Write or paste an idea | [Unused 14]  [Used 32]  [All 46]            |
|                        | Mo the innkeeper owes the cult money   Make |
|                        | Bell rings under the lake at low tide  Make |
| Tags  Picture    [Add] | Festival is three days after the storm Make |
+------------------------+---------------------------------------------+
```

**Getting ideas in.** One box, always a keystroke away from any screen. The first line becomes the title, and tags are optional. A picture can be a note by itself. Pasting a long document offers to split it into separate notes, so a GM can bring in what they already have.

**On an iPhone.** Quill opens straight to the bank of the campaign used last. The GM can write, tag, find and edit notes there. Making and sharing things from them happens on the iPad or Mac.

**On an iPhone Duo.** Opening the phone shows the whole app, and closing it goes back to the bank. Opening it again returns to the same screen. A session keeps running while the phone is closed, and the bank says so. A sheet that is open when the phone closes is dismissed.

**Making something from a note.** Make offers Event, Thread, Track or Handout, using the whole note or the part that is selected.

- The new item starts as GM only with a copy of the text, so the GM can trim it before anyone sees it.
- The note stays in the bank, marked as used and linked to what came of it. One note can lead to several things.
- A note can also be attached to a thread or event that already exists.
- Share on a note makes a handout and asks who receives it, in one go. It shows the exact text that will be sent.

### F. Tracks
One model with three shapes covers the games on the list:

| Shape | Examples |
|---|---|
| Segments | Wildsea tracks, Daggerheart countdowns, the clocks Quill has today |
| Number | Daggerheart Fear, 7th Sea Danger Points |
| Dice | Cortex Prime Doom pool |

Moving a track takes one tap. The GM can add a few words about what moved it. Those words stay with the GM unless they switch on **Show to players**.

### G. Players and stats
The Players screen has a table for each player: the stat in the first column, its value in the second, and Max, Min and Note as columns the GM can switch on or off. A GM who leaves character sheets to the players adds no stats, and sees names, characters and codes.

```
Ana                              [code] (...)
Sister Wren
Stat            Value       Max   Min   Note
HP            -  24  +      31    -10   Poisoned until dawn   (...)
AC            -  15  +                                        (...)
New stat
```

- Every table has the same rows. Typing in the empty last row adds a stat to all of them, and it can be renamed, moved, shown to players or deleted in its row. A player who doesn't use it has no value there.
- A value is a number, a die such as d8, or a few words. Numbers and dice change with one tap, here or on the Table screen. Typing -7 over a number takes 7 away, and typing 24/31 fills in the maximum too.
- A number stops at its maximum and minimum. With a maximum and no minimum, it stops at 0.
- Switching a column off hides what is in it and stops it having any effect. Switching it on brings everything back.
- Players see their own value and maximum, for the stats the GM shows. Minimums and notes stay with the GM.
- Where the columns don't fit, notes move below their stat.

### H. Table screen
Everything a session needs is on this screen, in panels. Each panel works in place, and a tap on a name opens the full record.

```
+----------------------+----------------------+------------------------+
| TODAY                | THREADS AND TRACKS   | SESSION                |
| Day 3 of Harvest - + | Who sank the Merrow? | [x] Ana  [x] Ben  [ ] Cy|
| Next: the fair, in 2 |   The Watch  3/8 - + +------------------------+
+----------------------+ Other tracks         | PLAYERS                |
| READY TO SHARE       |   Fear       5   - + | Ana   HP 24/31  AC 15  |
| Torn letter  [Share] |                      | Ben   HP 12/18  AC 13  |
| From the bank...     |                      | Cy    HP 30/30  AC 17  |
+----------------------+                      |                        |
| PLAYERS CAN SEE      |                      |                        |
| Inn map, 20:02 Party |                      |                        |
+----------------------+----------------------+------------------------+
```

- **Today** moves the date back or forward a day, lists that day's events, and names the next one.
- **Ready to share** holds handouts nobody has yet. Those for one of today's events come first. Sharing takes two taps: **Share**, then who receives it. A note from the bank can be trimmed and shared from here too.
- **Players can see** lists what is shared now, the latest first. The GM can add someone or take it back there. The full history is one tap away.
- **Threads and tracks** lists each open thread with its tracks, then the tracks that stand alone.
- **Session** starts and stops hosting and shows who is connected. A tap on a name opens that player's code.
- **Players** has each value in a compact box, such as 24/31, with any notes below. It disappears if there are no stats.

The panels take three columns, two or one, depending on the room and the text size. On an iPhone Duo that is partly folded, an equal number go on each side of the fold. In one column, Today and Session come first, then Ready to share. In portrait an iPad opens a campaign with the sidebar tucked away, which leaves room for two. Quill keeps the screen awake while it is hosting.

### How it looks
The design comes from the table: dice, paper and the campaign's own sky.

| What | How it looks |
|---|---|
| Tracks | A die with a facet for each segment, which fill as the track moves. A dice pool shows each die in its own shape. |
| Who can see something | Teal is anything players can see and indigo is the GM's own. Each player is a hexagon with their initial. |
| Names and text the GM wrote | A serif typeface. The app's own words stay in the system one. |
| Dates | A night sky with the moon in its phase, on the Table, the calendar, the campaign list and the players' page |
| Handouts | Sheets of paper with a turned corner in the colour of who can see them |
| Threads | A strand that its events and tracks hang from |
| Calendar events | Bars in the colour of their first tag, running over every day they last |

The colours are in `Assets.xcassets`, the shapes and layouts in `Quill/Design`, and the players' page repeats both in `player.css`.

### I. Starter sets
A starter set is a data file that names a game's usual stats, tracks and tags. The stats become the first rows of every player's table. The GM can change any of it afterwards. Adding a game means adding a file.

**Built.** The New Campaign sheet has a Game picker and the calendar's options: months, first year, leap years and moon phases. Choosing a game fills in its usual calendar, which can be changed before or after creating the campaign. The lists below are first guesses, to be checked against the rulebooks. The files are in `Quill/Starters`.

| Game | Stats | Track | Calendar |
|---|---|---|---|
| D&D | HP, AC, Passive Perception | None | Own months |
| Call of Cthulhu | HP, Sanity, Luck | None | January to December from 1925, with leap years and the moon |
| Daggerheart | HP, Stress, Hope | Fear, up to 12 | Own months |
| 7th Sea | Wounds, Hero Points | Danger Points | Own months |
| Cortex Prime | Stress | Doom pool, starting at d6 d6 | The sheet's usual one |

Each also adds three to five tags. For Wildsea, or any game without a file, the GM chooses Any other game and fills in the table.

| Game | Stats | Tracks |
|---|---|---|
| D&D | HP, AC, passive Perception | |
| Call of Cthulhu | HP, Sanity, Luck | |
| Daggerheart | HP, Stress, Hope | Fear |
| 7th Sea | Wounds, Hero Points | Danger Points |
| Cortex Prime | Stress dice | Doom pool |

These are a first guess and need checking against your rulebooks. If you plan to publish Quill, the use of game names and text also needs a licence check.

## What happens to the code

| Outcome | Code |
|---|---|
| Stays | Calendar maths, share history, table server, page design, QR codes, saved notes |
| Changes | Events, threads, clocks (become tracks), handouts, roster, `PlayerNotes`, sidebar |
| New | Bank, tags, stats, Table screen |
| Goes | Entities, custom sheets, formulas, rule references and typed links, along with the old sync, player mode and unused help files. About 4,400 lines, a little over 40% of the app. |

Everything that goes stays in the git history at `5dd7f1c`.

## Order of work

1. **Safe base (done).** *Done when the suite runs without crashing.*
2. **Share model (A) (done).** *Done when tests show that nothing reaches a player unless it was shared with them.*
3. **Links, server and player page (B, C, D) (built, not yet tried on phones).** *Done when an iPhone and an Android phone join by QR code, receive different secrets, catch up after being locked, and save notes that open with Wi-Fi off. Run it once hosted from a Mac and once from an iPad.*
4. **Reorganise (done).** Put the new models in place, remove what goes, and fit the existing calendar, thread, track and handout screens and the player page to them. *Done when the app builds with no unused files, and the privacy tests pass on the new models.*
5. **The bank (E) (built, iCloud not yet tried).** *Done when an idea can go from typing to a shared handout without leaving the screen, a pasted document becomes separate notes, and a note written on an iPhone turns up on the iPad.*
6. **Players and stats (G) (done).** *Done when a GM with no stats and a GM with six both have a screen that suits them.*
7. **Table screen (H) (done).** *Done when a GM can run a mock session from it alone.*
8. **Starter sets (I) (built, lists to be checked),** beginning with D&D and Call of Cthulhu. *Done when a new campaign is ready to use from its first screen.*
9. **Clean-up (done, ahead of step 8).** Run `/deslopify` and a VectorLab audit over the whole app. *Done when every archived item can be restored and every screen passes.*

Steps 5 to 8 apply VectorLab's guidance in SwiftUI.

## Tested so far

A small throwaway server and two WebKit pages, all on one Mac:

- A share appeared on the right pages in under 20 ms.
- A secret sent to one player did not reach the other.
- After the server stopped and restarted, the page reconnected and caught up by itself.
- An unknown link was refused.
- The July Mac permissions blocked hosting. Step 3 allows incoming connections, which fixed it in this test.

Step 3 itself, checked by 16 automated tests (some over an actual connection), in a browser at phone and desktop widths, and by hand on an iPad simulator:

- Two players received different pages, and updates reached open pages without a reload.
- Links that were reset, unknown or belonged to an archived player were refused. An open page with a reset link says so.
- Text containing code stays text, on the page and in the saved file.
- The saved file needs no network or scripts, and its links open the entry they name.
- When the GM leaves Quill on an iPad, pages keep updating for about 30 seconds. After that they say they are waiting, and they reconnect when Quill returns.
- With several networks on one device, the code uses Wi-Fi unless the GM picks another.

Still to test with your own devices, to finish step 3:

- An iPhone and an Android phone joining over Wi-Fi, being locked for a while, and catching up.
- Saving from the page in Safari and in Chrome on Android, which has [tightened its rules on insecure downloads](https://blog.chromium.org/2020/02/protecting-users-from-insecure.html). If a browser refuses, the GM can send the file with Send Notes.
- Hosting from a Mac to phones. A test copy on this Mac served a page and a saved file to the same Mac, and refused a wrong link.
- Hosting from a physical iPad, including Split View beside a rulebook.

The share model, checked by 60 automated tests and by hand on an iPad simulator:

- New items of every kind stay with the GM, and so does anything whose visibility setting is damaged.
- Imported pictures are shrunk to 2048 pixels and lose their location data.

Syncing the new fields through iCloud is untested.

Step 4, on 25 December 2026: 57 tests pass and both apps build without warnings from Quill's code. Five privacy rules were broken on purpose in a copy, and the tests caught each one.

- Every section was used by hand on an iPad simulator, and the main ones in a narrow window on an iPhone simulator.
- The player page was read in a browser at 375 and 1280 pixels wide while the iPad hosted. Changes arrived without losing the reader's place, and unsharing a track removed it from an open page.
- On the Mac, each screen and most sheets were looked at on sample data, mostly in dark mode. Nobody has clicked through the Mac app yet, because macOS did not let Claude control it.

Step 5, on 25 December 2026: 71 tests pass, 14 of them on the bank, and both apps build without warnings from Quill's code. The five privacy rules were broken one at a time in a copy, and the tests caught each one by itself.

- On an iPad simulator, an idea went from typing to a handout shared with one player without leaving the bank. Text left out of the handout stayed in the note only.
- Pasted text was split into three notes. A picture became a note, then a handout, and the handout stayed after the note was deleted.
- One selected word became a track, a note was linked to an existing thread, and Find turned up a note by a word inside it.
- On an iPhone simulator, notes were written, tagged, opened, archived and restored, and the bank switched between two campaigns.
- On the Mac, the new screens were looked at on sample data in light mode. Clicking through them is still to do.

Still to test with your own devices, to finish step 5: a note written on an iPhone turning up on the iPad through iCloud.

Step 6, on 25 December 2026: 82 tests pass, 11 of them on stats, and both apps build without warnings from Quill's code. Two privacy rules were added, that a stat stays hidden until the GM shows it and that nobody sees another player's value. All seven rules were broken one at a time in a copy, and the tests caught each one.

- On an iPad simulator, stats were added, renamed, reordered and deleted, and values were tapped, typed, subtracted and cleared, in portrait and landscape.
- While the iPad hosted, two players' pages were read in a browser. A tap on HP, and hiding HP, each reached an open page in under half a second. The saved copy holds the same stats as the page.
- On the Mac, a campaign with six stats and one with none were looked at on sample data in light mode. Clicking through them is still to do.

Step 7, on 25 December 2026: 93 tests pass, 9 of them on the Table screen's rules and layout, and both apps build without warnings from Quill's code.

- A mock session was run on an iPad simulator from the Table screen alone, with one player's page open in a browser. It covered starting and stopping hosting, moving the date to an event, moving and sharing a track, changing HP, sharing a handout in two taps, sharing two notes from the bank, writing a new note, and taking something back.
- The page followed each shared change. HP, which is hidden from players, never appeared on it.
- One, two and three columns were looked at on the iPad, in portrait and landscape, and three columns in dark mode.
- The tests found that hosting could move to another port when it restarted straight away, which would have made every player's code useless. It now keeps its port, and two tests cover it.
- On the Mac, the screen was looked at in light and dark mode, at two sizes, with and without stats. Clicking through it is still to do.

Step 9, on 25 December 2026: 108 tests pass and both apps build without warnings from Quill's code. The seven privacy rules were broken one at a time in a copy, and the tests caught each one. [The clean-up report](deslopify-report.md) lists every fault and fix.

- On an iPad simulator, a note, event, thread, track and handout were each archived, found and restored.
- On an iPad simulator, every section was looked at in portrait and dark mode, along with an event, thread, track and handout. The campaign list and the Table screen were also looked at in landscape and light mode.
- The bank was looked at on an iPhone simulator in light and dark mode. The bank there, and the Table, a thread and a handout on the iPad, were also tried with large text.
- On the Mac, the screens and most sheets were looked at on sample data, in light or dark mode. Undo in the menu was tested by a copy of the app that uses its own menu. Clicking through the Mac app is still to do.
- With the campaign file locked, Quill said that a change wasn't saved, and said so again when a second try failed.
- The player page was measured in a browser at 375 and 1280 pixels, in light and dark mode.

**Step 8, on 25 December 2026.** All 139 tests pass and the Mac app builds. Dates agree with the system calendar over about 300 years, and the moon is within a day of seven known eclipses. On the iPad simulator, campaigns made for Call of Cthulhu and D&D open ready to use, a stat table was filled in by hand, and an event on a leap day moved to 28 February in a year without one. The table, the calendar and the New Campaign sheet were checked in large text, and the sheet on the iPhone. Not tried yet: a phone over Wi-Fi, iCloud, and an actual iPad.

**New look and iPhone Duo, on 26 December 2026.** All 161 tests pass, 22 of them new, and the Mac app builds. [The clean-up report](deslopify-report.md) lists what was tidied and fixed afterwards.

- On an iPhone Duo simulator, the main screens were looked at open in both directions, half folded like a book and like a laptop, and closed. Light and dark mode, very large text and an empty campaign were each looked at too.
- The phone was closed and opened again on an event, and it returned to that event. While it was closed, a player's page still loaded.
- Moving the date, a stat, a track and who can see it were each tried by tapping.
- On an iPad mini simulator, the main screens were looked at in portrait and landscape. The bank was looked at on an iPhone 17e simulator.
- On the Mac, the Table and Threads were looked at in dark mode, drawn off screen. Clicking through the Mac app is still to do.
- The player page was looked at in a browser at 375 and 1280 pixels, in light and dark mode.

Not tried yet: a physical iPhone Duo, Split View on one, and VoiceOver.

Decided on 26 December 2026:

- The lists of stats for each game stay as a starting point, and each GM can change them.
- Deleting can't be undone, and archiving can. That is enough.
- Anything restored from the archive comes back as GM Only, until the GM shares it again.
- Months can be dragged into a new order in Settings.

## Limits of a page served by the GM

- Players must be on the same network. Guest Wi-Fi that keeps devices apart will block it, in which case a phone hotspot is the fallback.
- On an iPad, Quill has to stay on screen, because [the system cuts the connection when an app is suspended](https://developer.apple.com/forums/thread/802375). If the GM switches away for more than about 30 seconds, player pages keep their contents and catch up when Quill returns. A Mac only has to stay awake.
- Players can't open their page once the GM closes Quill, so they rely on saved notes between sessions.
- The page uses plain HTTP, so someone on the same network with the right tools could read it.

## Assumptions

- The app has never been used, so there is no data to keep. Models can change freely until the first release, which needs a migration plan.
- D&D is the first starter set, since Quill was conceived for it. Call of Cthulhu is the contrasting second one, because it leans on handouts more than tracks.
- GMs who don't track stats expect players to keep their own sheets outside Quill, since players only read.
- Quill can require iOS 18 and macOS 15 or later, which SwiftUI needs to know what part of a note is selected.

## Sources for the game details

- Daggerheart: [community SRD](https://callmepartario.github.io/og-dhsrd)
- 7th Sea: [GM basics cheat sheet](https://cheatography.com/neorael/cheat-sheets/7th-sea-gm-basics)
- Cortex Prime: [dice pools reference](https://www.killershrike.com/Cortex/Heroic/Fantasy/DicePools.aspx)
- Wildsea: [Wild Words SRD](https://wildwords-srd.com/srd-pages/wildsea) and [a GM section review](https://jama.neocities.org/wildsea-gm-section-review)

These are mostly fan references read through search summaries, so treat them as a starting point.
