import AppKit
import EncoreKit
import SwiftUI

/// Native macOS Settings window for Encore (`Settings { EncoreSettingsView() }`).
struct EncoreSettingsView: View {
    enum SettingsTab: Hashable {
        case general, audio, mixing, cleanRules, computers
    }

    @State private var selectedTab: SettingsTab = .audio

    // General & Safety
    @AppStorage("general.keepAwake") private var keepMacAwake = true
    @AppStorage("general.backupFallback") private var switchToBackupOnFailure = true
    @AppStorage("general.backupMixPath") private var backupMixPath = "Desktop/FULL_BACKUP_MIX.mp3"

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

    // Computers
    @AppStorage("keychain.mac-pairing-code") private var pairingCode = ""

    private let libraryRoot: URL

    init(libraryRoot: URL = LibraryStore.defaultRoot) {
        self.libraryRoot = libraryRoot
    }

    var body: some View {
        TabView(selection: $selectedTab) {
            Tab("General", systemImage: "gearshape", value: SettingsTab.general) {
                generalTab
            }

            Tab("Audio", systemImage: "speaker.wave.2", value: SettingsTab.audio) {
                audioTab
            }

            Tab("Mixing", systemImage: "waveform", value: SettingsTab.mixing) {
                mixingTab
            }

            Tab("Clean Rules", systemImage: "checkmark.shield", value: SettingsTab.cleanRules) {
                cleanRulesTab
            }

            Tab("Computers", systemImage: "display", value: SettingsTab.computers) {
                computersTab
            }
        }
        .tint(Color.encorePink)
        .frame(width: 600, height: 500)
    }

    // MARK: - General

    private var generalTab: some View {
        Form {
            Section("Library Folders") {
                folderRow(title: "Mixes", url: libraryRoot.appending(path: "Mixes"))
                folderRow(title: "Inbox", url: libraryRoot.appending(path: "Inbox"))
                folderRow(title: "Briefs", url: libraryRoot.appending(path: "Briefs"))
            }
        }
        .formStyle(.grouped)
    }

    // MARK: - Audio (matches Settings.png 3 grouped sections)

    private var audioTab: some View {
        Form {
            Section {
                Picker("Speakers (main output)", selection: $mainOutputDevice) {
                    Text("PA mixer · USB Audio").tag("PA mixer · USB Audio")
                    Text("System Default").tag("System Default")
                    Text("Built-in Speakers").tag("Built-in Speakers")
                }
                .accessibilityLabel("Speakers, main output")

                Picker("Headphones (preview)", selection: $headphoneCueDevice) {
                    Text("MacBook headphone jack").tag("MacBook headphone jack")
                    Text("USB Audio Cue").tag("USB Audio Cue")
                    Text("None").tag("None")
                }
                .accessibilityLabel("Headphones, preview")

                Toggle("Safety limiter", isOn: $safetyLimiterEnabled)
                    .accessibilityLabel("Safety limiter")
            }

            Section {
                LabeledContent("Mic fade out / fade in") {
                    Text("\(Self.formatSeconds(micFadeOutSeconds)) / \(Self.formatSeconds(micFadeInSeconds))")
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                }
                .accessibilityLabel("Mic fade out and fade in duration")

                Picker("Emergency skip default timing", selection: $skipDefaultTiming) {
                    ForEach(SkipTimingOption.allCases) { option in
                        Text(option.title).tag(option.rawValue)
                    }
                }
                .accessibilityLabel("Emergency skip default timing")

                Picker("Skip style for big tempo jumps", selection: $skipTempoJumpStyle) {
                    ForEach(SkipJumpStyle.allCases) { style in
                        Text(style.title).tag(style.rawValue)
                    }
                }
                .accessibilityLabel("Skip style for big tempo jumps")
            }

            Section {
                Toggle("Keep Mac awake while playing", isOn: $keepMacAwake)
                    .accessibilityLabel("Keep Mac awake while playing")

                Toggle("Switch to backup mix if anything fails", isOn: $switchToBackupOnFailure)
                    .accessibilityLabel("Switch to backup mix if anything fails")

                LabeledContent("Backup mix") {
                    Text(backupMixPath)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
                .accessibilityLabel("Backup mix path")
            }
        }
        .formStyle(.grouped)
    }

    // MARK: - Mixing

    private var mixingTab: some View {
        Form {
            Section {
                HStack {
                    Text("Fade Out")
                    Spacer()
                    Slider(value: $micFadeOutSeconds, in: 0.5...4.0, step: 0.1)
                        .frame(width: 180)
                        .accessibilityLabel("Mic fade out seconds")
                    Text(Self.formatSeconds(micFadeOutSeconds))
                        .font(.body.monospacedDigit())
                        .foregroundStyle(.secondary)
                        .frame(width: 48, alignment: .trailing)
                }

                HStack {
                    Text("Fade In")
                    Spacer()
                    Slider(value: $micFadeInSeconds, in: 0.5...4.0, step: 0.1)
                        .frame(width: 180)
                        .accessibilityLabel("Mic fade in seconds")
                    Text(Self.formatSeconds(micFadeInSeconds))
                        .font(.body.monospacedDigit())
                        .foregroundStyle(.secondary)
                        .frame(width: 48, alignment: .trailing)
                }

                HStack {
                    Text("Rewind on Resume")
                    Spacer()
                    Slider(value: $micRewindSeconds, in: 0.0...2.0, step: 0.1)
                        .frame(width: 180)
                        .accessibilityLabel("Rewind on resume seconds")
                    Text(Self.formatSeconds(micRewindSeconds))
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

    // MARK: - Computers

    private var computersTab: some View {
        Form {
            Section("Pairing Code") {
                LabeledContent("6-Digit Code") {
                    Text(pairingCode.isEmpty ? "Not set" : pairingCode)
                        .font(.title3.weight(.semibold).monospacedDigit())
                        .foregroundStyle(pairingCode.isEmpty ? .secondary : .primary)
                        .textSelection(.enabled)
                }
                .accessibilityLabel("Mac pairing code")
            }

            Section("Paired iPhones") {
                LabeledContent("Remote Devices") {
                    Text("Listening on party Wi-Fi")
                        .foregroundStyle(.secondary)
                }
                .accessibilityLabel("Paired iPhone status")
            }
        }
        .formStyle(.grouped)
    }

    // MARK: - Helpers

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

    private static func formatSeconds(_ value: Double) -> String {
        value.truncatingRemainder(dividingBy: 1) == 0
            ? String(format: "%.0f s", value)
            : String(format: "%.1f s", value)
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
        case .nextBeat: "Right now"
        case .phraseEnd: "At the end of this phrase"
        }
    }
}

private enum SkipJumpStyle: String, CaseIterable, Identifiable {
    case standard = "echo_out"
    case backspin
    case brake

    var id: String { rawValue }

    var title: String {
        switch self {
        case .standard: "Echo out"
        case .backspin: "Backspin"
        case .brake: "Brake"
        }
    }
}

#Preview {
    EncoreSettingsView()
}
