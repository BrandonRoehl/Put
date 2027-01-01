# Put

A macOS clipboard history and Register Bin app. It captures what you copy as Registers, keeps them in Clipboard History, and lets you organize them into Register Bins.

## Language

### Capture and navigation

**Register**:
One captured pasteboard snapshot: the complete clipboard state produced by a single copy event, including every item and representation (e.g. copying seven files at once is one Register). A Register belongs to exactly one **Register Bin** at a time.
_Avoid_: Clip, entry, item, card

**Register Bin**:
A named, colored collection of **Registers**, also called a **Bin**, shown as a tab in the Register Bin overlay. Every **Register** belongs to exactly one Register Bin.
_Avoid_: Putboard, Pasteboard, Pinboard, board, tab

**Clipboard History**:
The built-in, undeletable **Register Bin** that captures arrive in automatically. It is the only Register Bin bound by **history capacity**, and it cannot be locked.
_Avoid_: History, clipboard list

**Locked Register Bin**:
A custom **Register Bin** whose **Registers** are hidden on this Mac until device-owner authentication (Touch ID or Mac login password) succeeds. Lock state is device-local and is a UI privacy lock, not encryption or cross-device access control.
_Avoid_: Private pinboard, encrypted Register Bin

**Session unlock**:
A **Locked Register Bin** unlocked for the current **Register Bin overlay** presentation only. Every overlay dismissal clears session unlocks and re-locks all **Locked Register Bins**.
_Avoid_: Temporary unlock, permanent unlock

**History capacity**:
The maximum number of **Registers** held by **Clipboard History** (100, 1,000, 10,000, or 100,000; default 1,000). Custom **Register Bins** are not capped. While iCloud Sync is enabled, this capacity is shared across devices; eviction of sync-eligible Registers applies everywhere.
_Avoid_: History limit, retention

**Register Bin order**:
Newest-entered first within a **Register Bin**. A new capture enters when it is captured; consecutive duplicate coalescing, moving a **Register**, and committing it refresh its entry time. Moving preserves the original capture time shown to the user.
_Avoid_: Capture order, insertion order

**Duplicate coalescing**:
When a new snapshot exactly matches the newest **Register** currently in **Clipboard History**, refreshing that Register's capture time, entry time, and **Source app** instead of adding another Register. Nonconsecutive matches and remote sync imports are never deduplicated by content.
_Avoid_: Global deduplication, cross-device deduplication

**Register Bin overlay**:
The borderless panel opened by Activate Put that shows the Register Bin tab bar and the active **Register Bin**'s **Registers**.
_Avoid_: Paste window, clipboard window, popup

**Search**:
The live filter over **Registers** in the active **Register Bin**, optionally scoped through the **Register Bin filter** to selected accessible Register Bins and narrowed by **Register kind**, **Source app**, and capture-date filters. Filters apply with or without query text. Search changes which Registers are shown; stored Registers remain unchanged. Query or filter changes select the first visible Register (collapsing any multi-selection to that focused Register) and scroll to the start; exiting restores the unsearched view.
_Avoid_: Filter mode, query state

**Register Bin filter**:
The session-scoped multi-select control in overlay **Search** that chooses which accessible Register Bins are searched. It defaults to the active Register Bin, always keeps at least one Register Bin selected, and resets with Search.
_Avoid_: Board filter, scope picker

**Selected Registers**:
The set of visible **Registers** currently marked in the **Register Bin overlay**; every selected Register shows the selection treatment. At most one selected Register is the **Focused Register**, which is always a member of any non-empty selection.
_Avoid_: Checked items, highlighted entries

**Focused Register**:
The one selected **Register** that Enter commits, Command-C copies, and Space previews. Command-click moves focus, Shift-click and Shift-arrows set focus to the range target, and plain arrows collapse selection to the newly focused Register.
_Avoid_: Active clip, current item

**Register preview**:
The full-detail popover anchored above the selected **Register** card, opened and closed with Space. It shows the complete content for every **Register kind** without editing.
_Avoid_: Quick Look window, detail view, expanded card

**Overlay toggle**:
The action that opens the **Register Bin overlay** when closed and closes it when open. Activate Put, the menu-bar icon, and manually reopening the running app all perform the overlay toggle.
_Avoid_: App visibility, show/hide window

**Outside interaction**:
A mouse-down outside Put and all its windows while the **Register Bin overlay** is open, including the start of a drag or a click in an already active app. It dismisses the overlay, while switching apps by keyboard, changing focus, hovering, scrolling, and interacting with Put’s authentication prompt leave it open.
_Avoid_: Click-outside, background click

**Modifier hint**:
A transient footer indication on a **Register** card shown while its modifier is held and the **Register Bin overlay** is open: the Quick Paste badge on the first nine cards and the Plain Text Mode icon on cards where Plain Text Mode has an effect.
_Avoid_: Shortcut hint, key badge

**Source app**:
The frontmost application when a **Register** was captured.
_Avoid_: Origin app, source

**Register kind**:
The classification of a **Register** for card rendering and iconography (text, rich text, link, image, or files).
_Avoid_: Type, category, content type

**Referenced file**:
A file on disk that a **Register** points to by reference instead of storing its bytes.
_Avoid_: Linked file, external file

**Local-only Register**:
A **Register** containing image or file data (including embedded attachments) that never leaves the device.
_Avoid_: Unsynced clip, local clip

### Pasting

**Direct Paste**:
An optional action that inserts a **Register** by simulating a paste in the app the user is working in, including an app they switch to while the **Register Bin overlay** is open. Without a suitable external app, Put copies the **Register** for manual pasting. Direct Paste requires Accessibility permission and is unavailable in the Mac App Store build.
_Avoid_: Auto-paste

### Distribution

**Direct build**:
The edition of Put distributed outside the Mac App Store. It supports **Direct Paste** and updates from within Put.
_Avoid_: Non-MAS version, Direct Paste build

**Mac App Store build**:
The edition of Put updated through the Mac App Store. Committing a **Register** copies it to the clipboard for manual pasting.
_Avoid_: Copy-Only build
