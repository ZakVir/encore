import AppKit
import EncoreKit
import SwiftUI

enum DebugSnapshot {
    @MainActor
    static var requested: (screen: String, out: URL, size: CGSize)? {
        let args = CommandLine.arguments
        guard let snapIdx = args.firstIndex(of: "-snapshot"), snapIdx + 1 < args.count,
              let outIdx = args.firstIndex(of: "-out"), outIdx + 1 < args.count
        else { return nil }
        // `-size 800x560` checks the layout at another window size.
        var size = CGSize(width: 1440, height: 900)
        if let i = args.firstIndex(of: "-size"), i + 1 < args.count {
            let parts = args[i + 1].split(separator: "x").compactMap { Double($0) }
            if parts.count == 2 { size = CGSize(width: parts[0], height: parts[1]) }
        }
        return (args[snapIdx + 1], URL(fileURLWithPath: args[outIdx + 1]), size)
    }

    /// Seconds to wait before capturing: the set-end hold needs a few seconds of real playback to be reached.
    static func settleSeconds(for screen: String) -> Double {
        screen == "MacHold" || screen == "QueueHold" ? 7 : screen == "AddSong" ? 3 : 2
    }

    /// Song-set screens need a party with more than one set.
    private static func needsSets(_ screen: String) -> Bool { screen == "MacSets" || screen == "MacHold" || screen == "QueueHold" }

    @MainActor
    static func view(for screen: String, model: AppModel) -> AnyView {
        // `-party <file.encore>` checks another party; `-set <id>` starts that set.
        let args = CommandLine.arguments
        func value(_ flag: String) -> String? {
            args.firstIndex(of: flag).flatMap { $0 + 1 < args.count ? args[$0 + 1] : nil }
        }
        let demoURL = value("-party").map { URL(fileURLWithPath: $0) }
            ?? model.library.mixesFolder.appending(path: "Cousin's Party.encore")
        let party: PartyItem
        if FileManager.default.fileExists(atPath: demoURL.path(percentEncoded: false)) {
            party = LibraryStore.load(demoURL)
        } else if let first = model.library.parties.first {
            party = first
        } else {
            party = LibraryStore.load(demoURL)
        }

        let parties = model.library.parties.isEmpty ? [party] : model.library.parties

        switch screen {
        case "Library":
            return AnyView(
                LibraryView()
                    .environment(model.library)
                    .environment(model)
                    .task { await model.library.rescan() }
            )

        case "Setup":
            return AnyView(
                NewPartyBriefView(saveFolder: model.library.briefsFolder)
            )

        case "Shopping":
            return AnyView(
                ShoppingListScreen(parties: parties)
            )

        case "Import":
            let count = party.manifest?.tracks.count ?? 4
            let progress = ImportProgress(
                steps: [
                    ImportStepProgress(id: "validating", title: "Validating", state: .done, fraction: 1.0, detail: "\(count) of \(count)"),
                    ImportStepProgress(id: "indexing", title: "Indexing", state: .active, fraction: 0.62, detail: "\(max(1, count / 2)) of \(count)"),
                    ImportStepProgress(id: "waveforms", title: "Caching Waveforms", state: .waiting, fraction: 0.0, detail: "waiting"),
                ],
                statusCaption: "about 18 sec left"
            )
            return AnyView(
                ImportSheet(party: party, progress: progress, onOpen: {})
                    .background(.windowBackground, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Color(nsColor: .underPageBackgroundColor))
            )

        // The three modes are captured from the real window and the live engine (no stand-ins).
        case "Tonight", "Main", "Mix", "Lyrics", "Queue", "MacMic", "MacSkip", "Studio", "MacSets", "MacHold", "QueueHold", "AddSong":
            return AnyView(
                MacRootView()
                    .environment(model)
                    .environment(model.library)
                    .task {
                        var party = party
                        if needsSets(screen) {
                            // Prefer a party with several sets (the library may not have scanned yet).
                            await model.library.rescan()
                            if party.manifest?.hasSets != true,
                               let withSets = model.library.parties.first(where: { $0.manifest?.hasSets == true }) {
                                party = withSets
                            }
                        }
                        model.openStage(party)
                        switch screen {
                        case "Tonight": model.mode = .tonight
                        case "Studio": model.mode = .studio
                        default:
                            model.mode = .nowPlaying
                            model.stageMode = screen == "Queue" || screen == "QueueHold" ? .queue : screen == "Lyrics" ? .lyrics : .mix
                        }
                        if screen == "MacHold" || screen == "QueueHold" {
                            cueSetHold(model.engine)
                        } else {
                            // Start a few seconds before the first planned mix, like the references ("0:42 until mix").
                            model.engine.cue(at: 4)
                            model.engine.play()
                        }
                        try? await Task.sleep(for: .milliseconds(600))
                        if let set = value("-set") {
                            model.engine.stop()
                            model.engine.goToSet(set)
                            model.engine.play()
                        }
                        if let volume = value("-volume").flatMap(Float.init) { model.engine.volume = volume }
                        if screen == "MacMic" { model.engine.setMic(on: true) }
                        if screen == "MacSkip" { model.showSkipPicker = true }
                        if screen == "MacSets" { model.showSetsPopover = true }
                        if screen == "AddSong" { showAddSong(model) }
                    }
            )

        // Studio alone, for a `-party` outside the library (the window only opens library parties there).
        case "StudioParty":
            return AnyView(
                StudioEditor(party: party)
                    .environment(model)
                    .environment(model.library)
            )

        case "Settings":
            return AnyView(
                EncoreSettingsView(libraryRoot: model.library.root)
            )

        case "MenuBar":
            let tracks = orderedTracks(from: party.manifest)
            return AnyView(
                MenuBarMiniPlayer(
                    nowPlaying: tracks.first ?? fallbackTrack,
                    nextTrack: tracks.dropFirst().first,
                    countdown: "Echo Out in 0:42",
                    progress: 0.3,
                    isPlaying: true,
                    isMicOn: false,
                    onTogglePlayPause: {},
                    onToggleMic: {},
                    onSkipTo: {}
                )
                .background(.windowBackground, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Color(nsColor: .underPageBackgroundColor))
            )

        default:
            return AnyView(
                ContentUnavailableView(
                    "Unknown Snapshot Screen",
                    systemImage: "camera.metering.unknown",
                    description: Text("No snapshot view registered for \"\(screen)\".")
                )
            )
        }
    }

    /// Opens Add Song with a canned analysis: a song from the open party stands in as "Midnight Baraat".
    @MainActor
    private static func showAddSong(_ model: AppModel) {
        guard let manifest = model.engine.manifest,
              var stand = (manifest.playOrder.compactMap { manifest.tracks[$0] }.first ?? manifest.tracks.values.first) else { return }
        stand.id = SongInsertion.uniqueID(for: "Midnight Baraat", in: manifest)
        stand.title = "Midnight Baraat"
        stand.artist = "Jasleen Kaur"
        stand.userAdded = true
        let url = URL(fileURLWithPath: "/Users/demo/Music/Midnight Baraat.mp3")
        model.addSongRequest = AddSongRequest(url: url, preAnalyzed: AnalyzedTrack(track: stand))
    }

    /// Plays the first set that ends with a hold from just before its end, so the set-end hold waits ("Start <set>").
    @MainActor
    private static func cueSetHold(_ engine: PlaybackEngine) {
        guard let manifest = engine.manifest, let holdSet = manifest.sets.first(where: { $0.end.mode == .hold }) else {
            engine.cue(at: 4)
            engine.play()
            return
        }
        // Not started yet: this swaps in the hold set's chain (and starts it); stop, then cue near the hold and play.
        engine.goToSet(holdSet.id)
        engine.stop()
        if let item = engine.timeline.first(where: { $0.holdNextSetID != nil }) {
            engine.cue(at: max(0, (item.holdAt ?? item.end) - 3))
        }
        engine.play()
    }

    @MainActor
    static func capture(window: NSWindow, to url: URL) {
        let targetWindow: NSWindow
        if window.frame.width < 200 || window.frame.height < 200,
           let mainWin = NSApp.windows.max(by: { ($0.frame.width * $0.frame.height) < ($1.frame.width * $1.frame.height) }) {
            targetWindow = mainWin
        } else {
            targetWindow = window
        }
        guard let contentView = targetWindow.contentView?.superview ?? targetWindow.contentView else { // the frame view: toolbar too
            NSApp.terminate(nil)
            return
        }
        contentView.layoutSubtreeIfNeeded()
        let bounds = contentView.bounds
        guard let rep = contentView.bitmapImageRepForCachingDisplay(in: bounds) else {
            NSApp.terminate(nil)
            return
        }
        contentView.cacheDisplay(in: bounds, to: rep)
        // Sheets are separate windows: draw an attached sheet on top, centred near the top like macOS does.
        if let sheet = targetWindow.attachedSheet, let sheetView = sheet.contentView,
           let sheetRep = sheetView.bitmapImageRepForCachingDisplay(in: sheetView.bounds) {
            sheetView.cacheDisplay(in: sheetView.bounds, to: sheetRep)
            NSGraphicsContext.saveGraphicsState()
            if let context = NSGraphicsContext(bitmapImageRep: rep) {
                NSGraphicsContext.current = context
                let size = sheetView.bounds.size
                let origin = NSPoint(x: (bounds.width - size.width) / 2, y: bounds.height - size.height - 60)
                NSColor.black.withAlphaComponent(0.25).setFill()
                bounds.fill(using: .sourceAtop)
                // Sheet material doesn't render in cacheDisplay; back it with the dark sheet colour so its text shows.
                NSColor(white: 0.17, alpha: 1).setFill()
                NSBezierPath(roundedRect: NSRect(origin: origin, size: size), xRadius: 16, yRadius: 16).fill()
                sheetRep.draw(in: NSRect(origin: origin, size: size), from: .zero, operation: .sourceOver, fraction: 1,
                              respectFlipped: true, hints: nil)
            }
            NSGraphicsContext.restoreGraphicsState()
        }
        // Popovers are child windows: draw each on top at its frame relative to the window's content.
        let contentRect = targetWindow.contentRect(forFrameRect: targetWindow.frame)
        for child in targetWindow.childWindows ?? [] where child.isVisible && child.frame.width > 20 && child.frame.height > 20 {
            guard let childView = child.contentView,
                  let childRep = childView.bitmapImageRepForCachingDisplay(in: childView.bounds) else { continue }
            childView.cacheDisplay(in: childView.bounds, to: childRep)
            let frame = NSRect(x: child.frame.minX - contentRect.minX, y: child.frame.minY - contentRect.minY,
                               width: child.frame.width, height: child.frame.height)
            NSGraphicsContext.saveGraphicsState()
            if let context = NSGraphicsContext(bitmapImageRep: rep) {
                NSGraphicsContext.current = context
                // Popover material doesn't render in cacheDisplay; back it with a dark panel so its text shows.
                NSColor(white: 0.17, alpha: 0.96).setFill()
                NSBezierPath(roundedRect: frame, xRadius: 14, yRadius: 14).fill()
                childRep.draw(in: frame, from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
            }
            NSGraphicsContext.restoreGraphicsState()
        }
        if let png = rep.representation(using: .png, properties: [:]) {
            try? FileManager.default.createDirectory(
                at: url.deletingLastPathComponent(),
                withIntermediateDirectories: true
            )
            try? png.write(to: url)
        }
        NSApp.terminate(nil)
    }

    private static func orderedTracks(from manifest: Manifest?) -> [Track] {
        guard let manifest else { return [] }
        let ordered = manifest.playOrder.compactMap { manifest.tracks[$0] }
        if !ordered.isEmpty { return ordered }
        return manifest.tracks.values.sorted { $0.title.localizedStandardCompare($1.title) == .orderedAscending }
    }

    private static var fallbackTrack: Track {
        Track(
            id: "t1",
            title: "Saffron Skies",
            artist: "Arjun Mehra",
            duration: 223,
            bpm: 124,
            key: "A minor",
            camelot: "8A",
            energy: 7,
            genre: "Desi House",
            file: "tracks/t1.flac",
            beatgrid: Beatgrid(beats: [0, 0.5, 1.0, 1.5], downbeats: [0])
        )
    }
}
