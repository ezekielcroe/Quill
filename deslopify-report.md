# Clean-up report: Quill

26 December 2026. It covers two passes: step 9 of [the overhaul plan](OVERHAUL.md), and the new look with its iPhone Duo support.

## Summary

Quill is an iPad and Mac app for running a tabletop campaign, with a small iPhone version that holds the bank of notes. Players read what the GM shares in a browser page that the GM's device serves.

The iPad, iPhone and Mac versions build without warnings and all 161 tests pass.

The first pass covered the whole app and the player page. Its most serious faults were about losing work: a change that failed to save gave no warning, and Undo stayed greyed out on the Mac.

The second pass covered the new look and the iPhone Duo work. It removed repeated code, split the longest files, and fixed ten faults, none of them critical. Afterwards came two changes you asked for: restored items come back as GM Only, and months can be dragged into a new order.

Nothing has been tried on a physical iPhone, iPad or Android phone, and nobody has clicked through the Mac app, because macOS did not let Claude control it. Dragging a month was tried on the Mac with a simulated mouse.

Assumptions: there is no saved data to protect, since you said the app has never been used. In the second pass I kept to cleaning and fixing, and did not change the design.

## How to run and verify

Open `Quill.xcodeproj` in Xcode, choose an iPad simulator or My Mac, and press Run. To run the tests, choose an iPhone or iPad simulator and press ⌘U.

## Changes made

### Second pass: the new look and iPhone Duo

Shared pieces that had several copies now have one:

- `RowLink` in `Support.swift` is the row that opens something, with its arrow. It replaces about ten copies.
- `NightCard` in `Night.swift` is the card with the night sky across its top, used for today, the month and a campaign's cover.
- `NoteLabel` in `BankViews.swift` is how a note looks in a list. The bank and the sheet that shares from it used to have one each.
- `Columns.swift` holds the sums that the column layouts share.
- `ShowArchivedItem`, `PanelDivider`, `StepButton.width` and `ShownToPlayersToggle` do the same for smaller things.

Long files were split where they covered two subjects. No view file is over 400 lines now.

| New file | What it holds | Came from |
|---|---|---|
| `Design/Columns.swift`, `Design/TwoPanes.swift` | Fitting cards into columns, and two panes on either side of a fold | `Fold.swift` |
| `Design/Meter.swift` | The bar or row of marks for a stat | `FacetGauge.swift` |
| `Views/TrackRow.swift` | A track in a list, with its buttons and dice | `TrackViews.swift` |
| `Views/CaptureBox.swift` | Writing a new note | `BankViews.swift` |
| `Views/TableColumns.swift` | Arranging the panels on the Table | `Panel.swift` |

Four small changes you can see came with the clean-up:

- The arrow in some rows sits slightly further from the label beside it.
- Notes in Share from the Bank show two lines of their text, up from one.
- Pressing a campaign's cover dims the whole card.
- With stats but no players, the Table no longer leaves room for stats.

I compared pictures of the main screens from before and after. They cover the Mac, an iPad mini, and an iPhone Duo open, half folded both ways and closed. On the open Duo I also compared dark mode and very large text. The other differences were the times in the sample campaign and the fixes below.

### After your answers

- **Restoring.** Anything players could see comes back as GM Only, and the sharing history says that it was taken back. Undo brings back both the archiving and the sharing. The note at the top of an archived item says what restoring does.
- **Months.** Each month in Settings has a handle to drag, and a line shows where the month will go. VoiceOver offers Move Up and Move Down instead. A leap day goes with its month, and events stay the same number of days apart. The code is in `MonthRows.swift`.
- On the Mac, the rows for months and weekdays no longer repeat the word "Name".

### First pass: clean-up, with one change you can see

- Sheets share one set of Cancel and Add buttons, one name field and one size rule, in `Sheets.swift`. Each sheet had its own copy.
- The list of current players, the trimming of typed text and several rows each have one version now.
- Moon phases and other repeating cycles are gone, because nothing let a GM add one. This is the change you can see, though only a calendar that already had cycles would show it.
- `Info.plist` no longer claims a `.quill` file type that nothing opened.
- Your personal Xcode settings are no longer tracked by git. The files are still on your disk.

### First pass: fixes

All its faults in the next section are fixed, with 16 more tests. Three files are new: `EditFields.swift` for text that is saved when you leave it, `UndoViews.swift` for the Undo menu and button, and `RootView.swift`, which was split out of `QuillApp.swift`.

## Bugs found

### Second pass

| Severity | What happened | Where | Status |
|---|---|---|---|
| Low | With VoiceOver, trying to move a track that was already full or empty added an Undo step that did nothing. | `TrackRow.swift` | Fixed, with a test |
| Low | Sharing history said "the party" for a player whose name is Party. | `ShareHistoryView.swift` | Fixed, with a test |
| Medium | On an iPhone Duo, closing the phone while writing a note and adding it there left an empty New Note sheet over the Table on reopening. | `Router.swift`, `CaptureBox.swift` | Fixed, with a test, and tried on the simulator |
| Low | With stats but no players, the Table left an empty column. | `CampaignTable.swift` | Fixed, with a test |
| Low | "Nobody" was shown in teal, the colour for things players can see, when everyone an item was shared with had left. | `AudienceMenu.swift` | Fixed |
| Low | A handout shared only with players who had left was listed as shared, although the Table offered it as ready to share. | `HandoutViews.swift` | Fixed |
| Low | The time of a track's move was cut off in a narrow column. | `TrackViews.swift` | Fixed |
| Low | Undo named a combined change after its last part, so sharing a note from the bank showed as "Change Visibility". | `Undo.swift` | Fixed, with a test |
| Low | At very large text sizes the calendar's first year was cut off to "4…". | `EditFields.swift` | Fixed |
| Low | At very large text sizes the moon's phase was broken into "Wax-ing gib-bous". | `TodayCard.swift` | Fixed |

### First pass

| Severity | What happened | Where | Status |
|---|---|---|---|
| High | A change that failed to save, for example on a full device, gave no warning and was lost on closing the app. | `Undo.swift`, `RootView.swift` | Fixed. Quill says so and offers Try Again. |
| High | Undo stayed greyed out in the Mac menu after a change, and the iPad had no Undo button. | `Undo.swift`, `UndoViews.swift` | Fixed on both, and on iPhone. |
| High | Undoing a deletion brought nothing back, and touching the deleted item could crash the app. | `Undo.swift` | Fixed by making deletion final and saying so first. You confirmed this is enough. |
| High | If the stored campaigns couldn't be opened, Quill crashed at every launch. | `QuillApp.swift` | Fixed. A screen explains what to do and can send the error. |
| High | Players watched changes to shared text arrive letter by letter. | `EditFields.swift` | Fixed. They get the text when the GM leaves the field or taps Update Players. |
| Medium | A long campaign or player name made a notes file that a device refuses to save. | `PlayerPage.swift` | Fixed |
| Medium | Weekdays never matched actual dates, because every calendar began on a Monday. | `CalendarMath.swift` | Fixed. Settings has "First year starts on". |
| Medium | Clearing a name left a blank row. | `EditFields.swift` | Fixed. The old name returns. |
| Medium | Closing New Note threw away the tags and picture chosen for it. | `Router.swift` | Fixed |
| Medium | With large text on an iPhone, the Add button for a note was off the screen. | `BankViews.swift` | Fixed |
| Medium | Archived items did not appear in Find, and a list with everything archived looked empty. | `FindView.swift`, `Support.swift` | Fixed |
| Low | "Visible to" still mentioned players who had been removed. | `Audience.swift` | Fixed |
| Low | Removing a month while looking at it left the calendar on a month that no longer existed. | `CalendarMath.swift` | Fixed |

## Questions, all answered

1. **Leap years.** Answered and built: an option when creating a calendar, and in Settings.
2. **Moon phases.** Answered and built: an option when creating a calendar, with an editor in Settings.
3. **Deleting is final.** The storage Quill uses can't bring a deleted item back. The alerts say so and suggest archiving instead. You said that is enough.
4. **Restoring something that was shared.** Answered and built: it comes back as GM Only.
5. **Reordering months.** Answered and built: drag a month by its handle.
6. **Lists of stats for each game.** You said they stay as a starting point. GMs can change them afterwards.

## Tests added

The second pass added four, for faults marked "with a test" above, and four more for restoring and for moving months. The fault with Undo's names is checked in one of the bank's older tests. Layout faults were checked by eye in the simulator.

The first pass's tests cover finding and restoring archived items, undo and redo, a failed save, held text, the first weekday, months that roll over or were removed, removed players, and long file names.

Seven privacy rules were also broken one at a time in a copy, such as showing one player another's stats. The tests caught each one.

## Remaining cleanup

- Three screens each have their own short function for linking items. Small.
- If a second device deletes an item, an older Undo step on the first could touch it. This is rare and needs two devices to test. Medium.
- `mergecode.py`, `FullProjectSource.txt` and the empty `Quill/Export` folder look unused. They are yours, so I left them.
- The app needs a migration plan before its first release, so that updates keep people's campaigns. Medium.

## UX/UI recommendations

The new look and the iPhone Duo layouts are described in [the overhaul plan](OVERHAUL.md).

Done in the first pass:

- White text on filled buttons and the selected sidebar row is readable in Dark Mode. Its contrast went from 3.2:1 to 5.4:1, and the usual minimum is 4.5:1.
- Text fields on iPad and iPhone keep a visible label, and a new item's name says "Required".
- Text boxes grow with their text, so a GM sees all of a handout before sharing it.
- Rows that open something have an arrow, even when they also hold buttons.
- Empty lists that have archived items offer Show Archived.

The player page passed at 375 and 1280 pixels, in light and dark, with no sideways scrolling, no text under 12 pixels and no tap target under 44 pixels.

Open for discussion:

- **Undo Last Move on a track** clears the undo history, because it deletes a step. A GM who has just used it can't undo what came before. Small to explain on screen, medium to avoid.
- **Pictures download again on phones** after any edit to their handout. It is only noticeable with big pictures on slow Wi-Fi. Small.
