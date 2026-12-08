import AppKit
import EncoreKit
import SwiftUI

/// New Party brief editor matching `design-src/screens/mac/Setup.png` and `Setup.html`.
/// Saves `brief.json` into `saveFolder` and copies a ready-to-paste AI DJ mixing prompt.
struct NewPartyBriefView: View {
    let saveFolder: URL

    @Environment(\.dismiss) private var dismiss

    @State private var brief: PartyBrief
    @State private var yourSongsText: String
    @State private var guestsText = "About 120, kids to grandparents"
    @State private var lengthText = "4 hours"
    @State private var statusMessage: String?
    @State private var errorMessage: String?

    init(saveFolder: URL, initialBrief: PartyBrief = PartyBrief()) {
        self.saveFolder = saveFolder
        _brief = State(initialValue: initialBrief)
        _yourSongsText = State(initialValue: initialBrief.yourSongs.joined(separator: "\n"))
    }

    var body: some View {
        ZStack {
            pastelMeshBackground
                .ignoresSafeArea()

            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("New Party")
                            .font(.largeTitle.bold())
                        Text("Tell Encore about the night. Your AI DJ plans the set, suggests clean songs, and mixes it.")
                            .font(.subheadline)
                            .foregroundStyle(.white.opacity(0.85))
                    }

                    GlassEffectContainer(spacing: 18) {
                        HStack(alignment: .top, spacing: 18) {
                            VStack(spacing: 18) {
                                eventCard
                                genresCard
                                announcementsCard
                            }
                            .frame(maxWidth: .infinity)

                            VStack(spacing: 18) {
                                yourSongsCard
                                mustPlayCard
                                rulesCard
                            }
                            .frame(maxWidth: .infinity)
                        }
                    }
                }
                .padding(.horizontal, 44)
                .padding(.vertical, 28)
            }
            .foregroundStyle(.white)
        }
        .tint(.encorePink)
        .toolbar {
            ToolbarItemGroup(placement: .primaryAction) {
                Button("Cancel") {
                    dismiss()
                }
                .buttonStyle(.glass)
                .keyboardShortcut(.cancelAction)
                .accessibilityLabel("Cancel")

                Button("Plan My Party") {
                    planMyParty()
                }
                .buttonStyle(.glassProminent)
                .keyboardShortcut(.defaultAction)
                .accessibilityLabel("Plan My Party")
            }
        }
        .safeAreaInset(edge: .bottom) {
            if let message = errorMessage ?? statusMessage {
                Text(message)
                    .font(.callout)
                    .foregroundStyle(errorMessage != nil ? Color.red : Color.white)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 8)
                    .glassEffect(.regular, in: .capsule)
                    .padding(.bottom, 12)
            }
        }
    }

    // MARK: - Background

    private var pastelMeshBackground: some View {
        MeshGradient(
            width: 3,
            height: 3,
            points: [
                [0, 0], [0.5, 0], [1, 0],
                [0, 0.5], [0.5, 0.5], [1, 0.5],
                [0, 1], [0.5, 1], [1, 1]
            ],
            colors: [
                Color(red: 0.61, green: 0.54, blue: 0.47), Color(red: 0.50, green: 0.54, blue: 0.63), Color(red: 0.50, green: 0.59, blue: 0.55),
                Color(red: 0.56, green: 0.52, blue: 0.56), Color(red: 0.63, green: 0.48, blue: 0.53), Color(red: 0.53, green: 0.57, blue: 0.55),
                Color(red: 0.49, green: 0.58, blue: 0.50), Color(red: 0.63, green: 0.54, blue: 0.49), Color(red: 0.56, green: 0.54, blue: 0.55)
            ]
        )
    }

    // MARK: - Left Column Cards

    private var eventCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("The Event")
                .font(.headline)

            Grid(horizontalSpacing: 12, verticalSpacing: 10) {
                GridRow {
                    labeledField("Name", text: $brief.event.name)
                    labeledField("Date", text: $brief.event.date)
                }
                GridRow {
                    labeledField("Guests", text: $guestsText)
                    labeledField("Length", text: $lengthText)
                }
            }
        }
        .padding(18)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
    }

    private func labeledField(_ label: String, text: Binding<String>) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label)
                .font(.caption)
                .foregroundStyle(.white.opacity(0.82))
            TextField(label, text: text)
                .textFieldStyle(.plain)
                .font(.subheadline)
                .padding(.horizontal, 10)
                .frame(height: 34)
                .background(.white.opacity(0.12), in: .rect(cornerRadius: 10))
                .overlay(
                    RoundedRectangle(cornerRadius: 10)
                        .stroke(.white.opacity(0.28), lineWidth: 1)
                )
        }
    }

    private var genresCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Genres")
                    .font(.headline)
                Spacer()
                Text("Share of the night")
                    .font(.subheadline)
                    .foregroundStyle(.white.opacity(0.8))
            }

            ForEach($brief.genres) { $genre in
                HStack(spacing: 12) {
                    Text(genre.name)
                        .font(.subheadline)
                        .frame(width: 120, alignment: .leading)
                        .lineLimit(1)
                    Slider(value: $genre.share, in: 0...1, step: 0.01)
                        .accessibilityLabel("\(genre.name) Share")
                    Text("\(Int((genre.share * 100).rounded()))%")
                        .font(.subheadline.monospacedDigit())
                        .frame(width: 38, alignment: .trailing)
                }
                .frame(height: 30)
            }

            Button("Add Genre") {
                brief.genres.append(GenreShare(name: "New Genre", share: 0.10))
            }
            .buttonStyle(.glass)
            .controlSize(.small)
            .padding(.top, 4)
            .accessibilityLabel("Add Genre")
        }
        .padding(18)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
    }

    private var announcementsCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Announcements")
                .font(.headline)

            VStack(alignment: .leading, spacing: 4) {
                ForEach(brief.announcements, id: \.self) { line in
                    Text(line)
                        .font(.caption)
                        .foregroundStyle(.white.opacity(0.9))
                }
                Text("The mix is fully planned. Use the Mic button any time for extra announcements.")
                    .font(.caption)
                    .foregroundStyle(.white.opacity(0.82))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(18)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
    }

    // MARK: - Right Column Cards

    private var yourSongsCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Your Songs")
                    .font(.headline)
                Spacer()
                Text("Always kept, even if explicit")
                    .font(.subheadline)
                    .foregroundStyle(.white.opacity(0.8))
            }

            TextEditor(text: $yourSongsText)
                .font(.subheadline)
                .scrollContentBackground(.hidden)
                .padding(8)
                .frame(height: 150)
                .background(.white.opacity(0.12), in: .rect(cornerRadius: 12))
                .overlay(
                    RoundedRectangle(cornerRadius: 12)
                        .stroke(.white.opacity(0.28), lineWidth: 1)
                )
                .accessibilityLabel("Your Songs")
                .onChange(of: yourSongsText) { _, newValue in
                    brief.yourSongs = newValue
                        .components(separatedBy: .newlines)
                        .map { $0.trimmingCharacters(in: .whitespaces) }
                        .filter { !$0.isEmpty }
                }
        }
        .padding(18)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
    }

    private var mustPlayCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Must-Play Moments")
                .font(.headline)

            VStack(alignment: .leading, spacing: 8) {
                ForEach(brief.mustPlay, id: \.self) { item in
                    let parts = item.split(separator: "·", maxSplits: 1).map { $0.trimmingCharacters(in: .whitespaces) }
                    HStack {
                        Text(parts.first ?? item)
                            .font(.subheadline)
                        Spacer()
                        if parts.count > 1 {
                            Text(parts[1])
                                .font(.subheadline)
                                .foregroundStyle(.white.opacity(0.85))
                        }
                    }
                }
            }
        }
        .padding(18)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
    }

    private var rulesCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Rules")
                .font(.headline)

            VStack(spacing: 8) {
                ruleRow("Songs the AI DJ adds must be clean", isOn: $brief.rules.additionsMustBeClean)
                ruleRow("Blur swear words in lyrics on screen", isOn: $brief.rules.lyricBlur)
                ruleRow("Never play the same artist twice in a row", isOn: $brief.rules.noSameArtistBackToBack)
            }
        }
        .padding(18)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
    }

    private func ruleRow(_ title: String, isOn: Binding<Bool>) -> some View {
        HStack {
            Text(title)
                .font(.subheadline)
            Spacer()
            Toggle(title, isOn: isOn)
                .toggleStyle(.checkbox)
                .labelsHidden()
        }
        .frame(height: 28)
    }

    // MARK: - Actions

    private func planMyParty() {
        errorMessage = nil
        do {
            let url = try PartyBrief.save(brief, to: saveFolder)
            let prompt = brief.mixingPrompt()
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(prompt, forType: .string)
            statusMessage = "Saved \(url.lastPathComponent) and copied mixing prompt"
        } catch {
            errorMessage = "Could not save brief: \(error.localizedDescription)"
        }
    }
}

#Preview {
    NavigationStack {
        NewPartyBriefView(saveFolder: URL.temporaryDirectory)
    }
    .frame(width: 1120, height: 760)
}
