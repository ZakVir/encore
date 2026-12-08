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
                ShoppingListView(parties: parties)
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

        case "Main", "Mix":
            return AnyView(
                StageView()
                    .environment(model)
                    .environment(model.library)
                    .task {
                        model.openStage(party)
                    }
            )

        case "Queue":
            let tracks = orderedTracks(from: party.manifest)
            let current = tracks.first
            let rows = tracks.enumerated().map { index, track in
                StageQueueView.QueueRow(
                    id: track.id,
                    index: index + 1,
                    title: track.title,
                    artist: track.artist,
                    duration: track.duration,
                    isPlaying: index == 0,
                    isSkipped: false,
                    transitionLabel: index == 1 ? "Echo Out · 8 bars" : nil
                )
            }
            return AnyView(
                StageQueueView(
                    nowPlayingTitle: current?.title ?? "Saffron Skies",
                    nowPlayingArtist: current?.artist ?? "Arjun Mehra",
                    currentTime: 67,
                    duration: current?.duration ?? 223,
                    isPlaying: true,
                    isMicOn: false,
                    queue: rows,
                    onTogglePlay: {},
                    onToggleMic: {},
                    onOpenSkipPicker: {},
                    onSkipTo: { _ in },
                    onSeek: { _ in }
                )
                .background(
                    MeshGradient(
                        width: 3, height: 3,
                        points: [
                            [0, 0], [0.5, 0], [1, 0],
                            [0, 0.5], [0.5, 0.5], [1, 0.5],
                            [0, 1], [0.5, 1], [1, 1],
                        ],
                        colors: [
                            Color(red: 0.61, green: 0.54, blue: 0.47), Color(red: 0.50, green: 0.54, blue: 0.63), Color(red: 0.50, green: 0.59, blue: 0.55),
                            Color(red: 0.56, green: 0.45, blue: 0.50), Color(red: 0.63, green: 0.48, blue: 0.53), Color(red: 0.48, green: 0.55, blue: 0.58),
                            Color(red: 0.49, green: 0.58, blue: 0.50), Color(red: 0.58, green: 0.52, blue: 0.49), Color(red: 0.63, green: 0.54, blue: 0.49),
                        ]
                    )
                    .overlay(Color.black.opacity(0.18))
                )
                .environment(\.colorScheme, .dark)
            )

        case "MacMic":
            return AnyView(
                StageView()
                    .environment(model)
                    .environment(model.library)
                    .task {
                        model.openStage(party)
                        model.engine.play()
                        try? await Task.sleep(for: .milliseconds(500))
                        model.engine.setMic(on: true)
                    }
            )

        case "MacSkip":
            let tracks = orderedTracks(from: party.manifest)
            let current = tracks.first ?? fallbackTrack
            return AnyView(
                SkipPickerSheet(
                    currentTrack: current,
                    currentPosition: 67,
                    tracks: tracks.isEmpty ? [current] : tracks,
                    initialTargetID: tracks.dropFirst().first?.id,
                    onConfirm: { _ in },
                    onCancel: {}
                )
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
