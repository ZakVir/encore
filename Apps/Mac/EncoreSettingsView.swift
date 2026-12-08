import AppKit
import EncoreKit
import SwiftUI

/// Native macOS Settings window for Encore (`Settings { EncoreSettingsView() }`).
struct EncoreSettingsView: View {
    // General
    @AppStorage("general.keepAwake") private var keepMacAwake = true
    @AppStorage("general.backupFallback") private var switchToBackupOnFailure = true

    // Audio
    @AppStorage("audio.mainOutput") private var mainOutputDevice = "PA mixer · USB Audio"
    @AppStorage("audio.cueOutput") private var headphoneCueDevice = "MacBook headphone jack"
    @AppStorage("audio.safetyLimiter") private var safetyLimiterEnabled = true

    // Mic (B4)
    @AppStorage("mic.fadeOut") private var micFadeOutSeconds = 1.5
    @AppStorage("mic.fadeIn") private var micFadeInSeconds = 2.0
    @AppStorage("mic.rewind") private var micRewindSeconds = 0.0

    // Skip (B5)
    @AppStorage("skip.defaultTiming") private var skipDefaultTiming = SkipTimingOption.nextBar.rawValue
    @AppStorage("skip.tempoJumpStyle") private var skipTempoJumpStyle = SkipJumpStyle.standard.rawValue

    // Clean Rules
    @AppStorage("rules.additionsMustBeClean") private var additionsMustBeClean = true
    @AppStorage("rules.userPicksAlwaysAllowed") private var userPicksAlwaysAllowed = true
    @AppStorage("rules.lyricBlur") private var lyricBlur = true
    @AppStorage("rules.noSameArtistBackToBack") private var noSameArtistBackToBack = true

    private let libraryRoot: URL

    init(libraryRoot: URL = LibraryStore.defaultRoot) {
        self.libraryRoot = libraryRoot
    }

    var body: some View {
        TabView {
            Tab("General", systemImage: "gearshape") {
                generalTab
            }

            Tab("Audio", systemImage: "speaker.wave.2") {
                audioTab
            }

            Tab("Mic", systemImage: "mic.fill") {
                micTab
            }

            Tab("Skip", systemImage: "forward.end.fill") {
                skipTab
            }

            Tab("Clean Rules", systemImage: "checkmark.shield") {
                cleanRulesTab
            }

            Tab("Library", systemImage: "folder") {
                libraryTab
            }
        }
        .frame(width: 560, height: 400)
    }

    // MARK: - General

    private var generalTab: some View {
        Form {
            Section("Playback Safety") {
                Toggle("Keep Mac awake while playing", isOn: $keepMacAwake)
                Toggle("Switch to backup mix if anything fails", isOn: $switchToBackupOnFailure)
                LabeledContent("Backup Mix") {
                    Text("backup/full_mix.m4a")
                        .foregroundStyle(.secondary)
                        .font(.callout.monospaced())
                }
            }
        }
        .formStyle(.grouped)
    }

    // MARK: - Audio

    private var audioTab: some View {
        Form {
            Section("Output Devices") {
                Picker("Speakers (Main Output)", selection: $mainOutputDevice) {
                    Text("PA mixer · USB Audio").tag("PA mixer · USB Audio")
                    Text("System Default").tag("System Default")
                    Text("Built-in Speakers").tag("Built-in Speakers")
                }

                Picker("Headphones (Preview)", selection: $headphoneCueDevice) {
                    Text("MacBook headphone jack").tag("MacBook headphone jack")
                    Text("USB Audio Cue").tag("USB Audio Cue")
                    Text("None").tag("None")
                }
            }

            Section {
                Toggle("Safety Limiter (−1 dBTP)", isOn: $safetyLimiterEnabled)
            } header: {
                Text("Master Chain")
            } footer: {
                Text("Protects speakers from clipping during transitions and live skips.")
                    .font(.footnote)
            }
        }
        .formStyle(.grouped)
    }

    // MARK: - Mic

    private var micTab: some View {
        Form {
            Section {
                HStack {
                    Text("Fade Out")
                    Spacer()
                    Slider(value: $micFadeOutSeconds, in: 0.5...4.0, step: 0.1)
                        .frame(width: 180)
                    Text(String(format: "%.1f s", micFadeOutSeconds))
                        .font(.body.monospacedDigit())
                        .foregroundStyle(.secondary)
                        .frame(width: 48, alignment: .trailing)
                }

                HStack {
                    Text("Fade In")
                    Spacer()
                    Slider(value: $micFadeInSeconds, in: 0.5...4.0, step: 0.1)
                        .frame(width: 180)
                    Text(String(format: "%.1f s", micFadeInSeconds))
                        .font(.body.monospacedDigit())
                        .foregroundStyle(.secondary)
                        .frame(width: 48, alignment: .trailing)
                }

                HStack {
                    Text("Rewind on Resume")
                    Spacer()
                    Slider(value: $micRewindSeconds, in: 0.0...2.0, step: 0.1)
                        .frame(width: 180)
                    Text(String(format: "%.1f s", micRewindSeconds))
                        .font(.body.monospacedDigit())
                        .foregroundStyle(.secondary)
                        .frame(width: 48, alignment: .trailing)
                }
            } header: {
                Text("Announcements")
            } footer: {
                Text("Equal-power fades pause playback at the exact sample so you can speak on the venue mic, then resume cleanly.")
                    .font(.footnote)
            }
        }
        .formStyle(.grouped)
    }

    // MARK: - Skip

    private var skipTab: some View {
        Form {
            Section {
                Picker("Emergency Skip Default Timing", selection: $skipDefaultTiming) {
                    ForEach(SkipTimingOption.allCases) { option in
                        Text(option.title).tag(option.rawValue)
                    }
                }

                Picker("Skip Style for Big Tempo Jumps", selection: $skipTempoJumpStyle) {
                    ForEach(SkipJumpStyle.allCases) { style in
                        Text(style.title).tag(style.rawValue)
                    }
                }
            } header: {
                Text("Emergency Skip")
            } footer: {
                Text("Skips always quantise to the beatgrid and land on a ranked entry cue in the target song.")
                    .font(.footnote)
            }
        }
        .formStyle(.grouped)
    }

    // MARK: - Clean Rules

    private var cleanRulesTab: some View {
        Form {
            Section("Default Party Rules") {
                Toggle("Songs the AI DJ adds must be clean", isOn: $additionsMustBeClean)
                Toggle("Keep your songs even if explicit", isOn: $userPicksAlwaysAllowed)
                Toggle("Blur swear words in lyrics on screen", isOn: $lyricBlur)
                Toggle("Never play the same artist twice in a row", isOn: $noSameArtistBackToBack)
            }
        }
        .formStyle(.grouped)
    }

    // MARK: - Library

    private var libraryTab: some View {
        Form {
            Section("Library Folders") {
                folderRow(title: "Mixes", url: libraryRoot.appending(path: "Mixes"))
                folderRow(title: "Inbox", url: libraryRoot.appending(path: "Inbox"))
                folderRow(title: "Briefs", url: libraryRoot.appending(path: "Briefs"))
            }
        }
        .formStyle(.grouped)
    }

    private func folderRow(title: String, url: URL) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.body)
                Text(url.path(percentEncoded: false))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
            Spacer()
            Button {
                revealInFinder(url)
            } label: {
                Label("Show in Finder", systemImage: "folder")
            }
            .buttonStyle(.glass)
            .accessibilityLabel("Show \(title) in Finder")
        }
    }

    private func revealInFinder(_ url: URL) {
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        NSWorkspace.shared.open(url)
    }
}

private enum SkipTimingOption: String, CaseIterable, Identifiable {
    case nextBar = "next_bar"
    case nextBeat = "next_beat"
    case phraseEnd = "phrase_end"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .nextBar: "On the next bar"
        case .nextBeat: "Right now (next beat)"
        case .phraseEnd: "At the end of this phrase"
        }
    }
}

private enum SkipJumpStyle: String, CaseIterable, Identifiable {
    case standard
    case backspin
    case brake

    var id: String { rawValue }

    var title: String {
        switch self {
        case .standard: "Standard (Echo Out)"
        case .backspin: "Backspin"
        case .brake: "Brake"
        }
    }
}

#Preview {
    EncoreSettingsView()
}
