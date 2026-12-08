import AppKit
import EncoreKit
import SwiftUI

enum DebugSnapshot {
    @MainActor
    static var requested: (screen: String, out: URL)? {
        let args = CommandLine.arguments
        guard let snapIdx = args.firstIndex(of: "-snapshot"), snapIdx + 1 < args.count,
              let outIdx = args.firstIndex(of: "-out"), outIdx + 1 < args.count
        else { return nil }
        return (args[snapIdx + 1], URL(fileURLWithPath: args[outIdx + 1]))
    }

    @MainActor
    static func view(for screen: String, model: AppModel) -> AnyView {
        let demoURL = model.library.mixesFolder.appending(path: "Cousin's Party.encore")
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
        case "Tonight", "Main", "Mix", "Lyrics", "Queue", "MacMic", "MacSkip", "Studio":
            return AnyView(
                MacRootView()
                    .environment(model)
                    .environment(model.library)
                    .task {
                        model.openStage(party)
                        switch screen {
                        case "Tonight": model.mode = .tonight
                        case "Studio": model.mode = .studio
                        default:
                            model.mode = .nowPlaying
                            model.stageMode = screen == "Queue" ? .queue : screen == "Lyrics" ? .lyrics : .mix
                        }
                        // Start a few seconds before the first planned mix, like the references ("0:42 until mix").
                        model.engine.cue(at: 4)
                        model.engine.play()
                        try? await Task.sleep(for: .milliseconds(600))
                        if screen == "MacMic" { model.engine.setMic(on: true) }
                        if screen == "MacSkip" { model.showSkipPicker = true }
                    }
            )

        case "Studio":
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

    @MainActor
    static func capture(window: NSWindow, to url: URL) {
        let targetWindow: NSWindow
        if window.frame.width < 200 || window.frame.height < 200,
           let mainWin = NSApp.windows.max(by: { ($0.frame.width * $0.frame.height) < ($1.frame.width * $1.frame.height) }) {
            targetWindow = mainWin
        } else {
            targetWindow = window
        }
        guard let contentView = targetWindow.contentView else {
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
