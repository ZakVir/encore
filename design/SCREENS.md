# Encore — Screen Specifications

Mac screens first (13), then iPhone screens (18). All sizes in points (pt). CSS fake-glass effects are omitted; the real app uses native macOS/iOS 26 Liquid Glass (`.glassEffect()`).

---

## Mac Screens

### 1. `Main` (`design-src/screens/mac/Main.html`)
- **Purpose:** Stage › Lyrics (full screen). Big art on the left with a glass transport capsule; huge synced lyrics on the right with profanity blurred. A clear view-switcher capsule (Mix · Lyrics · Queue) and an exit-full-screen capsule sit top-right.
- **Layout:** Full-screen window (`1440×900`), mesh-gradient background derived from cover art.
  - Top-right: view-switcher capsule + exit-full-screen capsule.
  - Left column (`x: 180, y: 118, w: 450`): centered stack of album art (`450×450`), song title + artist/album, and transport capsule (`w: 420`).
  - Right column (`x: 755, y: 290, w: 560`): vertical stack of synced lyric lines (30 pt gap).
- **Visible Text:**
  - Title/subtitle: `Saffron Skies`, `Arjun Mehra — Monsoon Sessions`
  - Scrubber times: `1:57`, `-2:49`
  - Lyrics:
    - `Hands up, the dhol is calling,` / `everybody find the light` (active)
    - `Spin me round until the morning, we don't stop until it's right`
    - `Saffron skies`
    - `Golden light across the city, every heartbeat on the floor`
  - Accessibility/tooltip labels: `Mix view`, `Lyrics`, `Queue`, `Exit full screen`, `Volume`, `Mic: fade music out for an announcement (M)`, `Pause`, `Skip To… (choose any song)`, `More`
- **Components & SwiftUI Mapping:**
  - Background: `MeshGradient` (sampled from artwork).
  - Top-right switcher: `.toolbar` with `Picker(..., selection:)` (segmented/capsule `.glassEffect()`) + `Button` for exit full screen.
  - Left column: `VStack` with `Image` (artwork), `Text`, and glass transport capsule (`Slider` + `HStack` of `Button`s: Volume, Mic, Pause, Skip To…, More `Menu`).
  - Right column: `ScrollViewReader` + `ScrollView` + `VStack` of `Text` lines (blur modifier on profanity tokens).
- **Key Sizes:** Canvas `1440×900`; art `450×450` (radius `14`); title `18` semibold; subtitle `16`; transport capsule `w: 420`, radius `28`, scrubber height `6`; transport buttons `40×40` / `44×44`; top-right icon buttons `34×34`; lyrics `34` bold, gap `30`.
- **Colors:** Base `#1E1E1F`; radial gradients `#8F3A44`, `#7A6A2C`, `#1F6A7A`, `#1E3A68`, `#5A6E5E`; art dark `#151418`, rings `#FFC371`, `#3EC7F0`, `#D65DB1`, `#F9F871`; active switcher icon `#26211D` on white; text `#FFFFFF` (active lyrics 95%, upcoming 32%, 20%, 8%).

### 2. `Queue` (`design-src/screens/mac/Queue.html`)
- **Purpose:** Stage › Queue (window). Art and transport on the left; a floating glass queue sidebar on the right with the current song as a dark pill.
- **Layout:** Window (`1380×893`, radius `28`).
  - Top-left: macOS traffic lights (`18, 18`).
  - Top-right of main area (`right: 408, top: 14`): view-switcher capsule (Queue selected).
  - Left/main area (`right: 384`): centered vertical stack of album art (`360×360`), title + artist, glass transport capsule (`w: 380`).
  - Right floating sidebar (`w: 360`, inset `12` from top/right/bottom): header (`Play Queue`, `52 tracks`, trash button) + scrollable list of 13 track rows.
- **Visible Text:**
  - Main: `Saffron Skies`, `Arjun Mehra`, `1:07`, `3:43`
  - Sidebar header: `Play Queue`, `52 tracks`
  - Queue rows (`#`, title, artist, time): `▶` `Saffron Skies` / `Arjun Mehra` / `3:43`; `2` `Golden Hour Bhangra` / `Kiran Dhillon` / `3:49`; `3` `Dil Nachda` / `Your pick` / `4:18`; `4` `Dhol Diaries` / `Sukh Brar` / `4:42`; `5` `Punjab Nights` / `Harleen Gill` / `4:23`; `6` `Rooftop Giddha` / `Mehak & Co.` / `4:27`; `7` `Mustard Fields` / `Arjun Mehra` / `1:51`; `8` `Midnight Baraat` / `The Lalli Brothers` / `6:16`; `9` `Chandni Groove` / `Noor Kapoor` / `4:31`; `10` `Desi Disco Lights` / `Ravi Sethi` / `3:30`; `11` `City of Lanterns` / `Kiran Dhillon` / `6:45`; `12` `Monsoon Two-Step` / `Aria Sandhu` / `5:18`; `13` `One More Song` / `Sukh Brar` / `3:48`
  - Accessibility labels: `Mix view`, `Lyrics`, `Queue`, `Mic: fade music out for an announcement (M)`, `Pause`, `Skip To… (choose any song)`, `Clear queue`
- **Components & SwiftUI Mapping:**
  - Window: `WindowGroup` with `.inspector(isPresented:)` (or `HSplitView`) for the right Play Queue panel.
  - Toolbar: `.toolbar` with segmented view-switcher `Picker`.
  - Transport: `VStack` in glass capsule (`Button`s for Mic, Pause, Skip To… + `Slider`).
  - Queue panel: `List` with custom row (`HStack`), dark pill highlight on current track, `Button(role: .destructive)` for clear.
- **Key Sizes:** Window `1380×893` (radius `28`); art `360×360` (radius `14`); title `20` semibold; artist `14`; transport capsule `w: 380`, radius `28`, Pause button `50×50`, Mic `40×40`, Skip `38×38`, scrubber height `5`; sidebar `w: 360`, radius `16`, row height `56` (radius `12`), row title `13` medium, artist `11`, time `11`.
- **Colors:** Window base `#8F8A8C` with mesh `#9B8A78`, `#7F8AA0`, `#7F978D`, `#A07A86`, `#7E9480`, `#A08A7E`; active row pill `#26211D` (60% alpha); text `#FFFFFF`; active switcher icon `#26211D`.

### 3. `Studio` (`design-src/screens/mac/Studio.html`)
- **Purpose:** Studio (editing). Now Playing / Up Next header with a transition chip, a live dual waveform with bar numbers, the "Tonight" two-lane timeline with transition curves, a Transition popover (Style, Length, Tempo, Vocals, Preview, Edit Curves), and an Up Next sidebar with BPM and key. Re-render applies only the changes.
- **Layout:** Window (`1380×900`, radius `28`).
  - Top bar: traffic lights left; centered `Stage` / `Studio` segmented pill (`left: 498`); right of main area (`right: 408`): Undo/Redo capsule + `Re-render 3 Changes` button with amber dot.
  - Main column (`left: 40, right: 424, top: 84, bottom: 32`, vertical gap `22`):
    1. Header row: Now Playing (`64×64` art + metadata) | center transition chip | Up Next (metadata + `64×64` art).
    2. Dual waveform (`916×96`) with bar numbers above (`81`–`109`), shaded transition zone, amber playhead.
    3. `Tonight` section: header (`Tonight` left, 5 block names right) + two-lane (`A`, `B`) timeline with 4 song clips, transition curve overlay (`60×120`), and anchored light-glass `Transition` popover (`w: 300`).
  - Right sidebar (`w: 360`, inset `12`): `Up Next` (`14 songs · 52 min`) + 13 rows with BPM and Camelot key.
- **Visible Text:**
  - Mode tabs: `Stage`, `Studio`
  - Toolbar: `Re-render 3 Changes` (a11y: `Undo`, `Redo`)
  - Deck headers: `Now Playing`, `Saffron Skies`, `124 BPM · 8A · −2:49`; chip: `Echo Out · 8 bars · 0:42`; `Up Next`, `Golden Hour Bhangra`, `126 BPM · 9A · 3:38`
  - Bar numbers: `81`, `85`, `89`, `93`, `97`, `101`, `105`, `109`
  - Timeline header: `Tonight`, `Warm-up`, `First Peak`, `Bhangra Peak`, `House Lift`, `Finale`
  - Timeline lanes: `A`, `B`; clips: `Tum Hi Ho Remix` (`122 · 7A`), `Saffron Skies` (`124 · 8A · Playing`), `Golden Hour Bhangra` (`126 · 9A`), `Dil Nachda` (`126 · 9B · Your pick`)
  - Transition popover: `Transition`, `Style` → `Echo out`, `Length` → `8 bars`, `Tempo` → `Ramp, 16 bars`, `Vocals` → `Drop outgoing`, buttons `Preview`, `Edit Curves`
  - Sidebar: `Up Next`, `14 songs · 52 min`; 13 songs with BPM/Key: `Saffron Skies` (`124`/`8A`), `Golden Hour Bhangra` (`126`/`9A`), `Dil Nachda` (`126`/`9B`), `Dhol Diaries` (`127`/`10B`), `Punjab Nights` (`128`/`10A`), `Rooftop Giddha` (`128`/`11A`), `Mustard Fields` (`126`/`11B`), `Midnight Baraat` (`125`/`12A`), `Chandni Groove` (`124`/`12B`), `Desi Disco Lights` (`124`/`1B`), `City of Lanterns` (`122`/`1A`), `Monsoon Two-Step` (`120`/`2A`), `One More Song` (`118`/`2B`)
- **Components & SwiftUI Mapping:**
  - Toolbar: `.toolbar` with `Picker` (`Stage`/`Studio`), Undo/Redo `Button`s, primary `Button` (`Re-render 3 Changes`).
  - Waveforms & Timeline: `Canvas` (Metal-backed via `.drawingGroup()`) inside `ScrollView(.horizontal)`.
  - Transition editor: `.popover` containing `Form` / `Grid` with `Picker`s and `Button`s (`Preview`, `Edit Curves`).
  - Right sidebar: `.inspector` with `List`.
- **Key Sizes:** Deck art `64×64` (radius `10`); waveform `916×96`; timeline clip height `50` (radius `12`); transition overlay `60×120`; popover `w: 300`, radius `22`, select height `32`, buttons height `34`; sidebar `w: 360`, row height `56`.
- **Colors:** Accent amber `#F2C08A` (re-render dot, playhead, transition zone/icon); wave A `#FFFFFF` (92%); wave B `#2B2621` (50%); popover text `#26211D`, labels `#5A524B`, primary button `#26211D`; Up Next art gradient `#F2A65A` → `#C9566F` → `#6C3FA8`.

### 4. `Mix` (`design-src/screens/mac/Mix.html`)
- **Purpose:** Stage › Mix. Now Playing cover | glass transition card (countdown ring, style, crossfade curve, key and tempo match) | Up Next cover; a transport capsule (Mic · Pause · Skip To…); Mic and Skip To… buttons with a hint; a queue sidebar with a "Mixing in" tag.
- **Layout:** Window (`1380×900`, radius `28`), same chrome and right `Play Queue` sidebar (`w: 360`) as `Queue`, with Mix view selected in top-right switcher.
  - Center stage (`right: 384`): vertical stack of:
    1. 3-column row (`gap: 30`): Now Playing (`280×280` art + title/artist) | Transition Card (`w: 210`, countdown ring `92×92`, style, crossfade SVG `170×40`, Key/Tempo rows) | Up Next (`280×280` art + title/artist).
    2. Transport capsule (`w: 420`) with scrubber + amber mix-start tick at 78%.
    3. Action row: `Mic` capsule button, `Skip To…` capsule button, keyboard hint text.
- **Visible Text:**
  - Left deck: `Now Playing`, `Saffron Skies`, `Arjun Mehra`
  - Transition card: `0:42`, `until mix`, `Echo Out`, `8 bars, on the next phrase`, `Key` `8A → 9A`, `Tempo` `124 → 126`
  - Right deck: `Up Next`, `Golden Hour Bhangra`, `Kiran Dhillon`
  - Transport: `1:07`, `3:43` (tooltip: `Mix starts`)
  - Action row: `Mic`, `Skip To…`, `M fades the music out · press again to fade back in`
  - Sidebar: `Play Queue`, `52 tracks`, same 13 songs as `Queue` with `Mixing in` badge on row 2 (`Golden Hour Bhangra`).
- **Components & SwiftUI Mapping:**
  - 3-column stage: `HStack(alignment: .top, spacing: 30)` with `Image`s and a `.glassEffect()` card containing `Gauge` / custom `Circle().trim` ring, `Canvas` crossfade curve, and `LabeledContent` for Key/Tempo.
  - Transport & actions: `Slider` with mix-point marker overlay, `Button`s (`.keyboardShortcut("m")`, `.keyboardShortcut(.rightArrow, modifiers: .command)`).
  - Queue: `.inspector` with `List` and `Text("Mixing in")` capsule badge.
- **Key Sizes:** Covers `280×280` (radius `14`); transition card `w: 210` (radius `26`), ring `92×92` (stroke `5`), countdown `23` bold; transport `w: 420`; action buttons height `44`; sidebar `w: 360`.
- **Colors:** Crossfade outgoing `#FFFFFF`, incoming `#F2C08A`; mix-start marker `#F2C08A`; `Mixing in` badge `#26211D` on white; Up Next cover `#F2A65A` → `#C9566F` → `#6C3FA8`.

### 5. `Library` (`design-src/screens/mac/Library.html`)
- **Purpose:** Library (party home). A glass sidebar (Parties, Library, Exports, plus a Mac mini status pill); stats, Open Stage / Edit in Studio / Party Checklist, "The Night" blocks with energy bars, and a drop zone for importing.
- **Layout:** Window (`1380×900`, radius `28`).
  - Left sidebar (`w: 260`, inset `12`): traffic lights at top; 3 sections (`Parties`, `Library`, `Exports`); bottom status pill (`Mac mini connected · rendering ready`).
  - Top-right toolbar (`right: 24, top: 14`): Search + Import capsule, `New Party` button.
  - Main content (`left: 316, right: 44, top: 78, bottom: 40`, gap `22`):
    1. Party title + subtitle.
    2. 4-column stat cards grid.
    3. 3-column action cards (`Open Stage`, `Edit in Studio`, `Party Checklist`).
    4. `The Night` block list (7 rows with time, name, song count, energy bar).
  - Bottom-right floating drop zone (`w: 300`, dashed border).
- **Visible Text:**
  - Sidebar:
    - `Parties`: `Cousin's Party` (selected), `Winter Wonderland`, `New Year's Eve`
    - `Library`: `All Songs` `412`, `Shopping List` `14 missing`, `Needs Review` `3`
    - `Exports`: `Backup Mixes`, `rekordbox & REAPER`
    - Status: `Mac mini connected · rendering ready`
  - Toolbar: `New Party` (a11y: `Search`, `Import music`)
  - Header: `Cousin's Party`, `Sat, Dec 20 · 4 hours · 186 songs · last rendered 2 hours ago`
  - Stats: `Songs ready` `172` (`of 186 analyzed`); `Transitions` `168` (`165 passed · 3 to check`); `Run time` `4:02` (`fully planned`); `Clean check` `2` (`explicit, your picks`)
  - Action cards: `Open Stage` (`Play the party mix`), `Edit in Studio` (`Tweak transitions`), `Party Checklist` (`4 of 6 done`)
  - Blocks (`The Night` · `7 blocks · 4 moments · 2 hold points`): `6:00` `Cocktail Hour` (`14 songs`, 30%); `7:00` `Warm-up Throwbacks` (`16 songs`, 50%); `7:45` `First Desi Peak` (`18 songs`, 75%); `8:30` `Hip-Hop Run` (`15 songs`, 70%); `9:00` `Bhangra Peak` (`14 songs`, 95%); `9:45` `Singalong Throwbacks` (`12 songs`, 65%); `10:30` `Finale` (`10 songs`, 90%)
  - Drop zone: `Drop a music folder anywhere to import songs`
- **Components & SwiftUI Mapping:**
  - Root: `NavigationSplitView` (sidebar `List` with `Section`s and `.badge()` counts; detail `ScrollView`).
  - Toolbar: `.toolbar` with `.searchable()`, Import `Button`, `New Party` `Button`.
  - Stats: `LazyVGrid` (4 columns); Actions: `HStack` of `Button`s; Blocks: `VStack` / `List` with `ProgressView` energy bars; Drop zone: `.dropDestination(for: URL.self)`.
- **Key Sizes:** Sidebar `w: 260`, row height `34`; page title `30` bold; stat value `24` bold, card radius `18`; action icon circle `44×44`; block row height `46`, energy bar `140×6`; drop zone `w: 300`, radius `18`.
- **Colors:** Online dot `#4ADE80`; Open Stage card `#26211D` (55% alpha) with white play circle and `#26211D` icon; text `#FFFFFF`.

### 6. `Import` (`design-src/screens/mac/Import.html`)
- **Purpose:** Import / validate sheet. Overall progress and ETA, step rows (files → beats → keys → stems → lyrics and clean check → planning and mixing), a "Needs Your Eye" list, and Run in Background / Cancel.
- **Layout:** Centered modal dialog (`w: 720`, `top: 90`, radius `30`) over dimmed (`rgba(20,18,16,0.25)`) Mac window.
  - Top row: title/subtitle left, percentage/ETA right.
  - Overall progress bar (`h: 8`).
  - 6 step rows (`h: 46` each) with status dot (`✓`, `•`, empty), step name, progress text.
  - `Needs Your Eye` rounded card with 3 bullet items.
  - Footer: checkbox left; `Run in Background` + `Cancel Import` buttons right.
- **Visible Text:**
  - Header: `Getting Your Songs Ready`, `186 songs from ~/Music/PartySongs · running on Mac mini`, `62%`, `about 18 min left`
  - Steps: `Reading files and tags` (`186 of 186`), `Finding beats, bars and tempo` (`186 of 186`), `Detecting keys` (`186 of 186`), `Separating vocals and drums` (`115 of 186`), `Lyrics and clean check` (`waiting`), `Planning the night and mixing` (`waiting`)
  - Needs Your Eye: `Needs Your Eye`, `• "Dil Nachda" has explicit lyrics. It's on your list, so it stays in.`, `• "Rooftop Giddha" might have a swear word at 2:14. Approve or skip?`, `• "Track 07.mp3" has no title. Rename it so we can match it to your list.`
  - Footer: `Notify me when it's done`, `Run in Background`, `Cancel Import`
- **Components & SwiftUI Mapping:**
  - Presented via `.sheet` (`w: 720`).
  - `ProgressView(value: 0.62)`, `VStack` of step rows, `GroupBox("Needs Your Eye")`, `Toggle` (`.checkbox`), and `Button`s.
- **Key Sizes:** Sheet `w: 720`, padding `28 30 24`, radius `30`; title `22` bold; percentage `24` bold; progress bar height `8`; step dot `24×24`; step row height `46`; buttons height `38`.
- **Colors:** Done dot `#FFFFFF` with `#26211D` check; active dot `#F2C08A`; pending dot `#FFFFFF` (25% alpha).

### 7. `Setup` (`design-src/screens/mac/Setup.html`)
- **Purpose:** New Party brief. Event, genres with share sliders, announcements (which ones make the music wait), your songs (always kept), must-play moments, and rules. Saves `brief.json` for the AI DJ.
- **Layout:** Window (`1380×900`). Top-right: `Cancel`, `Plan My Party`. Header (`left: 90, top: 72`): title + subtitle. Below (`top: 160`): 2-column grid (`gap: 18`) of 6 rounded cards (3 left, 3 right).
  - Left: `The Event` (2×2 text fields), `Genres` (5 slider rows + `Add Genre`), `Announcements` (info text).
  - Right: `Your Songs` (multiline textarea), `Must-Play Moments` (3 key-value rows), `Rules` (3 toggle rows).
- **Visible Text:**
  - Toolbar: `Cancel`, `Plan My Party`
  - Header: `New Party`, `Tell Encore about the night. Your AI DJ plans the set, suggests clean songs, and mixes it.`
  - `The Event`: `Name` (`Cousin's Party`), `Date` (`Sat, Dec 20`), `Guests` (`About 120, kids to grandparents`), `Length` (`4 hours`)
  - `Genres` (`Share of the night`): `Bollywood` `35%`, `Bhangra` `25%`, `Hip-Hop` `20%`, `Pop Throwbacks` `12%`, `House` `8%`, `Add Genre`
  - `Announcements`: `Toasts after the Family Dance Medley · music waits`, `Cake cutting speech · music waits`, `The mix is fully planned. Use the Mic button any time for extra announcements.`
  - `Your Songs` (`Always kept, even if explicit`): `Dil Nachda — Your pick`, `Golden Hour Bhangra — Kiran Dhillon`, `Saffron Skies — Arjun Mehra`, `Paste one song per line…`
  - `Must-Play Moments`: `Couple's entrance` (`7:00 PM · Saffron Skies`), `Cake cutting` (`9:30 PM · Slow song`), `Last song` (`10:55 PM · One More Song`)
  - `Rules`: `Songs the AI DJ adds must be clean`, `Blur swear words in lyrics on screen`, `Never play the same artist twice in a row`
- **Components & SwiftUI Mapping:**
  - Sheet or navigation view with `.toolbar` (`Cancel`, `Plan My Party`).
  - 2-column `HStack` / `Grid` of `GroupBox` cards containing `TextField`, `Slider`, `TextEditor`, `LabeledContent`, `Toggle`.
- **Key Sizes:** Title `30` bold; card padding `18`, radius `20`; inputs height `34` (radius `10`); genre row height `34`; textarea height `150`; rule row height `32`; toolbar buttons height `40`.
- **Colors:** Standard window mesh `#8F8A8C`; text `#FFFFFF`; cards `#FFFFFF` (14% alpha).

### 8. `Shopping` (`design-src/screens/mac/Shopping.html`)
- **Purpose:** Shopping List. Clean songs the AI DJ suggests, grouped by block: version to get, BPM, why it fits, a star for must-haves, and In Folder / Missing.
- **Layout:** Window (`1380×900`). Top-right: segmented filter pill (`Missing` | `In Folder` | `All`) + `Copy List` button. Header (`left: 90, top: 72`): title + subtitle. Main table card (`left: 90, right: 90, top: 160`, radius `20`): column headers + 2 block groups (`Bhangra Peak`, `Singalong Throwbacks`) with 4 song rows each.
- **Visible Text:**
  - Toolbar: `Missing`, `In Folder`, `All`, `Copy List`
  - Header: `Shopping List`, `Your AI DJ picked these to round out the night. All are clean versions. 14 still missing from your folder.`
  - Table columns: `Song`, `Version to Get`, `BPM`, `Why It Fits`, `Status`
  - Group 1 (`Bhangra Peak`):
    - `★` `Dhol Diaries` / `Sukh Brar` | `Clean` | `127` | `Bridges 9A to 10B and lifts the floor` | `Missing`
    - `★` `Punjab Nights` / `Harleen Gill` | `Radio Edit` | `128` | `Peak energy, everyone knows the hook` | `Missing`
    - `Rooftop Giddha` / `Mehak & Co.` | `Intro Clean` | `128` | `Long intro for a smooth blend` | `In folder`
    - `Midnight Baraat` / `The Lalli Brothers` | `Clean` | `125` | `Great reset before the next push` | `Missing`
  - Group 2 (`Singalong Throwbacks`):
    - `★` `Chandni Groove` / `Noor Kapoor` | `Clean` | `124` | `Aunties and uncles singalong` | `In folder`
    - `Desi Disco Lights` / `Ravi Sethi` | `Radio Edit` | `124` | `Throwback with a modern beat` | `Missing`
    - `City of Lanterns` / `Kiran Dhillon` | `Clean` | `122` | `Slows the tempo before the finale` | `Missing`
    - `Monsoon Two-Step` / `Aria Sandhu` | `Intro Clean` | `120` | `Easy key match into the last block` | `In folder`
- **Components & SwiftUI Mapping:**
  - Detail view inside `NavigationSplitView`; `.toolbar` with segmented `Picker` + `Button("Copy List")`.
  - `Table` (or grouped `List` with `Section`s) and capsule status badges.
- **Key Sizes:** Title `30` bold; table header height `40`; row height `46`; star col `w: 36`; BPM col `w: 90`; status col `w: 110`.
- **Colors:** Star `#F2C08A`; `Missing` badge `#F2C08A` (90% alpha) with `#26211D` text; `In folder` badge `#FFFFFF` (20% alpha) with `#FFFFFF` text; selected filter pill `#26211D` on white.

### 9. `Settings` (`design-src/screens/mac/Settings.html`)
- **Purpose:** Settings. Tabs for General, Audio (speakers, headphones, limiter), Mic and Skip (fade times, default skip timing, skip style for big tempo jumps), Clean Rules, and Computers.
- **Layout:** Centered Preferences window (`720×740`, radius `30`). Top: traffic lights + centered tab title (`Audio`) + 5 icon-above-label tabs (`96×58` each). Body (`margin: 22 30 0`, gap `16`): 3 grouped sections of 3 rows each (`h: 46` per row).
- **Visible Text:**
  - Title: `Audio`
  - Tabs: `General`, `Audio` (selected), `Mixing`, `Clean Rules`, `Computers`
  - Section 1: `Speakers (main output)` → `PA mixer · USB Audio`; `Headphones (preview)` → `MacBook headphone jack`; `Safety limiter` (checked)
  - Section 2: `Mic fade out / fade in` → `1.5 s / 2 s`; `Emergency skip default timing` → `On the next bar`; `Skip style for big tempo jumps` → `Echo out`
  - Section 3: `Keep Mac awake while playing` (checked); `Switch to backup mix if anything fails` (checked); `Backup mix` → `Desktop/FULL_BACKUP_MIX.mp3`
- **Components & SwiftUI Mapping:**
  - `Settings` scene with `TabView` (5 tabs), `Form` (`.formStyle(.grouped)`), `Picker`, `Toggle`, `LabeledContent`.
- **Key Sizes:** Window `720×740`; tab button `96×58` (radius `14`); section radius `18`; row height `46`; select height `30`.
- **Colors:** Text `#FFFFFF`; selected tab `#FFFFFF` (26% alpha); section background `#FFFFFF` (14% alpha).

### 10. `MenuBar` (`design-src/screens/mac/MenuBar.html`)
- **Purpose:** Menu bar. File (New Party Brief, Open Mix, Import Mix, Show Library Folder, Copy Mixing Prompt, Export › … incl. `.encorez`, Validate Mix, Re-render Changes), Mix menu, Playback menu (Play/Pause, Mic On/Off M, Skip To… ⌘→, Cancel Skip Esc), and the MenuBarExtra mini player with Mic and Skip To….
- **Layout:** Desktop (`1440×900`) with top macOS menu bar (`h: 32`): app menus left, Encore status item (`[wave] 0:42`) + clock right. Open `File` menu (`w: 300`) + `Export` submenu (`w: 270`); preview cards below for `Mix menu` (`w: 270`) and `Playback menu` (`w: 270`); top-right `MenuBarExtra` popover (`w: 320`, radius `24`).
- **Visible Text:**
  - Menu bar: `Encore`, `File`, `Edit`, `Mix`, `Playback`, `View`, `Window`, `Help`; right: `0:42`, `Sat 9:42 PM`
  - `File` menu: `New Party Brief…` `⌘N`, `Open Mix…` `⌘O`, `Open Recent` `›`, `Import Mix…` `⇧⌘I`, `Show Library Folder`, `Copy Mixing Prompt`, `Export` `›` (highlighted), `Validate Mix`, `Re-render Changes` `⇧⌘R`, `Close Window` `⌘W`
  - `Export` submenu: `Encore File for AirDrop (.encorez)…`, `Backup Mix (MP3)…`, `rekordbox Library (XML)…`, `REAPER Project…`, `Playlists (M3U8)…`, `Tracklist with Times…`
  - `Mix menu`: `Plan Set Again`, `Suggest Songs…`, `Check Every Transition` `⌘K`, `Change Transition Style` `›`, `Lock Transition` `⌘L`, `Swap With Next Song` `⌥⌘↓`, `Reset to Original Plan`
  - `Playback menu`: `Play / Pause` `Space`, `Mic On / Off` `M`, `Skip To…` `⌘→`, `Cancel Skip` `Esc`, `Play Backup Mix` `⌥⌘B`
  - `MenuBarExtra` popover: `Menu bar mini player`, `Saffron Skies`, `Next: Golden Hour Bhangra · 0:42`, `Mic`, `Skip To…` (a11y: `Pause`, `Skip To…`)
- **Components & SwiftUI Mapping:**
  - Menus: `.commands { CommandGroup / CommandMenu }` on `WindowGroup`.
  - Mini player: `MenuBarExtra("0:42", systemImage: "waveform") { ... }.menuBarExtraStyle(.window)`.
- **Key Sizes:** Menu bar height `32`; menus `w: 300`/`270`, item height `28`; popover `w: 320`, art `52×52` (radius `10`), Pause `40×40`, bottom pill buttons height `32`.
- **Colors:** Desktop mesh `#5B5F6E`, `#C9566F`, `#3F7F9A`, `#F2A65A`; menu text `#26211D`; highlighted item bg `#26211D` with `#FFFFFF` text.

### 11. `MacMic` (`design-src/screens/mac/MacMic.html`)
- **Purpose:** Mic on (Mac). Banner with timer, dimmed stage and a red Resume Music button (key M). Same state as the iPhone.
- **Layout:** `Mix` window underneath a full-window dim scrim (`rgba(0,0,0,0.42)`), with two centered overlays:
  - Top (`top: 120`): glass status pill with red circular mic badge (`44×44`), `Mic on`, and paused timer.
  - Bottom (`bottom: 150`): large red capsule button (`h: 60`) `Resume Music M`.
- **Visible Text:**
  - All underlying `Mix` screen text, plus:
  - Banner: `Mic on`, `Music paused at 1:07 · 0:24`
  - Button: `Resume Music`, `M` (a11y: `Resume music (M)`)
- **Components & SwiftUI Mapping:**
  - `.overlay` on the Stage window: `Color.black.opacity(0.42)` + `VStack` with `.glassEffect()` status capsule and `Button` (`.tint(.red)`, `.keyboardShortcut("m")`).
- **Key Sizes:** Banner icon circle `44×44`, title `20` bold, subtitle `13`; Resume button height `60`, padding `0 34`, font `18` semibold.
- **Colors:** Alert red `#FF453A` (badge + Resume button); text `#FFFFFF`.

### 12. `MacSkip` (`design-src/screens/mac/MacSkip.html`)
- **Purpose:** Skip To… (Mac, ⌘→). Searchable song list with BPM/key and the planned technique per song, timing choice, Cancel / Skip.
- **Layout:** `Mix` window underneath a dim scrim (`rgba(0,0,0,0.38)`), with centered modal dialog (`w: 560, top: 150`, radius `26`):
  - Title `Skip To…`, search field (`h: 36`), 4 song rows (`h: 46` each, first selected), divider, 3 radio timing options (`h: 44` each), explanation footnote, right-aligned `Cancel` + `Skip` buttons.
- **Visible Text:**
  - Title & search: `Skip To…`, `Search 186 songs`
  - Songs:
    - `Dhol Diaries` / `Sukh Brar · 102 BPM · 8A` | `Echo Out · 2 bars` (selected)
    - `Punjab Nights` / `Harleen Gill · 98 BPM · 9A` | `Quick Blend · 4 bars`
    - `Tum Hi Ho (Clean)` / `Classic · 94 BPM · 4A` | `Echo Out · 2 bars`
    - `Rooftop Giddha` / `Mehak & Co. · 100 BPM · 8B` | `Filter Sweep · 2 bars`
  - Timing options:
    - `On the next bar` `· Echo Out · 2 bars · lands on the vocal-free intro` (selected)
    - `Right now` `· quick fade on the next beat`
    - `At the end of this phrase` `· smoothest · in 0:09`
  - Footnote: `Afterwards the mix carries on from Dhol Diaries in the planned order.`
  - Buttons: `Cancel`, `Skip`
- **Components & SwiftUI Mapping:**
  - `.sheet` (`w: 560`) containing `TextField` (search), `List(selection:)`, `Picker` (`.radioGroup`), and `Button`s (`Cancel` `.keyboardShortcut(.cancelAction)`, `Skip` `.keyboardShortcut(.defaultAction)` tinted `#FF375F`).
- **Key Sizes:** Dialog `w: 560`, padding `22`, radius `26`; title `20` bold; search height `36`; song row `46`; radio row `44`; buttons height `36`.
- **Colors:** Dialog base `#1E1C22` (86% alpha); primary accent `#FF375F` (Skip button); text `#FFFFFF`.

### 13. `AppIcon` (`design-src/screens/mac/AppIcon.html`)
- **Purpose:** App icon (Liquid Glass). Two album covers mixing on a diagonal with a record floating on the front. A real Icon Composer file (`icon/AppIcon.icon`) with 3 glass groups (frosted translucent back cover, translucent front cover, record with a coloured shadow).
- **Layout:** Spec sheet (`1440×960`, light background `#F2F2F7`): title + description; row of 4 appearance variants (`220×220` each: Default, Dark, Tinted, Clear); bottom row with Size ladder (`160`, `120`, `87`, `60`, `40`, `29`, `20`) on left and 4 layer breakdowns (`110×110`) on right.
- **Visible Text:**
  - Header: `App icon — Liquid Glass`, `Two album covers mixing on a diagonal with a record floating on the front. A real Icon Composer file (icon/AppIcon.icon) with 3 glass groups: frosted, translucent back cover; translucent front cover; record with a coloured shadow. This preview imitates the glass; ictool renders Apple's exact look.`
  - Variants: `Default`, `Dark`, `Tinted (mono)`, `Clear`
  - Size ladder: `Size ladder`, `160`, `120`, `87`, `60`, `40`, `29`, `20`
  - Layers: `Layers → glass groups`, `Background (gradient fill)`, `Back Cover · frosted glass`, `Front Cover · glass`, `Record · glass`
- **Components & SwiftUI Mapping:**
  - Asset catalog / `AppIcon.icon` (Icon Composer bundle, not a runtime SwiftUI view).
- **Key Sizes:** Master `1024×1024` (back cover `492×492` at `160,160` rx `118`; front cover `532×532` at `332,332` rx `126`; record `r=194` at `598,598`, hole `r=38`).
- **Colors:** Default bg gradient `#FF6B8B` → `#E0245E` → `#7A1FA2`; Dark bg `#3A1230` → `#1A0B16` → `#0E0610`; Tinted bg `#2C2C2E` → `#111111`; Record `#FF6A86` → `#FF375F` → `#D81B4B` (Dark `#C2143F`, Tinted `#B0B0B5` → `#8E8E93` → `#5A5A60`); sheet bg `#F2F2F7`, text `#1D1D1F` / `#3A3A3C` / `#6E6E73`.

---

## iPhone Screens

All iPhone screens are `402×874` pt (iPhone 16 Pro), dark mode (`#000000` base or artwork mesh gradient), accent `#FF375F` (system pink).

### 14. `iHome` (`design-src/screens/iphone/iHome.html`)
- **Purpose:** Home. Large title, a TONIGHT hero card with a glass play button, "The Night" shelves, Moments rows, the mini player as the tab bar's bottom accessory, and a floating glass tab bar plus a separate Search button.
- **Layout:** Vertical scroll (`padding: 0 20`):
  - Top bar (`top: 58`): large title `Home` left, circular `+` button (`40×40`) right.
  - Hero card (`top: 118, h: 180`, radius `16`): gradient art, bottom-left labels, bottom-right circular play button (`48×48`).
  - `The Night ›` section (`top: 318`): horizontal shelf of `140×140` block cards (`gap: 12`).
  - `Moments ›` section (`top: 560`): 2 rows (`h: 48` each) with right-aligned times.
  - Floating mini player (`bottom: 96, h: 56`, pill): circular art (`42×42`), title, Pause, Mic.
  - Floating tab bar (`bottom: 22`): 4-tab pill (`Home`, `Library`, `Moments`, `Mac`) + separate circular Search button (`62×62`).
- **Visible Text:**
  - Header: `Home` (a11y: `New party`)
  - Hero: `TONIGHT`, `Cousin's Party`, `Sat, Dec 20 · 4 hr 2 min` (a11y: `Play party`)
  - Shelf (`The Night`): `Bhangra Peak` (`9:00 PM · 14 songs`), `Singalongs` (`9:45 PM · 12 songs`), `Finale` (`10:30 PM · 10 songs`)
  - `Moments`: `Family Dance Medley` (`8:15 PM`), `Garba Set` (`9:00 PM`)
  - Mini player: `Saffron Skies` (a11y: `Pause`, `Mic - fade music out for an announcement`)
  - Tabs: `Home` (selected), `Library`, `Moments`, `Mac` (a11y: `Search`)
- **Components & SwiftUI Mapping:**
  - `TabView` with 4 `Tab`s + `Tab(role: .search)` + `.tabViewBottomAccessory` (mini player).
  - `NavigationStack` with `.navigationTitle("Home")` + `.toolbar` `+` button.
  - Hero card (`ZStack`), `ScrollView(.horizontal)` shelf, `List` / `VStack` for Moments.
- **Key Sizes:** Large title `34` bold; hero `h: 180` (radius `16`), play button `48×48`; section titles `22` bold; shelf art `140×140` (radius `10`); mini player `h: 56`, art `42×42`; tab pill item `h: 54`, Search button `62×62`.
- **Colors:** Bg `#000000`; active tab `#FF375F`; hero gradient `#5A2A6E` → `#C2365A` → `#FFB37A`; secondary text `rgba(235,235,245,0.6)`; divider `rgba(84,84,88,0.6)`.

### 15. `iNowPlaying` (`design-src/screens/iphone/iNowPlaying.html`)
- **Purpose:** Now Playing (copies Apple Music). Big cover, title/artist + glass `•••`, a thin scrubber, a quiet "Next: … · Echo Out in 0:42" line, transport (Mic · Play/Pause · Skip), volume, and Lyrics · AirPlay · Queue. The mesh-gradient background comes from the cover.
- **Layout:** Full-screen sheet (`402×874`) with grabber (`40×5` at `top: 12`) and artwork mesh gradient.
  - Top: `338×338` album art (`left: 32, top: 72`).
  - Bottom controls (`left: 30, right: 30, top: 470`): title/artist + `•••` button; scrubber (`h: 6`) + elapsed/remaining times; `Next:` status line; transport row (`Mic` `60×60`, `Pause` `66×66`, `Skip` `60×60`, gap `52`); volume slider; bottom utility row (`Lyrics`, `Output`/AirPlay, `Queue`).
- **Visible Text:**
  - Track: `Saffron Skies`, `Arjun Mehra`
  - Times: `2:18`, `-1:25`
  - Next line: `Next: Golden Hour Bhangra · Echo Out in 0:42`
  - Accessibility labels: `More`, `Mic - fade music out for an announcement`, `Pause`, `Skip - choose a song to jump to`, `Lyrics`, `Output`, `Queue`
- **Components & SwiftUI Mapping:**
  - `.sheet` / `.fullScreenCover` with `.navigationTransition(.zoom(...))` from mini player.
  - `MeshGradient` background, `Image` (artwork), `Menu` (`ellipsis`), `Slider` (scrubber + `MPVolumeView`), `HStack` transport `Button`s, bottom toggle `Button`s + `AVRoutePickerView`.
- **Key Sizes:** Art `338×338` (radius `12`); title `21` semibold; artist `19`; scrubber/volume height `6`; transport height `66`; utility buttons `44×44`.
- **Colors:** Mesh `#5B2B55`, `#3A2C6A`, `#4A1F2C` over `#101012`; text `#FFFFFF` / `rgba(235,235,245,0.6)`.

### 16. `iLyrics` (`design-src/screens/iphone/iLyrics.html`)
- **Purpose:** Lyrics. Music-style huge bold lines; the current line is bright and the others dimmed. Swear words are blurred in the real app.
- **Layout:** Same Now Playing sheet background + grabber.
  - Compact header (`top: 52, left/right: 28`): `54×54` art, title/artist, `•••` button.
  - Lyrics stack (`top: 160, gap: 16`): 5 large bold lines.
  - Bottom utility row (`bottom: 44`): `Lyrics` (highlighted pill), `Output`, `Queue`.
- **Visible Text:**
  - Header: `Saffron Skies`, `Arjun Mehra`
  - Lyrics: `Golden light across the city` (30%), `Hands up, the dhol is calling,` (100%), `everybody find the light` (100%), `Spin me round until the morning` (35%), `we don't stop until it's right` (20%)
- **Components & SwiftUI Mapping:**
  - Sub-mode of Now Playing sheet: `HStack` compact header + `ScrollView` of `Text` lines (blur on profanity) + bottom utility bar.
- **Key Sizes:** Art `54×54` (radius `6`); lyrics `30` bold, line-height `1.18`, gap `16`; utility buttons `44×44`.
- **Colors:** Same mesh as `iNowPlaying`; active utility pill `#FFFFFF` (18% alpha).

### 17. `iQueue` (`design-src/screens/iphone/iQueue.html`)
- **Purpose:** Queue. Playing Next with the planned transition between each pair of songs ("Echo Out · 8 bars") in tertiary text; drag handles.
- **Layout:** Same Now Playing sheet background + grabber.
  - Compact header (`top: 52`): `64×64` art + title/artist.
  - `Playing Next` header (`top: 142`) with block name right-aligned (`Bhangra Peak`).
  - Interleaved list: `h: 26` transition rows (waveform icon + label) between `h: 56` song rows (`48×48` art, title/artist, drag handle `≡`).
  - Bottom utility row (`bottom: 44`): `Lyrics`, `Output`, `Queue` (highlighted).
- **Visible Text:**
  - Header: `Saffron Skies`, `Arjun Mehra`
  - Section: `Playing Next`, `Bhangra Peak`
  - Transitions & songs:
    - `Echo Out · 8 bars` → `Golden Hour Bhangra` / `Kiran Dhillon`
    - `Quick Blend · 4 bars` → `Dil Nachda` / `Your pick`
    - `Bass Swap · 16 bars` → `Dhol Diaries` / `Sukh Brar`
    - `Cut on the Drop` → `Punjab Nights` / `Harleen Gill`
    - `Filter Sweep · 8 bars` → `Rooftop Giddha` / `Mehak & Co.`
- **Components & SwiftUI Mapping:**
  - Sub-mode of Now Playing sheet: `List` with `.onMove` reorder handles and inline transition divider views.
- **Key Sizes:** Header art `64×64` (radius `8`); row art `48×48` (radius `6`); transition row `h: 26`, font `12`; song row `h: 56`, title `16`, artist `13`.
- **Colors:** Tertiary transition text `rgba(235,235,245,0.3)`; divider `rgba(84,84,88,0.6)`.

### 18. `iMoments` (`design-src/screens/iphone/iMoments.html`)
- **Purpose:** Moments. The next moment as a card with its cue sheet and a hold-point note (the music waits; tap Mic to start); Later Tonight in an inset-grouped list.
- **Layout:** `Moments` tab (`padding: 0 20`).
  - Large title `Moments` (`top: 58`).
  - Featured card (`top: 118`, radius `24`, bg `#1C1C1E`): pink `Up Next · 8:15 PM`, title, summary, 4 timestamped cue rows, divider + mic hold-point note.
  - `Later Tonight` section (`top: 432`): inset-grouped card (`radius: 14`, bg `#1C1C1E`) with 3 rows (`h: 62` each).
  - Mini player (`bottom: 96`) + tab bar (`bottom: 22`, `Moments` active).
- **Visible Text:**
  - Title: `Moments`
  - Featured card: `Up Next · 8:15 PM`, `Family Dance Medley`, `4 songs · 6 min 40 sec · plays exactly as cut`; cues: `0:00` `Two-second pause`, `0:02` `Kids open`, `1:48` `Aunties' verse`, `4:10` `Everyone, finale`; note: `Hold point: the music fades out before it and waits. Tap the Mic button to start it.`
  - `Later Tonight`: `Garba Set` (`24 min · builds 118 → 138 BPM`, `9:00 PM`); `Cake Cutting` (`Slow song, full length`, `9:30 PM`); `Couple's Entrance` (`Played · started on the hook`, `Done`)
  - Mini player & tabs: `Saffron Skies`; `Home`, `Library`, `Moments` (selected), `Mac`
- **Components & SwiftUI Mapping:**
  - `NavigationStack` inside `TabView` (`Moments` tab). Featured `VStack` card + `List` (`.listStyle(.insetGrouped)`).
- **Key Sizes:** Card radius `24`, padding `18`; featured title `22` bold; cue time `w: 38`; Later Tonight row `h: 62`, card radius `14`.
- **Colors:** Bg `#000000`; cards `#1C1C1E`; accent `#FF375F`; `Done` status `#30D158`.

### 19. `iConnect` (`design-src/screens/iphone/iConnect.html`)
- **Purpose:** Mac. The connected Mac mini, a Remote for Mac / Play on iPhone picker, mixes on this iPhone, Import from Files, and Sync with Mac.
- **Layout:** `Mac` tab (`padding: 0 20`).
  - Large title `Mac` (`top: 58`).
  - Connection card (`top: 118`, bg `#1C1C1E`, radius `14`): Mac mini row (`h: 64`, icon + name + green `Connected` dot) + segmented mode picker (`Remote for Mac` | `Play on iPhone`).
  - Footer explanation text (`top: 258`).
  - `MIXES ON THIS IPHONE` section header (`top: 322`) + inset-grouped card (`top: 344`): 2 mix rows (`h: 62`) + 2 pink action rows (`h: 48`).
  - Mini player + tab bar (`Mac` active).
- **Visible Text:**
  - Title: `Mac`
  - Connection card: `AJ's Mac mini`, `Encore is playing`, `Connected`, `Remote for Mac`, `Play on iPhone`
  - Footer: `Music plays through the Mac's speakers. This iPhone shows what's playing and what's coming, and has the Mic button for announcements.`
  - Section: `MIXES ON THIS IPHONE`
  - Mixes: `Cousin's Party` (`Synced from Mac · 2.1 GB`), `Winter Wonderland` (`AirDropped · 1.4 GB`)
  - Actions: `Import from Files…`, `Sync with Mac Now`
  - Mini player & tabs: `Saffron Skies`; `Home`, `Library`, `Moments`, `Mac` (selected)
- **Components & SwiftUI Mapping:**
  - `NavigationStack` with `List` (`.listStyle(.insetGrouped)`), `Picker` (`.pickerStyle(.segmented)`), `Button`s (`.fileImporter` for Files).
- **Key Sizes:** Mac icon box `40×40` (radius `10`); picker button height `34`; mix art `40×40` (radius `6`); action row height `48`.
- **Colors:** Bg `#000000`; cards `#1C1C1E`; icon box `#2C2C2E`; connected dot `#30D158`; action buttons `#FF375F`; active segment `#FFFFFF` with `#000000` text.

### 20. `iNP2` (`design-src/screens/iphone/iNP2.html`)
- **Purpose:** Mix animation 1: the current cover springs back to the top-left while the next cover glides in from the right edge, lower down. The transition card starts to fade in.
- **Layout:** Same as `iNowPlaying`, but artwork area animates:
  - Outgoing cover (`262×262`, opacity 85%) at `left: 24, top: 64`.
  - Incoming cover (`224×224`) entering at `left: 318, top: 206`.
  - Transition card (`w: 210`, opacity 75%, radius `22`) at `left: 96, top: 350` with 8 bar segments (bar 1 pulsing).
- **Visible Text:**
  - Transition card: `Echo Out`, `0:24`, `Starting on the next bar`
  - Track: `Saffron Skies`, `Arjun Mehra`, `2:58`, `-0:45`, `Golden Hour Bhangra is coming in`
- **Components & SwiftUI Mapping:**
  - Animated `ZStack` in Now Playing (`withAnimation(.spring)`) + `.glassEffect()` transition card with 8-segment bar indicator.
- **Key Sizes:** Outgoing art `262×262`; incoming art `224×224`; transition card `w: 210`, radius `22`; bar segment `h: 4`, gap `3`.
- **Colors:** Same mesh as `iNowPlaying`; active bar `#FFFFFF`, remaining `#FFFFFF` (22% alpha).

### 21. `iNP3` (`design-src/screens/iphone/iNP3.html`)
- **Purpose:** Mix animation 2: the covers sit diagonally, with a glass transition card in the open corner ("Echo Out · 0:14", one segment per bar, the current bar pulsing). The title hands off: "mixing from Saffron Skies".
- **Layout:** Same as `iNowPlaying`, with blended mesh gradient:
  - Outgoing cover (`170×170`, opacity 55%) top-left (`28, 70`).
  - Incoming cover (`228×228`) bottom-right (`146, 192`).
  - Transition card (`w: 168`) top-right (`206, 84`) with bars 1–3 lit, bar 4 pulsing, 5–8 dim.
  - Bottom track info handed off to incoming song (no "Next:" line).
- **Visible Text:**
  - Transition card: `Echo Out`, `0:14`, `Saffron Skies fades out`
  - Track: `Golden Hour Bhangra`, `Kiran Dhillon · mixing from Saffron Skies`, `0:09`, `-3:29`
- **Components & SwiftUI Mapping:**
  - Mid-transition state of Now Playing `ZStack` + `matchedGeometryEffect` / `PhaseAnimator`.
- **Key Sizes:** Outgoing art `170×170` (radius `10`); incoming art `228×228` (radius `12`); transition card `w: 168`.
- **Colors:** Blended mesh `#6A3048`, `#4A2C5E`, `#4A2028` over `#101012`.

### 22. `iNP4` (`design-src/screens/iphone/iNP4.html`)
- **Purpose:** Mix animation 3: the old cover fades, the new cover grows to full size in the centre, and the background colour shifts to the new art.
- **Layout:** Identical to `iNowPlaying`, settled on the new song with warm amber/magenta mesh gradient.
- **Visible Text:**
  - Track: `Golden Hour Bhangra`, `Kiran Dhillon`, `0:16`, `-3:22`
  - Next line: `Next: Dil Nachda · Quick Blend in 2:51`
- **Components & SwiftUI Mapping:**
  - Settled state of `iNowPlaying`.
- **Key Sizes:** Same as `iNowPlaying` (`338×338` art).
- **Colors:** New artwork mesh `#7A3B2A`, `#6A2A45`, `#3A1A2A` over `#101012`.

### 23. `iT1` (`design-src/screens/iphone/iT1.html`)
- **Purpose:** Mini player 1: the subtitle reads "Up Next in 0:42".
- **Layout:** Identical to `iHome`, except the `56 pt` mini player pill adds a second subtitle line.
- **Visible Text:** Same as `iHome`, plus mini player subtitle: `Up Next in 0:42`.
- **Components & SwiftUI Mapping:** `.tabViewBottomAccessory` compact state.
- **Key Sizes:** Mini player `h: 56`, title `15` semibold, subtitle `13`.
- **Colors:** Same as `iHome`.

### 24. `iT2` (`design-src/screens/iphone/iT2.html`)
- **Purpose:** Mini player 2: the accessory unfolds upward (glass morph) to show the next song and its style.
- **Layout:** Identical to `iHome`, except the mini player expands upward to `h: 120` (radius `30`) with two rows separated by a hairline:
  - Top row: `40×40` circular art, `Saffron Skies` / `0:12 left`, Pause button.
  - Bottom row: `32×32` circular art, `Up Next · Golden Hour Bhangra`, right-aligned `Echo Out`.
- **Visible Text:** Same as `iHome`, plus expanded mini player: `Saffron Skies`, `0:12 left`, `Up Next · Golden Hour Bhangra`, `Echo Out`.
- **Components & SwiftUI Mapping:** `.tabViewBottomAccessory` expanded state using `GlassEffectContainer` morph.
- **Key Sizes:** Mini player `h: 120`, radius `30`, padding `12 14`; top art `40×40`, bottom art `32×32`.
- **Colors:** Same as `iHome`.

### 25. `iT3` (`design-src/screens/iphone/iT3.html`)
- **Purpose:** Mini player 3: mixing. Both covers sit diagonally with the bar segments and time left.
- **Layout:** Identical to `iHome`, except the mini player is `h: 132` (radius `30`):
  - Left: diagonal covers — outgoing `46×46` (opacity 50%) at `16, 14`, incoming `66×66` at `44, 46`.
  - Right (`left: 128, right: 16, top: 16`): `Echo Out` + `0:14`, 8-segment bar indicator (bars 1–3 lit, 4 pulsing), `Golden Hour Bhangra`, `mixing from Saffron Skies`.
- **Visible Text:** Same as `iHome`, plus mixing mini player: `Echo Out`, `0:14`, `Golden Hour Bhangra`, `mixing from Saffron Skies`.
- **Components & SwiftUI Mapping:** `.tabViewBottomAccessory` mixing state.
- **Key Sizes:** Mini player `h: 132`, radius `30`; outgoing art `46×46` (radius `9`), incoming art `66×66` (radius `10`); bar segments `h: 4`.
- **Colors:** Same as `iHome`.

### 26. `iT4` (`design-src/screens/iphone/iT4.html`)
- **Purpose:** Mini player 4: settled on the new song.
- **Layout:** Identical to `iHome` (`h: 56` compact mini player), now showing the new track's circular art, title, and artist.
- **Visible Text:** Same as `iHome`, with mini player: `Golden Hour Bhangra`, `Kiran Dhillon`.
- **Components & SwiftUI Mapping:** `.tabViewBottomAccessory` settled compact state.
- **Key Sizes & Colors:** Same as `iHome`.

### 27. `iMic` (`design-src/screens/iphone/iMic.html`)
- **Purpose:** Mic on. One tap (Mac or iPhone) fades the music out over 1.5 s and pauses it. Glass "Mic on" banner with a timer, dimmed cover, and one red Resume Music capsule; tapping it (on either device) fades back in from the same spot.
- **Layout:** Now Playing sheet variant:
  - Top (`top: 60`): centered glass status pill with red `30×30` mic circle, `Mic on`, `Music paused · 0:24`.
  - Cover (`278×278` at `left: 62, top: 122`): dimmed (55% opacity, 60% saturation).
  - Bottom controls (`top: 470`): title/artist + `•••`, scrubber, pause note, single red `Resume Music` capsule (`h: 60`), volume slider, utility row.
- **Visible Text:**
  - Banner: `Mic on`, `Music paused · 0:24`
  - Track: `Saffron Skies`, `Arjun Mehra`, `2:18`, `-1:25`, `Paused at 2:18 · fades back in over 2 s`
  - Button: `Resume Music`
- **Components & SwiftUI Mapping:** Now Playing sheet in `micActive` state; `.glassEffect()` top banner + red `Button("Resume Music")`.
- **Key Sizes:** Banner icon `30×30`; dimmed art `278×278`; Resume button `h: 60`, padding `0 30`, font `18` semibold.
- **Colors:** Same mesh as `iNowPlaying`; alert red `#FF453A`.

### 28. `iHold` (`design-src/screens/iphone/iHold.html`)
- **Purpose:** Hold point. Planned by the AI DJ before a performance or speech: the music fades out by itself and waits; the red button reads Start Medley.
- **Layout:** Same structure as `iMic`, but cover is full-brightness (`278×278`), scrubber at `0%`, and copy reflects a planned hold point.
- **Visible Text:**
  - Banner: `Hold point`, `Before Family Dance Medley · waiting`
  - Track: `Family Dance Medley`, `Performance · plays exactly as cut`, `0:00`, `-6:40`, `Music faded out as planned · talk, then tap Start`
  - Button: `Start Medley`
- **Components & SwiftUI Mapping:** Now Playing sheet in `holdPoint` state.
- **Key Sizes:** Same as `iMic`.
- **Colors:** Warm mesh `#7A3B2A`, `#6A2A45`, `#3A1A2A` over `#101012`; alert red `#FF453A`.

### 29. `iMicMini` (`design-src/screens/iphone/iMicMini.html`)
- **Purpose:** Mic on in the mini player: subtitle shows the paused timer and the Mic button turns red.
- **Layout:** Identical to `iHome`, except the `56 pt` mini player shows a paused subtitle, a Play icon (instead of Pause), and a solid red circular Mic button (`40×40`).
- **Visible Text:** Same as `iHome`, with mini player: `Saffron Skies`, `Mic on · music paused · 0:24` (a11y: `Play`, `Mic on - resume music`).
- **Components & SwiftUI Mapping:** `.tabViewBottomAccessory` in `micActive` state.
- **Key Sizes:** Mini player `h: 56`; red Mic button `40×40`.
- **Colors:** Same as `iHome`; active Mic button `#FF453A`.

### 30. `iLock` (`design-src/screens/iphone/iLock.html`)
- **Purpose:** Lock Screen Live Activity: now/next, countdown to the mix, Pause and Mic, so announcements work without unlocking.
- **Layout:** iOS Lock Screen (`402×874`):
  - Top (`top: 86`): date + large clock (`96` bold).
  - Lower third (`bottom: 150, left/right: 14`): glass Live Activity card (radius `28`, padding `16`) with `52×52` art + title/next line, thin progress bar (`h: 5`), and Pause + `Mic` pill button (`h: 44`).
  - Bottom (`bottom: 40`): standard Lock Screen flashlight/camera buttons (`50×50`).
- **Visible Text:**
  - Lock Screen: `Saturday, December 20`, `9:12`
  - Live Activity: `Saffron Skies`, `Next: Golden Hour Bhangra · Echo Out in 0:42`, `Mic` (a11y: `Pause`, `Mic - fade music out`)
- **Components & SwiftUI Mapping:** WidgetKit `ActivityConfiguration` (Live Activity) with interactive `AppIntent` `Button`s for Pause and Mic.
- **Key Sizes:** Card radius `28`, padding `16`; art `52×52` (radius `10`); progress bar `h: 5`; Pause `52×52`, Mic pill `h: 44`.
- **Colors:** Wallpaper `#3A2C6A`, `#5B2B55` over `#0B0B10`; text `#FFFFFF` / `rgba(235,235,245,0.6)`.

### 31. `iSkip` (`design-src/screens/iphone/iSkip.html`)
- **Purpose:** Emergency skip. Tap any song in the queue: sheet with the target, timing (next bar · right now · end of phrase) and the auto-picked technique; afterwards the mix carries on in the planned order.
- **Layout:** `iQueue` dimmed (`rgba(0,0,0,0.35)`) behind a bottom modal sheet (`left/right/bottom: 8`, radius `44`, bg `#1C1C1E`):
  - Grabber (`36×5`).
  - Target song header: `64×64` art + `Skip to`, title, metadata.
  - Inset-grouped timing card (`bg: #2C2C2E`, radius `14`): 3 rows (`h: 58` each), first with pink checkmark.
  - Footnote explanation.
  - Bottom action row (`gap: 10`): `Cancel` (1/3 width, `#3A3A3C`) + `Skip` (2/3 width, `#FF375F`), both `h: 52` pills.
- **Visible Text:**
  - Header: `Skip to`, `Dhol Diaries`, `Sukh Brar · 102 BPM · enters at the hook`
  - Timing options:
    - `On the next bar` / `Echo Out · 2 bars · best match from here` (checked)
    - `Right now` / `Quick fade on the next beat`
    - `At the end of this phrase` / `Smoothest · in 0:09`
  - Footnote: `Afterwards the mix carries on from Dhol Diaries in the planned order.`
  - Buttons: `Cancel`, `Skip`
- **Components & SwiftUI Mapping:** `.sheet` with `.presentationDetents([.medium])`, custom header `HStack`, inset-grouped `List` / `VStack` selection rows, pill `Button`s.
- **Key Sizes:** Sheet radius `44`; art `64×64` (radius `8`); target title `20` bold; timing row `h: 58`; buttons `h: 52`.
- **Colors:** Sheet `#1C1C1E`; option group `#2C2C2E`; Cancel `#3A3A3C`; Skip & checkmark `#FF375F`; text `#FFFFFF` / `rgba(235,235,245,0.6)`.
