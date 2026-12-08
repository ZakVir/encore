import AppKit
import EncoreKit
import SwiftUI

/// New Party brief editor matching the Setup screen specification.
/// Saves `brief.json` into `saveFolder` and copies a ready-to-paste AI DJ mixing prompt.
struct NewPartyBriefView: View {
    let saveFolder: URL

    @State private var brief: PartyBrief
    @State private var yourSongsText: String
    @State private var statusMessage: String?
    @State private var errorMessage: String?

    init(saveFolder: URL, initialBrief: PartyBrief = PartyBrief()) {
        self.saveFolder = saveFolder
        _brief = State(initialValue: initialBrief)
        _yourSongsText = State(initialValue: initialBrief.yourSongs.joined(separator: "\n"))
    }

    var body: some View {
        Form {
            headerSection
            eventSection
            runOfShowSection
            genresSection
            announcementsSection
            yourSongsSection
            mustPlaySection
            specialDancesSection
            rulesSection
        }
        .formStyle(.grouped)
        .navigationTitle("New Party")
        .toolbar {
            ToolbarItemGroup(placement: .primaryAction) {
                Button {
                    copyMixingPrompt()
                } label: {
                    Label("Copy Mixing Prompt", systemImage: "doc.on.doc")
                }
                .buttonStyle(.glass)
                .accessibilityLabel("Copy Mixing Prompt")

                Button {
                    saveBrief()
                } label: {
                    Label("Save Brief", systemImage: "square.and.arrow.down")
                }
                .buttonStyle(.glassProminent)
                .accessibilityLabel("Save Brief")
            }
        }
        .safeAreaInset(edge: .bottom) {
            if let message = errorMessage ?? statusMessage {
                Text(message)
                    .font(.callout)
                    .foregroundStyle(errorMessage != nil ? Color.red : Color.secondary)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 8)
                    .glassEffect(.regular, in: .capsule)
                    .padding(.bottom, 12)
            }
        }
    }

    // MARK: - Sections

    private var headerSection: some View {
        Section {
            VStack(alignment: .leading, spacing: 4) {
                Text("New Party")
                    .font(.largeTitle.bold())
                Text("Tell Encore about the night. Your AI DJ plans the set, suggests clean songs, and mixes it.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            .padding(.vertical, 4)
        }
    }

    private var eventSection: some View {
        Section("The Event") {
            TextField("Party Name", text: $brief.event.name)
            TextField("Date (yyyy-MM-dd)", text: $brief.event.date)
            TextField(
                "Start Time (HH:mm)",
                text: Binding(
                    get: { brief.event.startTime ?? "" },
                    set: { brief.event.startTime = $0.isEmpty ? nil : $0 }
                )
            )
            TextField(
                "Venue",
                text: Binding(
                    get: { brief.event.venue ?? "" },
                    set: { brief.event.venue = $0.isEmpty ? nil : $0 }
                )
            )
            TextField("Time Zone", text: $brief.event.timezone)
        }
    }

    private var runOfShowSection: some View {
        Section("Run of Show") {
            ForEach($brief.event.runOfShow.indices, id: \.self) { index in
                HStack(spacing: 12) {
                    TextField("HH:mm", text: $brief.event.runOfShow[index].time)
                        .labelsHidden()
                        .frame(width: 72)
                    TextField("Milestone", text: $brief.event.runOfShow[index].label)
                        .labelsHidden()
                    Button(role: .destructive) {
                        brief.event.runOfShow.remove(at: index)
                    } label: {
                        Image(systemName: "minus.circle")
                            .accessibilityLabel("Remove Run of Show Item")
                    }
                    .buttonStyle(.borderless)
                }
            }

            Button {
                brief.event.runOfShow.append(RunOfShowItem(time: "20:00", label: ""))
            } label: {
                Label("Add Schedule Item", systemImage: "plus")
            }
            .buttonStyle(.glass)
        }
    }

    private var genresSection: some View {
        Section {
            ForEach($brief.genres) { $genre in
                HStack(spacing: 12) {
                    TextField("Genre", text: $genre.name)
                        .frame(width: 150)
                    Slider(value: $genre.share, in: 0...1, step: 0.01)
                    Text("\(Int((genre.share * 100).rounded()))%")
                        .font(.body.monospacedDigit())
                        .foregroundStyle(.secondary)
                        .frame(width: 44, alignment: .trailing)
                    Button(role: .destructive) {
                        brief.genres.removeAll { $0.id == genre.id }
                    } label: {
                        Image(systemName: "minus.circle")
                            .accessibilityLabel("Remove Genre")
                    }
                    .buttonStyle(.borderless)
                }
            }

            Button {
                brief.genres.append(GenreShare(name: "New Genre", share: 0.10))
            } label: {
                Label("Add Genre", systemImage: "plus")
            }
            .buttonStyle(.glass)
        } header: {
            HStack {
                Text("Genres")
                Spacer()
                Text("Share of the night")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        } footer: {
            let totalPercent = Int((brief.genres.reduce(0) { $0 + $1.share } * 100).rounded())
            Text("Total: \(totalPercent)%")
                .font(.footnote.monospacedDigit())
        }
    }

    private var announcementsSection: some View {
        Section {
            ForEach($brief.announcements.indices, id: \.self) { index in
                HStack(spacing: 12) {
                    TextField("Announcement · when · music waits", text: $brief.announcements[index])
                    Button(role: .destructive) {
                        brief.announcements.remove(at: index)
                    } label: {
                        Image(systemName: "minus.circle")
                            .accessibilityLabel("Remove Announcement")
                    }
                    .buttonStyle(.borderless)
                }
            }

            Button {
                brief.announcements.append("")
            } label: {
                Label("Add Announcement", systemImage: "plus")
            }
            .buttonStyle(.glass)
        } header: {
            Text("Announcements")
        } footer: {
            Text("The mix is fully planned. Use the Mic button any time for extra announcements.")
                .font(.footnote)
        }
    }

    private var yourSongsSection: some View {
        Section {
            TextEditor(text: $yourSongsText)
                .font(.body)
                .frame(minHeight: 96)
                .onChange(of: yourSongsText) { _, newValue in
                    brief.yourSongs = newValue
                        .components(separatedBy: .newlines)
                        .map { $0.trimmingCharacters(in: .whitespaces) }
                        .filter { !$0.isEmpty }
                }
        } header: {
            HStack {
                Text("Your Songs")
                Spacer()
                Text("Always kept, even if explicit")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        } footer: {
            Text("Paste one song per line (Title — Artist).")
                .font(.footnote)
        }
    }

    private var mustPlaySection: some View {
        Section("Must-Play Moments") {
            ForEach($brief.mustPlay.indices, id: \.self) { index in
                HStack(spacing: 12) {
                    TextField("Moment · Time · Song", text: $brief.mustPlay[index])
                    Button(role: .destructive) {
                        brief.mustPlay.remove(at: index)
                    } label: {
                        Image(systemName: "minus.circle")
                            .accessibilityLabel("Remove Must-Play Moment")
                    }
                    .buttonStyle(.borderless)
                }
            }

            Button {
                brief.mustPlay.append("")
            } label: {
                Label("Add Must-Play Moment", systemImage: "plus")
            }
            .buttonStyle(.glass)
        }
    }

    private var specialDancesSection: some View {
        Section("Special Dances") {
            ForEach($brief.dances) { $dance in
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        TextField("Dance Name", text: $dance.name)
                            .font(.headline)
                        Picker("Kind", selection: $dance.kind) {
                            ForEach(Moment.Kind.allCases, id: \.self) { kind in
                                Text(kindLabel(kind)).tag(kind)
                            }
                        }
                        .frame(width: 160)
                        Button(role: .destructive) {
                            brief.dances.removeAll { $0.id == dance.id }
                        } label: {
                            Image(systemName: "trash")
                                .accessibilityLabel("Remove Special Dance")
                        }
                        .buttonStyle(.borderless)
                    }

                    TextField(
                        "Songs (comma-separated)",
                        text: Binding(
                            get: { dance.songs.joined(separator: ", ") },
                            set: { value in
                                dance.songs = value
                                    .split(separator: ",")
                                    .map { $0.trimmingCharacters(in: .whitespaces) }
                                    .filter { !$0.isEmpty }
                            }
                        )
                    )

                    HStack(spacing: 12) {
                        TextField(
                            "Start (m:ss)",
                            text: Binding(
                                get: { dance.start ?? "" },
                                set: { dance.start = $0.isEmpty ? nil : $0 }
                            )
                        )
                        TextField(
                            "End (m:ss)",
                            text: Binding(
                                get: { dance.end ?? "" },
                                set: { dance.end = $0.isEmpty ? nil : $0 }
                            )
                        )
                        TextField("When", text: $dance.when)
                    }

                    HStack(spacing: 12) {
                        TextField("Performers", text: $dance.performers)
                        Toggle("Hold Before", isOn: $dance.holdBefore)
                            .fixedSize()
                    }
                }
                .padding(.vertical, 4)
            }

            Button {
                brief.dances.append(DanceBrief())
            } label: {
                Label("Add Special Dance", systemImage: "plus")
            }
            .buttonStyle(.glass)
        }
    }

    private var rulesSection: some View {
        Section("Rules") {
            Toggle("Songs the AI DJ adds must be clean", isOn: $brief.rules.additionsMustBeClean)
            Toggle("Blur swear words in lyrics on screen", isOn: $brief.rules.lyricBlur)
            Toggle("Never play the same artist twice in a row", isOn: $brief.rules.noSameArtistBackToBack)
            Toggle("Keep your songs even if explicit", isOn: $brief.rules.userPicksAlwaysAllowed)
            HStack {
                Text("Max Tempo Stretch")
                Spacer()
                Slider(value: $brief.rules.maxStretchPercent, in: 2...12, step: 1)
                    .frame(width: 160)
                Text("\(Int(brief.rules.maxStretchPercent.rounded()))%")
                    .font(.body.monospacedDigit())
                    .foregroundStyle(.secondary)
                    .frame(width: 36, alignment: .trailing)
            }
        }
    }

    // MARK: - Actions

    private func saveBrief() {
        errorMessage = nil
        do {
            let url = try PartyBrief.save(brief, to: saveFolder)
            statusMessage = "Saved brief to \(url.lastPathComponent)"
        } catch {
            errorMessage = "Could not save brief: \(error.localizedDescription)"
        }
    }

    private func copyMixingPrompt() {
        errorMessage = nil
        let prompt = brief.mixingPrompt()
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(prompt, forType: .string)
        statusMessage = "Mixing prompt copied to clipboard"
    }

    private func kindLabel(_ kind: Moment.Kind) -> String {
        switch kind {
        case .performance: "Performance"
        case .groupDance: "Group Dance"
        case .coupleDance: "Couple Dance"
        case .entrance: "Entrance"
        case .ceremony: "Ceremony"
        case .announcement: "Announcement"
        case .slowSong: "Slow Song"
        }
    }
}

#Preview {
    NavigationStack {
        NewPartyBriefView(saveFolder: URL.temporaryDirectory)
    }
    .frame(width: 760, height: 820)
}
