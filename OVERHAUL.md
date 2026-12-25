# Quill overhaul plan

Quill helps a GM run the table and hand notes, details and secrets to chosen players, who read them on any device with a browser.

Draft, 24 December 2026.

## Decisions so far

| Question | Decision | What follows |
|---|---|---|
| What do players do? | Read only | Data flows one way, so there are no edit conflicts to resolve. |
| How do players join? | Browser page served by the GM's device | The native player mode and MultipeerConnectivity code go away. |
| Which games? | D&D, Wildsea, Daggerheart, 7th Sea, Call of Cthulhu, Cortex Prime and others | Each game is a template file, with no game rules in the code. |
| What is the main screen for? | Running the table | Prep moves to a second space. |
| What does the GM run it on? | iPad or Mac | The iPhone version of the app goes away. Players on iPhones use the browser page. |
| Do players need notes between sessions? | Yes, with a way to save them | The player page gets a Save button, and the GM can export the same file. |
| Does anyone play remotely? | No, everyone is at the table | No internet server and no logins. |

## Parts

Each part can be built and tested alone. The arrows show what each one hands to the next.

```
G Templates --> H Prep --> A Share model --> C Table server --> D Player page
                               ^                   ^
F Trackers --> E Table screen -+     B Player links +
```

### A. Share model
The thing a GM reveals is a **share**: a title, some text and an optional image. It can be attached to a person, place, thread or event, or stand alone as a handout.

- Everything starts as GM only, including new events and descriptions.
- Each person or place gets its own visibility, plus a GM notes field that is never sent to players.
- Sharing records who received it and when.
- If a visibility setting can't be read, the item is treated as GM only.

### B. Player links
Each player in the roster gets a private link, shown as a QR code. The link identifies the player, so device names are no longer used. Resetting a link cuts off the old one.

Players scan again at the start of each session, because the GM device's address can change between networks.

### C. Table server
The app serves the page and keeps a live one-way stream open to each player. It uses A to decide what a player may see and B to know which player is asking. All of the filtering for players happens in `PlayerNotes.swift`, and the page, the saved file and the live updates are built from its result.

One device hosts at a time. A GM can prep on a Mac and run the session from an iPad, with iCloud carrying the campaign between them.

### D. Player page
- The newest share sits at the top, followed by everything that player knows, grouped by people, places and so on.
- Trackers the GM has made public appear here too.
- If the connection drops, the page keeps its contents and catches up when it reconnects.
- Taking a share back removes it from the page, though the player may already have read it.

**Saving notes.** A Save button gives the player one file holding everything they know so far, with images included. It opens in any browser without a connection. Each save is a full copy, so the newest file replaces the older ones.

- The file holds only what was shared with that player.
- Taking a share back later doesn't change a file that was already saved.
- The GM can export the same file for any player and send it by AirDrop or message. This covers absent players, and browsers that object to saving from a plain HTTP page.

### E. Table screen
Sharing takes two taps: **Share**, then who receives it. There is no separate push step.

```
+--------------------------------------------------------------------+
| Session 12, Day 3 of Harvest     Find       Ana on  Ben on  Cy off |
+------------------+---------------------------+---------------------+
| NOW              | READY TO SHARE            | TRACKERS            |
| The Drowned Inn  | Torn letter       [Share] | Fear         5      |
| Vex              | Mark on Vex's arm [Share] | Cult ritual  3 of 6 |
| Innkeeper Mo     | Map of the cellar [Share] | Doom         d6 d8  |
| + Pin            | + Quick note              | + Tracker           |
+------------------+---------------------------+---------------------+
| SHARED  20:14 Torn letter to Ana, Ben    20:02 Inn map to everyone |
+--------------------------------------------------------------------+
```

In iPad portrait or Split View the columns stack, with Ready to share at the top. Quill keeps the screen awake while it is hosting.

### F. Trackers
One model with three shapes covers the games on the list:

| Shape | Examples |
|---|---|
| Segments | Wildsea tracks, Daggerheart countdowns, the clocks Quill has today |
| Number | Daggerheart Fear, 7th Sea Danger Points |
| Dice | Cortex Prime Doom pool |

### G. Templates
A template is a data file that names the kinds of things in a game, their fields and the starting trackers. Adding a game means adding a file. Call of Cthulhu's template leans on clues and handouts, which part A already covers.

The field lists need checking against your rulebooks. If you plan to publish Quill, the use of game names and text also needs a licence check.

### H. Prep space
The existing editors for people, threads, events, the calendar and custom fields live here. The table screen opens them when needed.

## What happens to the July code

| Outcome | Code |
|---|---|
| Stays | Calendar maths, threads, events, entities, router, most tests |
| Changes | Visibility defaults, clocks (become trackers), roster, GM screens |
| Goes | `PushSerializer`, `PayloadV2`, `PushReceiver`, `SessionCoordinator` and `PlayerViews` (about 1,950 lines), plus unused help, hint and sync-status files (467 lines) |

Removing the native player mode also removes four faults from the review: the shared iPhone slot, the stale rows left by each push, the two campaigns with one ID, and joining players getting stuck on the waiting screen.

## Order of work

1. **Safe base (done).** Commit the July rewrite and repair the test setup. *Done when the suite runs without crashing.*
2. **Share model (A) (done).** *Done when tests show that nothing reaches a player unless it was shared with them.*
3. **Links, server and player page (B, C, D) (built, not yet tried on phones),** using the VectorLab skills for the page. *Done when an iPhone and an Android phone join by QR code, receive different secrets, catch up after being locked, and save notes that open with Wi-Fi off. Run it once hosted from a Mac and once from an iPad.*
4. **Remove the old sync, player mode and iPhone version,** then run `/deslopify`. Handouts replace the older image models, so those go too. *Done when the app builds with no unused files.*
5. **Table screen and trackers (E, F),** applying VectorLab's guidance in SwiftUI. *Done when a GM can run a mock session without opening prep.*
6. **Templates (G),** starting with D&D and Call of Cthulhu. *Done when a new campaign is ready to use from its first screen.*
7. **Prep space (H).** *Done when every archived item can be restored and every field can be filled in on an iPad.*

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
- Hosting from a Mac. The build has the permission it needs, but nobody has hosted from it yet.
- Hosting from a physical iPad, including Split View beside a rulebook.

The share model, checked by 60 automated tests and by hand on an iPad simulator:

- New items of every kind stay with the GM, and so does anything whose visibility setting is damaged.
- Imported pictures are shrunk to 2048 pixels and lose their location data.

Syncing the new fields through iCloud, and running the new version on a Mac, are untested.

## Limits of a page served by the GM

- Players must be on the same network. Guest Wi-Fi that keeps devices apart will block it, in which case a phone hotspot is the fallback.
- On an iPad, Quill has to stay on screen, because [the system cuts the connection when an app is suspended](https://developer.apple.com/forums/thread/802375). If the GM switches away for more than about 30 seconds, player pages keep their contents and catch up when Quill returns. A Mac only has to stay awake.
- Players can't open their page once the GM closes Quill, so they rely on saved notes between sessions.
- The page uses plain HTTP, so someone on the same network with the right tools could read it.

## Assumptions

- The app has never been used, so there is no data to keep. Models can change freely until the first release, which needs a migration plan.
- D&D is the first template, since Quill was conceived for it. Call of Cthulhu is the contrasting second one, because it leans on handouts more than trackers.

## Sources for the game details

- Daggerheart: [community SRD](https://callmepartario.github.io/og-dhsrd)
- 7th Sea: [GM basics cheat sheet](https://cheatography.com/neorael/cheat-sheets/7th-sea-gm-basics)
- Cortex Prime: [dice pools reference](https://www.killershrike.com/Cortex/Heroic/Fantasy/DicePools.aspx)
- Wildsea: [Wild Words SRD](https://wildwords-srd.com/srd-pages/wildsea) and [a GM section review](https://jama.neocities.org/wildsea-gm-section-review)

These are mostly fan references read through search summaries, so treat them as a starting point.
