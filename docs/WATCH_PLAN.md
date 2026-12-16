# Encore on Apple Watch — plan and how it's built

## What exists (and what the Watch reuses)
- **iPhone ↔ Mac:** `RemoteClient` (EncoreKit) over the LAN. `PhoneModel` hides the mode: every button calls one
  function (`togglePlayPause`, `setMic(on:)`, `skip(to:timing:)`, `cancelSkip`, `goToSet(_:timing:)`,
  `cancelSetChange`, `setVolume`) that goes to the Mac in remote mode or to the local `PlaybackEngine` otherwise.
- **State on the iPhone:** `nowTrack`, `nowElapsed/nowDuration` (playlist-aware), `upcomingTransition`,
  `mixProgress`, `mic` (with `reason`/`momentName` for hold points), `holdingForSetID`, `sets` + `setStatus`,
  `upcomingQueueEntries`, pending skip / set change.
- **Live Activity** (`EncoreActivityAttributes`, `Apps/Widgets`) and the `ToggleMicIntent` / `TogglePlaybackIntent`.
- **Reused by the Watch:** the PhoneModel command functions (through `WatchBridge`), the Live Activity (now with a
  `.small` Watch layout), the Encore tint. **Not reused:** EncoreKit's audio engine (the Watch never plays audio);
  EncoreKit isn't linked into the Watch at all.

## Connection
- The Watch talks only to the iPhone with **WatchConnectivity** (watchOS apps can't open their own sockets to the
  Mac — TN3135). The iPhone relays to the Mac.
- `EncoreKit/Sources/EncoreKit/Remote/WatchProtocol.swift` — `WatchCommand`, `WatchReply`, `WatchState`. Plain
  Codable, no EncoreKit types, so the Watch target compiles this one file directly (and EncoreKit's tests cover it).
- **Commands (Watch → iPhone):** `sendMessage` with a reply (shows "Mac not connected" etc.); `transferUserInfo` when
  the iPhone isn't reachable.
- **State (iPhone → Watch):** `updateApplicationContext` (latest, with ≤ 30 KB cover JPEGs) on change and every 5 s;
  `sendMessage` without pictures for instant changes (Mic, hold, play/pause, mix start/end, song, pending change),
  at most twice a second. Binary property list encoding (raw picture bytes; a full state is ~30 KB, an instant one
  ~2 KB; a guard keeps every message under 60 KB). The Watch runs bars and countdowns from timestamps.

## Pieces
- iPhone: `Apps/iOS/WatchBridge.swift` (WCSession, state building, command handling).
- Watch app (`EncoreWatch`, `com.zakirvirani.encore.ios.watchkitapp`): `WatchStore` (state, stale after 10 s,
  commands, haptics), `WatchScreens` (Now Playing/Mixing, Mic, Hold, Sets, Go to set, Up Next + Skip Here, Not
  connected, Always On), Crown = volume, double tap = the main button.
- Watch widgets (`EncoreWatchWidgets`): circular + rectangular complications, Smart Stack "Next moment" widget with
  relevance, Mic `ControlWidget` (Control Center, Action button). They read a small `WatchSnapshot` the app writes to
  the App Group `group.com.zakirvirani.encore`. The Mic control opens Encore, which sends the change (only the app can
  reach the iPhone).

## Differences from the brief, and why
- EncoreKit isn't added as a watchOS dependency: it's built around AVAudioEngine. Only the protocol file is shared.
- The Mic control and complications open the app rather than talking to the iPhone themselves: widget extensions
  can't use WatchConnectivity.
- Screens were checked on a real Apple Watch (no watchOS simulator runtime installed on this Mac).
