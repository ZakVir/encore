import AppKit
import CoreAudio
import EncoreKit
import SwiftUI

/// Native macOS Settings window for Encore (`Settings { EncoreSettingsView() }`).
struct EncoreSettingsView: View {
    enum SettingsTab: Hashable {
        case general, audio, mixing, cleanRules, claude, computers
    }

    @State private var selectedTab: SettingsTab = .audio

    // General & Safety
    @AppStorage("general.keepAwake") private var keepMacAwake = true
    @AppStorage("general.backupFallback") private var switchToBackupOnFailure = true

    // Audio
    // Empty means "System Default". Only stored for now; playback does not route to it yet.
    @AppStorage("audio.outputDeviceUID") private var outputDeviceUID = ""
    @AppStorage("audio.cueDeviceUID") private var cueDeviceUID = ""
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

    // Claude (Add Song): the key lives in the keychain store, never in a plain preference.
    @AppStorage(ClaudeSettings.preferenceKey) private var claudeChoosesTransitions = true
    @State private var apiKeyDraft = ""
    @State private var hasAPIKey = false

    @State private var outputDevices: [AudioOutputDevice] = []

    private let libraryRoot: URL
    /// The open party's `backup/full_mix.m4a`, if a party is open.
    private let backupMixURL: URL?

    init(libraryRoot: URL = LibraryStore.defaultRoot, backupMixURL: URL? = nil) {
        self.libraryRoot = libraryRoot
        self.backupMixURL = backupMixURL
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

            Tab("Claude", systemImage: "sparkles", value: SettingsTab.claude) {
                claudeTab
            }

            Tab("Computers", systemImage: "display", value: SettingsTab.computers) {
                computersTab
            }
        }
        .tint(Color.encorePink)
        .frame(width: 600, height: 500)
        .onAppear { outputDevices = AudioOutputDevice.all() }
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
                Picker("Speakers (main output)", selection: $outputDeviceUID) {
                    Text(defaultDeviceLabel).tag("")
                    ForEach(outputDevices) { device in
                        Text(device.name).tag(device.uid)
                    }
                    if !outputDeviceUID.isEmpty, !outputDevices.contains(where: { $0.uid == outputDeviceUID }) {
                        Text("Disconnected device").tag(outputDeviceUID)
                    }
                }
                .accessibilityLabel("Speakers, main output")

                Picker("Headphones (preview)", selection: $cueDeviceUID) {
                    Text("None").tag("")
                    ForEach(outputDevices) { device in
                        Text(device.name).tag(device.uid)
                    }
                    if !cueDeviceUID.isEmpty, !outputDevices.contains(where: { $0.uid == cueDeviceUID }) {
                        Text("Disconnected device").tag(cueDeviceUID)
                    }
                }
                .accessibilityLabel("Headphones, preview")

                Toggle("Safety limiter", isOn: $safetyLimiterEnabled)
                    .toggleStyle(.checkbox)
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
                    .toggleStyle(.checkbox)
                    .accessibilityLabel("Keep Mac awake while playing")

                Toggle("Switch to backup mix if anything fails", isOn: $switchToBackupOnFailure)
                    .toggleStyle(.checkbox)
                    .accessibilityLabel("Switch to backup mix if anything fails")

                LabeledContent("Backup mix") {
                    Text(backupMixLabel)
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
                    .toggleStyle(.checkbox)
                Toggle("Keep your songs even if explicit", isOn: $userPicksAlwaysAllowed)
                    .toggleStyle(.checkbox)
                Toggle("Blur swear words in lyrics on screen", isOn: $lyricBlur)
                    .toggleStyle(.checkbox)
                Toggle("Never play the same artist twice in a row", isOn: $noSameArtistBackToBack)
                    .toggleStyle(.checkbox)
            }
        }
        .formStyle(.grouped)
    }

    // MARK: - Claude

    private var claudeTab: some View {
        Form {
            Section {
                SecureField("Anthropic API key", text: $apiKeyDraft,
                            prompt: Text(hasAPIKey ? "Saved. Paste a new key to replace it." : "sk-ant-…"))
                    .onSubmit(saveAPIKey)
                    .accessibilityLabel("Anthropic API key")

                HStack(spacing: 10) {
                    Button("Save Key", action: saveAPIKey)
                        .buttonStyle(.glassProminent)
                        .tint(Color.encorePink)
                        .disabled(apiKeyDraft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    Button("Remove", role: .destructive, action: removeAPIKey)
                        .buttonStyle(.glass)
                        .disabled(!hasAPIKey)
                    Spacer()
                    Link("Get an API key", destination: URL(string: "https://console.anthropic.com/settings/keys")!)
                }

                LabeledContent("Status") {
                    Text(hasAPIKey ? "A key is saved on this Mac" : "No key saved")
                        .foregroundStyle(.secondary)
                }
            } header: {
                Text("Anthropic")
            }

            Section {
                Toggle("Let Claude choose transitions for added songs", isOn: $claudeChoosesTransitions)
                    .toggleStyle(.checkbox)
                    .disabled(!hasAPIKey)
            } footer: {
                Text("Only the songs' analysis (tempo, key, phrases) and titles are sent to Claude — never the audio. Uses your Anthropic account.")
                    .font(.footnote)
            }
        }
        .formStyle(.grouped)
        .onAppear { hasAPIKey = ClaudeSettings.apiKey != nil }
    }

    private func saveAPIKey() {
        let key = apiKeyDraft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !key.isEmpty else { return }
        KeychainStore.set(key, for: KeychainStore.anthropicAPIKeyAccount)
        apiKeyDraft = ""
        hasAPIKey = ClaudeSettings.apiKey != nil
    }

    private func removeAPIKey() {
        KeychainStore.set(nil, for: KeychainStore.anthropicAPIKeyAccount)
        apiKeyDraft = ""
        hasAPIKey = false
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

    private var defaultDeviceLabel: String {
        if let name = AudioOutputDevice.defaultOutputName() { return "System Default (\(name))" }
        return "System Default"
    }

    private var backupMixLabel: String {
        guard let url = backupMixURL,
              FileManager.default.fileExists(atPath: url.path(percentEncoded: false)) else { return "Not rendered yet" }
        return (url.path(percentEncoded: false) as NSString).abbreviatingWithTildeInPath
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

    private static func formatSeconds(_ value: Double) -> String {
        value.truncatingRemainder(dividingBy: 1) == 0
            ? String(format: "%.0f s", value)
            : String(format: "%.1f s", value)
    }
}

/// An output-capable CoreAudio device.
struct AudioOutputDevice: Identifiable, Hashable {
    let uid: String
    let name: String
    var id: String { uid }

    static func all() -> [AudioOutputDevice] {
        var address = AudioObjectPropertyAddress(mSelector: kAudioHardwarePropertyDevices,
                                                 mScope: kAudioObjectPropertyScopeGlobal,
                                                 mElement: kAudioObjectPropertyElementMain)
        var size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, &size) == noErr,
              size > 0 else { return [] }
        var ids = [AudioDeviceID](repeating: 0, count: Int(size) / MemoryLayout<AudioDeviceID>.size)
        guard AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, &size, &ids) == noErr else { return [] }
        return ids.compactMap { id in
            guard hasOutput(id), let uid = string(id, kAudioDevicePropertyDeviceUID),
                  let name = string(id, kAudioObjectPropertyName) else { return nil }
            return AudioOutputDevice(uid: uid, name: name)
        }
    }

    static func defaultOutputName() -> String? {
        var address = AudioObjectPropertyAddress(mSelector: kAudioHardwarePropertyDefaultOutputDevice,
                                                 mScope: kAudioObjectPropertyScopeGlobal,
                                                 mElement: kAudioObjectPropertyElementMain)
        var device = AudioDeviceID(0)
        var size = UInt32(MemoryLayout<AudioDeviceID>.size)
        guard AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, &size, &device) == noErr,
              device != 0 else { return nil }
        return string(device, kAudioObjectPropertyName)
    }

    private static func hasOutput(_ device: AudioDeviceID) -> Bool {
        var address = AudioObjectPropertyAddress(mSelector: kAudioDevicePropertyStreamConfiguration,
                                                 mScope: kAudioObjectPropertyScopeOutput,
                                                 mElement: kAudioObjectPropertyElementMain)
        var size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(device, &address, 0, nil, &size) == noErr, size > 0 else { return false }
        let raw = UnsafeMutableRawPointer.allocate(byteCount: Int(size), alignment: MemoryLayout<AudioBufferList>.alignment)
        defer { raw.deallocate() }
        guard AudioObjectGetPropertyData(device, &address, 0, nil, &size, raw) == noErr else { return false }
        let list = UnsafeMutableAudioBufferListPointer(raw.assumingMemoryBound(to: AudioBufferList.self))
        return list.reduce(0) { $0 + Int($1.mNumberChannels) } > 0
    }

    private static func string(_ device: AudioObjectID, _ selector: AudioObjectPropertySelector) -> String? {
        var address = AudioObjectPropertyAddress(mSelector: selector,
                                                 mScope: kAudioObjectPropertyScopeGlobal,
                                                 mElement: kAudioObjectPropertyElementMain)
        var value: Unmanaged<CFString>?
        var size = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
        guard AudioObjectGetPropertyData(device, &address, 0, nil, &size, &value) == noErr,
              let value else { return nil }
        return value.takeRetainedValue() as String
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
