import EncoreKit
import SwiftUI

struct LyricsView: View {
    let title: String
    let artist: String
    let artColor: Color
    var artURL: URL? = nil
    let lyrics: LyricsFile
    let currentTime: Double
    let blurProfanity: Bool
    let onSeek: (Double) -> Void
    let onCloseLyrics: () -> Void
    let onAirPlay: () -> Void
    let onQueue: () -> Void
    let onMore: () -> Void

    private var activeIndex: Int? {
        lyrics.lines.lastIndex { currentTime >= $0.start }
    }

    var body: some View {
        ZStack {
            meshBackground
                .ignoresSafeArea()

            VStack(spacing: 0) {
                compactHeader
                    .padding(.horizontal, 28)
                    .padding(.top, 24)
                    .padding(.bottom, 16)

                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVStack(alignment: .leading, spacing: 18) {
                            ForEach(Array(lyrics.lines.enumerated()), id: \.offset) { index, line in
                                Button {
                                    onSeek(line.start)
                                } label: {
                                    lyricLineView(line: line, index: index)
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                }
                                .buttonStyle(.plain)
                                .id(index)
                            }
                        }
                        .padding(.horizontal, 28)
                        .padding(.vertical, 32)
                    }
                    .scrollIndicators(.hidden)
                    .mask {
                        LinearGradient(
                            stops: [
                                .init(color: .white, location: 0.0),
                                .init(color: .white, location: 0.85),
                                .init(color: .clear, location: 1.0)
                            ],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    }
                    .onChange(of: activeIndex) { _, newIndex in
                        guard let newIndex else { return }
                        withAnimation(.easeInOut(duration: 0.35)) {
                            proxy.scrollTo(newIndex, anchor: .center)
                        }
                    }
                }

                utilityRow
                    .padding(.horizontal, 48)
                    .padding(.top, 10)
                    .padding(.bottom, 24)
            }
        }
        .preferredColorScheme(.dark)
    }

    private var meshBackground: some View {
        ZStack {
            MeshGradient(
                width: 3,
                height: 3,
                points: [
                    [0.0, 0.0], [0.5, 0.0], [1.0, 0.0],
                    [0.0, 0.5], [0.5, 0.5], [1.0, 0.5],
                    [0.0, 1.0], [0.5, 1.0], [1.0, 1.0]
                ],
                colors: [
                    artColor.opacity(0.6), artColor.opacity(0.32), Color.indigo.opacity(0.48),
                    artColor.opacity(0.42), Color.purple.opacity(0.42), Color.indigo.opacity(0.42),
                    Color.black.opacity(0.86), artColor.opacity(0.28), Color.black.opacity(0.92)
                ]
            )
            LinearGradient(
                colors: [.black.opacity(0.15), .black.opacity(0.55)],
                startPoint: .top,
                endPoint: .bottom
            )
        }
    }

    private var compactHeader: some View {
        HStack(spacing: 12) {
            Group {
                if let artURL, let image = UIImage(contentsOfFile: artURL.path) {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFill()
                } else {
                    LinearGradient(
                        colors: [artColor, artColor.opacity(0.6), .indigo.opacity(0.8)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                }
            }
            .frame(width: 54, height: 54)
            .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
            .accessibilityLabel("Album Artwork for \(title)")

            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.headline)
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                Text(artist)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }

            Spacer(minLength: 0)

            Button(action: onMore) {
                Image(systemName: "ellipsis")
                    .font(.body.weight(.semibold))
                    .frame(width: 34, height: 34)
            }
            .buttonStyle(.plain)
            .glassEffect(.regular.interactive(), in: .circle)
            .accessibilityLabel("More Options")
        }
    }

    @ViewBuilder
    private func lyricLineView(line: LyricsFile.Line, index: Int) -> some View {
        let isActive = index == activeIndex
        let opacity: Double = if isActive {
            1.0
        } else if let activeIndex, index < activeIndex {
            0.3
        } else {
            0.25
        }

        if blurProfanity && !line.profanity.isEmpty {
            blurredLineView(line: line)
                .opacity(opacity)
        } else {
            Text(line.text)
                .font(.title.bold())
                .foregroundStyle(.white)
                .opacity(opacity)
                .multilineTextAlignment(.leading)
        }
    }

    private func blurredLineView(line: LyricsFile.Line) -> some View {
        let segments = Self.splitSegments(text: line.text, spans: line.profanity)
        return HStack(spacing: 0) {
            ForEach(Array(segments.enumerated()), id: \.offset) { _, segment in
                Text(segment.text)
                    .font(.title.bold())
                    .foregroundStyle(.white)
                    .blur(radius: segment.isProfane ? 6 : 0)
            }
        }
        .accessibilityLabel(segments.map { $0.isProfane ? "censored" : $0.text }.joined())
    }

    private struct TextSegment {
        let text: String
        let isProfane: Bool
    }

    private static func splitSegments(text: String, spans: [LyricsFile.Span]) -> [TextSegment] {
        let sorted = spans.sorted { $0.location < $1.location }
        var result: [TextSegment] = []
        var cursor = 0
        let totalCount = text.count

        for span in sorted {
            let start = max(cursor, min(span.location, totalCount))
            let end = max(start, min(span.location + span.length, totalCount))
            if start > cursor {
                result.append(TextSegment(text: slice(text, from: cursor, to: start), isProfane: false))
            }
            if end > start {
                result.append(TextSegment(text: slice(text, from: start, to: end), isProfane: true))
            }
            cursor = end
        }
        if cursor < totalCount {
            result.append(TextSegment(text: slice(text, from: cursor, to: totalCount), isProfane: false))
        }
        return result
    }

    private static func slice(_ string: String, from start: Int, to end: Int) -> String {
        let startIdx = string.index(string.startIndex, offsetBy: start)
        let endIdx = string.index(string.startIndex, offsetBy: end)
        return String(string[startIdx..<endIdx])
    }

    private var utilityRow: some View {
        HStack {
            Button(action: onCloseLyrics) {
                Image(systemName: "quote.bubble")
                    .font(.title3)
                    .foregroundStyle(.primary)
                    .frame(width: 44, height: 44)
                    .background(.white.opacity(0.18), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Close Lyrics")

            Spacer()

            Button(action: onAirPlay) {
                Image(systemName: "airplayaudio")
                    .font(.title3)
                    .foregroundStyle(.secondary)
                    .frame(width: 44, height: 44)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Audio Output")

            Spacer()

            Button(action: onQueue) {
                Image(systemName: "list.bullet")
                    .font(.title3)
                    .foregroundStyle(.secondary)
                    .frame(width: 44, height: 44)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Playing Next Queue")
        }
    }
}

#Preview {
    let json = """
    {
      "track_id": "saffron-skies",
      "language": "en",
      "lines": [
        { "start": 0, "end": 4, "text": "Golden light across the city", "profanity": [] },
        { "start": 4, "end": 8, "text": "Hands up, the dhol is calling,", "profanity": [] },
        { "start": 8, "end": 12, "text": "everybody find the light", "profanity": [] },
        { "start": 12, "end": 16, "text": "Spin me round until the morning", "profanity": [] },
        { "start": 16, "end": 20, "text": "Dance like you don't give a damn", "profanity": [{ "location": 28, "length": 4 }] }
      ]
    }
    """
    let sampleLyrics = (try? JSONDecoder().decode(LyricsFile.self, from: Data(json.utf8)))
        ?? (try! JSONDecoder().decode(LyricsFile.self, from: Data("{\"track_id\":\"s\",\"language\":\"en\",\"lines\":[]}".utf8)))

    return LyricsView(
        title: "Saffron Skies",
        artist: "Arjun Mehra",
        artColor: .pink,
        lyrics: sampleLyrics,
        currentTime: 5.5,
        blurProfanity: true,
        onSeek: { _ in },
        onCloseLyrics: {},
        onAirPlay: {},
        onQueue: {},
        onMore: {}
    )
}
