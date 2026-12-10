import EncoreKit
import SwiftUI

/// Audio files dropped on Studio: each is analysed on the Mac, then they all go into an existing set or a new one.
/// Saving copies the audio into the .encore's tracks folder and writes the set.
struct AddFilesToSetSheet: View {
    struct Choice {
        var analyzed: [(url: URL, track: AnalyzedTrack)]
        /// nil = a new set with `newName` and `newStyle`.
        var setID: String?
        var newName: String
        var newStyle: MixSet.Style
    }

    let files: [URL]
    let manifest: Manifest
    let preferredSetID: String?
    let onAdd: (Choice) -> Void
    let onCancel: () -> Void

    private enum Status { case waiting, analysing, done(AnalyzedTrack), failed(String) }

    @State private var status: [URL: Status] = [:]
    @State private var destination = "__new__"
    @State private var newName = "New Set"
    @State private var newStyle: MixSet.Style = .playlist

    private var ready: [(url: URL, track: AnalyzedTrack)] {
        files.compactMap { url in if case .done(let t) = status[url] { return (url, t) } else { return nil } }
    }
    private var busy: Bool {
        files.contains { url in
            switch status[url] { case .done, .failed: false; default: true }
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Add \(files.count) Song\(files.count == 1 ? "" : "s")").font(.title3.weight(.semibold))

            VStack(alignment: .leading, spacing: 6) {
                ForEach(files, id: \.self) { url in
                    HStack {
                        Image(systemName: "music.note")
                        Text(url.deletingPathExtension().lastPathComponent).lineLimit(1)
                        Spacer()
                        switch status[url] ?? .waiting {
                        case .waiting: Text("Waiting").foregroundStyle(.secondary)
                        case .analysing: ProgressView().controlSize(.small)
                        case .done(let t):
                            Text("\(Int(t.track.bpm.rounded())) BPM · \(t.track.camelot) · \(SongEditSheet.clock(t.track.duration))")
                                .font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                        case .failed(let message):
                            Text(message).font(.caption).foregroundStyle(.red).lineLimit(1)
                        }
                    }
                }
            }
            .padding(12)
            .background(RoundedRectangle(cornerRadius: 10).fill(.primary.opacity(0.06)))

            Picker("Add to", selection: $destination) {
                Text("New Set…").tag("__new__")
                Divider()
                ForEach(manifest.orderedSets) { set in
                    Text("\(set.name) (\(set.style.displayName))").tag(set.id)
                }
            }
            if destination == "__new__" {
                TextField("Set name", text: $newName).textFieldStyle(.roundedBorder)
                Picker("Style", selection: $newStyle) {
                    ForEach(MixSet.Style.allCases, id: \.self) { Text($0.displayName).tag($0) }
                }
                .pickerStyle(.segmented)
            } else if manifest.set(id: destination)?.isPlaylist == false {
                Text("This is a Mix set: the new songs go at the end and play one after another until you make transitions for them.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Text("The audio files are copied into the party file. Songs go at the end; reorder them by dragging in Up Next.")
                .font(.caption).foregroundStyle(.secondary)

            HStack {
                Spacer()
                Button("Cancel", role: .cancel, action: onCancel).keyboardShortcut(.cancelAction)
                Button(busy ? "Analysing…" : "Add") {
                    onAdd(Choice(analyzed: ready, setID: destination == "__new__" ? nil : destination,
                                 newName: newName.trimmingCharacters(in: .whitespaces).isEmpty ? "New Set" : newName,
                                 newStyle: newStyle))
                }
                .keyboardShortcut(.defaultAction)
                .disabled(busy || ready.isEmpty)
            }
        }
        .padding(20)
        .frame(width: 520)
        .tint(.encorePink)
        .onAppear { if let preferredSetID, manifest.set(id: preferredSetID) != nil { destination = preferredSetID } }
        .task { await analyseAll() }
    }

    private func analyseAll() async {
        var taken = manifest
        for url in files {
            status[url] = .analysing
            let id = SongInsertion.uniqueID(for: url.deletingPathExtension().lastPathComponent, in: taken)
            // Reserve the id so two files with the same name don't collide.
            taken.tracks[id] = Track(id: id, title: id, artist: "", duration: 1, bpm: 120, key: "", camelot: "",
                                     energy: 5, genre: "", file: "", beatgrid: .steady(bpm: 120, duration: 1))
            let accessing = url.startAccessingSecurityScopedResource()
            do {
                let result = try await Task.detached(priority: .userInitiated) { try TrackAnalyzer().analyze(url: url, id: id) }.value
                status[url] = .done(result)
            } catch {
                status[url] = .failed("Couldn’t read this file")
            }
            if accessing { url.stopAccessingSecurityScopedResource() }
        }
    }
}
