import EncoreKit
import Foundation

// `encore`: the command-line toolkit for the .encore format, used by the AI DJ while mixing.

let usage = """
encore — tools for Encore mix files (.encore / .encorez)

USAGE
  encore validate <file> [--json]          Check a mix; numbered errors. Exit 1 if invalid.
  encore info <file> [--json]              Summary: event, sets, blocks, moments, run time.
  encore analyze <audio> [--json]          Analyse a song (tempo, beats, key, energy, phrases) as Add Song does.
  encore schema                            Print the manifest JSON Schema.
  encore new --brief <brief.json> <out.encore>   Create an empty skeleton from a brief.
  encore pack <file.encore> [out.encorez]  Zip a mix for AirDrop / sharing.
  encore unpack <file.encorez> [dir]       Unzip a shared mix.
  encore skipplan <file> --from <id> --at <seconds> --to <id> [--timing next_beat|next_bar|phrase_end]
                                           Show the Emergency Skip plan the engine would use.
  encore skiptest <file> [--count 500] [--sets 200]
                                           Plan random emergency skips and report any problems.
                                           --sets N also renders N random set changes and checks them
                                           for clicks, gaps, peaks and loudness jumps. Exit 1 on any failure.
  encore setrender <file> <out-dir> [--count 10]
                                           Render representative set changes (every set pair, every timing,
                                           a loop wrap and a set hand-off) to WAV files plus a README.md.
  encore soak <file> [--loops N] [--no-skip]   Play the whole mix with mic, skip, holds and an output change.
  encore demo [out.encore]                 Build the demo mix (Cousin's Party).
  encore render <file.encore> [--only-dirty]  Render the backup mix (backup/full_mix.m4a).
  encore preview <file.encore> --transition <id>  Render a 40 s transition preview (previews/<id>.m4a).
  encore --version
"""

struct CLIError: Error, CustomStringConvertible {
    var description: String
    init(_ description: String) { self.description = description }
}

var arguments = Array(CommandLine.arguments.dropFirst())

@MainActor func flag(_ name: String) -> Bool {
    if let index = arguments.firstIndex(of: name) { arguments.remove(at: index); return true }
    return false
}

@MainActor func option(_ name: String) -> String? {
    guard let index = arguments.firstIndex(of: name), index + 1 < arguments.count else { return nil }
    let value = arguments[index + 1]
    arguments.removeSubrange(index...(index + 1))
    return value
}

func fileURL(_ path: String) -> URL {
    URL(filePath: (path as NSString).expandingTildeInPath, relativeTo: URL(filePath: FileManager.default.currentDirectoryPath, directoryHint: .isDirectory))
        .standardizedFileURL
}

/// Opens a .encore, or unpacks a .encorez to a temporary folder first.
func openPackage(_ path: String) throws -> URL {
    let url = fileURL(path)
    if url.pathExtension == EncorePackage.zippedExtension {
        let temp = FileManager.default.temporaryDirectory.appending(path: "encore-\(UUID().uuidString)")
        return try ZipArchive.unpack(url, into: temp)
    }
    return url
}

func printJSON(_ value: some Encodable) throws {
    print(String(decoding: try EncoreCoding.encoder().encode(value), as: UTF8.self))
}

// MARK: Sets

func levelText(_ db: Double) -> String { String(format: "%g dB", db) }

func endText(_ set: MixSet, in manifest: Manifest) -> String {
    switch set.end.mode {
    case .loop: return "loop"
    case .stop: return "stop"
    case .nextSet: return "next set" + (manifest.nextSet(after: set.id).map { " → \($0.name)" } ?? "")
    case .hold: return "hold" + (manifest.nextSet(after: set.id).map { " → \($0.name)" } ?? "")
    }
}

/// `ManifestSummary.text`, with a "Sets" list and The Night broken down per set when the event has several sets.
func infoText(_ manifest: Manifest) -> String {
    let text = ManifestSummary(manifest).text
    guard manifest.hasSets, !text.components(separatedBy: "\n").contains("Sets") else { return text }
    let lines = text.components(separatedBy: "\n")
    guard let night = lines.firstIndex(of: "The Night") else { return text }
    var after = night + 1
    while after < lines.count, lines[after].hasPrefix("  ") { after += 1 }
    var out = Array(lines[..<night])
    let ordered = manifest.orderedSets
    out.append("Sets")
    for (index, set) in ordered.enumerated() {
        let previous = index > 0 ? ordered[index - 1] : nil
        let pass = MixSchedule(manifest: manifest, setID: set.id, chain: false).totalDuration
        out.append("  \(set.name) · \(set.kind.displayName) · \(set.startDescription(previous: previous)) · ends: \(endText(set, in: manifest))"
                   + " · \(levelText(set.levelDB)) · \(ManifestSummary.clock(pass)) per pass")
    }
    out.append("")
    out.append("The Night")
    for set in ordered {
        out.append("  \(set.name)")
        let schedule = MixSchedule(manifest: manifest, setID: set.id, chain: false)
        for block in set.timeline {
            let start = schedule.items.first { $0.blockID == block.id }?.start ?? block.plannedStart
            let kind = block.kind == .moment ? " (moment)" : ""
            out.append("    \(ManifestSummary.clock(start))  \(block.name)\(kind) · \(block.entries.count) tracks")
        }
    }
    out += lines[after...]
    return out.joined(separator: "\n")
}

func fileSlug(_ text: String) -> String {
    let allowed = Set("abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789")
    var result = ""
    for character in text {
        if allowed.contains(character) { result.append(character) } else if !result.hasSuffix("-") { result.append("-") }
    }
    return result.trimmingCharacters(in: CharacterSet(charactersIn: "-"))
}

/// Renders representative set changes to WAV files in `directory`, with a README listing each plan's reason.
func setRender(package: EncorePackage, directory: URL, count: Int) throws -> Int32 {
    let manifest = package.manifest
    let sets = manifest.orderedSets
    guard sets.count > 1 else { throw CLIError("setrender needs an event with at least 2 sets") }
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    let renderer = SetChangeRenderer()
    let planner = SetChangePlanner()
    let cache = AudioCache(capacity: 16)
    let timings = SkipTiming.allCases
    var passes: [String: [MixSchedule.Item]] = [:]
    for set in sets {
        let items = MixSchedule(manifest: manifest, setID: set.id, chain: false).items
            .filter { $0.momentID == nil && manifest.tracks[$0.trackID] != nil }
        if !items.isEmpty { passes[set.id] = items }
    }
    var pairs: [(from: MixSet, to: MixSet)] = []
    for from in sets where passes[from.id] != nil {
        for to in sets where to.id != from.id { pairs.append((from, to)) }
    }
    guard !pairs.isEmpty else { throw CLIError("No set has a song to change from.") }

    var readme = ["# Set change renders", "", "\(manifest.event.name): \(sets.count) sets. 44.1 kHz, 16-bit stereo WAV; each file runs about 4 s before the change and 8 s after the new song lands.",
                  "Checks: clicks (jump > \(SetChangeRenderer.Analysis.clickThreshold)), gaps (> \(Int(SetChangeRenderer.Analysis.gapSeconds * 1000)) ms), peak (> \(SetChangeRenderer.Analysis.peakLimit)), loudness jump (>= \(Int(SetChangeRenderer.Analysis.loudnessLimit)) LU after the set levels).", ""]
    var written = 0
    var warnings = 0

    func record(_ name: String, title: String, reason: String, result: SetChangeRenderer.Result) throws {
        let url = directory.appending(path: name)
        try SetChangeRenderer.wavData(result.channels, sampleRate: result.sampleRate).write(to: url)
        let analysis = SetChangeRenderer.Analysis(result)
        written += 1
        let flags = analysis.failures
        warnings += flags.count
        print("  \(name)\(flags.isEmpty ? "" : "  ⚠︎ " + flags.joined(separator: "; "))")
        readme += ["## \(name)", "", "- Change: \(title)", "- Reason: \(reason)",
                   String(format: "- Set level: %@ → %@ (applied %.1f…%.1f dB)", levelText(result.fromLevelDB), levelText(result.toLevelDB),
                          result.minLevelDB, result.maxLevelDB),
                   "- Checks: \(analysis.summary)\(flags.isEmpty ? "" : " — PROBLEMS: " + flags.joined(separator: "; "))", ""]
    }

    // Every ordered pair of sets at least once, cycling the three timings and different songs and positions.
    let total = max(count, pairs.count)
    let fractions = [0.25, 0.4, 0.55, 0.7]
    var index = 0
    for number in 0..<total {
        let pair = pairs[number % pairs.count]
        let timing = timings[number % timings.count]
        let items = passes[pair.from.id]!
        let item = items[(number / pairs.count + number) % items.count]
        var rendered: (plan: SkipPlan, result: SetChangeRenderer.Result, position: Double)?
        for fraction in [fractions[number % fractions.count], 0.2, 0.1] {
            let position = item.trackFrom + item.duration * fraction
            if let made = try? renderer.renderChange(package: package, outgoing: item, position: position, toSetID: pair.to.id,
                                                     timing: timing, planner: planner, cache: cache) {
                rendered = (made.plan, made.result, position)
                break
            }
        }
        guard let rendered else { print("  skipped \(pair.from.id) → \(pair.to.id) (\(timing.rawValue)): no plan"); continue }
        index += 1
        let name = String(format: "%02d-%@-to-%@-%@-%@.wav", index, fileSlug(pair.from.id), fileSlug(pair.to.id),
                          fileSlug(rendered.plan.technique.rawValue), fileSlug(timing.rawValue))
        let song = manifest.tracks[item.trackID]?.title ?? item.trackID
        try record(name, title: "\(pair.from.name) → \(pair.to.name), leaving “\(song)” at \(String(format: "%.1f", rendered.position)) s (\(timing.displayName))",
                   reason: rendered.plan.reason, result: rendered.result)
    }

    // A loop wrap and a set hand-off, rendered the way the engine plays the planned transition.
    func boundary(_ items: [MixSchedule.Item], at index: Int, kind: String, title: String) throws {
        let outgoing = items[index - 1], incoming = items[index]
        let transition = manifest.transitions.first { $0.from == outgoing.trackID && $0.to == incoming.trackID }
        let technique = transition?.technique ?? .fade
        let result = try renderer.renderBoundary(package: package, items: items, boundary: index, technique: technique, cache: cache)
        let reason = transition.map { $0.reason.isEmpty ? "Planned \($0.technique.displayName.lowercased()) of \($0.lengthBars) bars." : $0.reason }
            ?? "No planned transition: the last song fades out, then the next set starts."
        let name = String(format: "%02d-%@-to-%@-%@-%@.wav", written + 1, fileSlug(outgoing.setID), fileSlug(incoming.setID),
                          fileSlug(technique.rawValue), kind)
        try record(name, title: title, reason: reason, result: result)
    }
    if let set = sets.first(where: { $0.end.mode == .loop }) {
        let pass = MixSchedule(manifest: manifest, setID: set.id, chain: false).items
        if let last = pass.last, last.loopSetID == set.id {
            let wrap = MixSchedule.loopPass(manifest: manifest, setID: set.id, after: last)
            if !wrap.pass.isEmpty {
                let items = Array(pass.dropLast()) + [wrap.last] + wrap.pass
                try boundary(items, at: pass.count, kind: "loop", title: "\(set.name) loops: the last song blends back into the first")
            }
        }
    }
    let handoffs = sets.filter { $0.end.mode != .loop }
    for set in handoffs.sorted(by: { ($0.end.mode == .nextSet ? 0 : 1) < ($1.end.mode == .nextSet ? 0 : 1) }) {
        let items = MixSchedule(manifest: manifest, setID: set.id).items
        if let k = items.indices.dropFirst().first(where: { items[$0].setID != items[$0 - 1].setID }) {
            let next = manifest.set(id: items[k].setID)?.name ?? items[k].setID
            try boundary(items, at: k, kind: "exit", title: "\(set.name) hands off to \(next) (planned, end: \(endText(set, in: manifest)))")
            break
        }
    }

    try readme.joined(separator: "\n").write(to: directory.appending(path: "README.md"), atomically: true, encoding: .utf8)
    print("Wrote \(written) renders and README.md to \(directory.path)\(warnings > 0 ? " (\(warnings) problems flagged)" : "")")
    return 0
}

@MainActor func run() throws -> Int32 {
    guard let command = arguments.first else { print(usage); return 0 }
    arguments.removeFirst()
    switch command {
    case "validate":
        let json = flag("--json")
        guard let path = arguments.first else { throw CLIError("usage: encore validate <file> [--json]") }
        let report = Validator.validate(package: try openPackage(path))
        if json { try printJSON(report) } else {
            print(report.readableText)
            if !report.issues.isEmpty { print("\n\(report.errors.count) errors, \(report.warnings.count) warnings") }
        }
        return report.isValid ? 0 : 1

    case "analyze":
        guard let path = arguments.first else { throw CLIError("usage: encore analyze <audio file> [--json]") }
        let url = fileURL(path)
        let started = Date()
        let analyzed = try TrackAnalyzer().analyze(url: url, id: "song")
        let track = analyzed.track
        if flag("--json") {
            print(String(decoding: try EncoreCoding.encoder().encode(track), as: UTF8.self))
        } else {
            print("\(track.title) — \(track.artist)")
            print(String(format: "Tempo %.2f BPM (confidence %.2f) · %@ (%@) · energy %d · %.1f LUFS",
                         track.bpm, track.bpmConfidence, track.key, track.camelot, track.energy, track.loudnessLUFS ?? 0))
            print("\(ManifestSummary.clock(track.duration)) · \(track.barCount) bars · first downbeat \(String(format: "%.3f", track.beatgrid.downbeats.first ?? 0)) s")
            print("Phrases: " + track.phrases.map { "\($0.startBar) \($0.label.rawValue)" }.joined(separator: ", "))
            print("Entry cues: " + track.entryCues.map { "#\($0.rank) bar \($0.bar) \($0.label)\($0.vocalFree ? " (no vocals)" : "")" }.joined(separator: ", "))
            print(String(format: "Analysed in %.1f s", Date().timeIntervalSince(started)))
        }
        return 0

    case "info":
        let json = flag("--json")
        guard let path = arguments.first else { throw CLIError("usage: encore info <file>") }
        let package = try EncorePackage.load(from: try openPackage(path))
        let summary = ManifestSummary(package.manifest)
        if json {
            struct SetInfo: Encodable {
                var id: String, name: String, kind: String, start: String, end: String, levelDB: Double, onePassSeconds: Double
            }
            struct Info: Encodable {
                var name: String, date: String, tracks: Int, transitions: Int, moments: Int, holdPoints: Int, runTimeSeconds: Double
                var sets: [SetInfo]?
            }
            let m = package.manifest
            let ordered = m.orderedSets
            let setInfo: [SetInfo]? = m.hasSets ? ordered.enumerated().map { index, set in
                SetInfo(id: set.id, name: set.name, kind: set.kind.rawValue,
                        start: set.startDescription(previous: index > 0 ? ordered[index - 1] : nil), end: set.end.mode.rawValue,
                        levelDB: set.levelDB, onePassSeconds: MixSchedule(manifest: m, setID: set.id, chain: false).totalDuration)
            } : nil
            try printJSON(Info(name: m.event.name, date: m.event.date, tracks: summary.trackCount, transitions: m.transitions.count,
                               moments: m.moments.count, holdPoints: m.holdPoints.count, runTimeSeconds: summary.totalDuration,
                               sets: setInfo))
        } else {
            print(infoText(package.manifest))
        }
        return 0

    case "schema":
        print(String(decoding: try EncoreCoding.schemaData(), as: UTF8.self))
        return 0

    case "new":
        guard let briefPath = option("--brief"), let out = arguments.first else {
            throw CLIError("usage: encore new --brief <brief.json> <out.encore>")
        }
        struct Brief: Decodable { var event: Event }
        let brief = try EncoreCoding.decoder().decode(Brief.self, from: Data(contentsOf: fileURL(briefPath)))
        let manifest = Manifest(createdBy: CreatedBy(tool: "encore new", toolVersion: "1.0"), event: brief.event)
        let package = try EncorePackage.create(at: fileURL(out), manifest: manifest)
        try FileManager.default.copyItem(at: fileURL(briefPath), to: package.url.appending(path: "brief.json"))
        print("Created \(package.url.path)")
        return 0

    case "pack":
        guard let path = arguments.first else { throw CLIError("usage: encore pack <file.encore> [out.encorez]") }
        let source = fileURL(path)
        let destination = arguments.count > 1 ? fileURL(arguments[1])
            : source.deletingPathExtension().appendingPathExtension(EncorePackage.zippedExtension)
        try ZipArchive.pack(package: source, to: destination)
        print("Packed \(destination.path)")
        return 0

    case "unpack":
        guard let path = arguments.first else { throw CLIError("usage: encore unpack <file.encorez> [dir]") }
        let directory = arguments.count > 1 ? fileURL(arguments[1]) : fileURL(".")
        let url = try ZipArchive.unpack(fileURL(path), into: directory)
        print("Unpacked \(url.path)")
        return 0

    case "skipplan":
        guard let fromID = option("--from"), let at = option("--at").flatMap(Double.init), let toID = option("--to"),
              let path = arguments.first else {
            throw CLIError("usage: encore skipplan <file> --from <id> --at <seconds> --to <id> [--timing next_bar]")
        }
        let timing = SkipTiming(rawValue: option("--timing") ?? "next_bar") ?? .nextBar
        let manifest = try EncorePackage.load(from: try openPackage(path)).manifest
        try printJSON(try SkipPlanner().plan(manifest: manifest, from: fromID, at: at, to: toID, timing: timing))
        return 0

    case "skiptest":
        let count = option("--count").flatMap(Int.init) ?? 500
        let setChanges = option("--sets").flatMap(Int.init)
        guard let path = arguments.first else { throw CLIError("usage: encore skiptest <file> [--count 500] [--sets 200]") }
        let package = try EncorePackage.load(from: try openPackage(path))
        let tester = SkipTester(package: package)
        let result = tester.run(count: count)
        print(result.text)
        var failed = !result.problems.isEmpty
        if let setChanges {
            let sets = tester.runSetChanges(count: setChanges)
            print("")
            print(sets.text)
            failed = failed || !sets.problems.isEmpty
        }
        return failed ? 1 : 0

    case "setrender":
        let count = option("--count").flatMap(Int.init) ?? 10
        guard arguments.count >= 2 else { throw CLIError("usage: encore setrender <file> <out-dir> [--count 10]") }
        let package = try EncorePackage.load(from: try openPackage(arguments[0]))
        return try setRender(package: package, directory: fileURL(arguments[1]), count: count)

    case "demo":
        let out = fileURL(arguments.first ?? "Cousin's Party.encore")
        let package = try DemoBuilder().build(at: out)
        print("Built \(package.url.path)")
        print(ManifestSummary(package.manifest).toastLine)
        return 0

    case "render":
        let onlyDirty = flag("--only-dirty")
        guard let path = arguments.first else { throw CLIError("usage: encore render <file.encore> [--only-dirty]") }
        var package = try EncorePackage.load(from: fileURL(path))
        if onlyDirty && !package.manifest.transitions.contains(where: \.dirty) {
            print("Nothing to render")
            return 0
        }
        let output = try MixRenderer().renderMix(package: package)
        let backup = package.resolve("backup/full_mix.m4a")
        try AudioIO.writeAAC(output.channels, sampleRate: output.sampleRate, to: backup)
        for index in package.manifest.transitions.indices {
            package.manifest.transitions[index].dirty = false
        }
        try package.save()
        print(String(format: "Rendered backup mix: %@ (%@, peak %.2f dBFS)", backup.path,
                     ManifestSummary.clock(output.duration), 20 * log10(Double(max(output.peak, 1e-9)))))
        return 0

    case "preview":
        guard let transitionID = option("--transition"), let path = arguments.first else {
            throw CLIError("usage: encore preview <file.encore> --transition <id>")
        }
        let package = try EncorePackage.load(from: fileURL(path))
        let output = try MixRenderer().renderTransitionPreview(transitionID: transitionID, package: package)
        let destination = package.resolve("previews/\(transitionID).m4a")
        try AudioIO.writeAAC(output.channels, sampleRate: output.sampleRate, to: destination)
        print(destination.path)
        return 0

    case "enginetest":
        // Hidden smoke test: plays a few seconds, toggles the Mic, and prints the clock.
        guard let path = arguments.first else { throw CLIError("usage: encore enginetest <file.encore>") }
        let engine = PlaybackEngine()
        engine.load(try EncorePackage.load(from: fileURL(path)))
        engine.fader = MicFader(fadeOutSeconds: 1, fadeInSeconds: 1)
        engine.play()
        func wait(_ seconds: Double) {
            let end = Date.now.addingTimeInterval(seconds)
            while Date.now < end { RunLoop.main.run(until: .now.addingTimeInterval(0.05)) }
        }
        func report(_ label: String) {
            print(String(format: "%@  mix %.2fs  playing=%@  mic=%@  now=%@ next=%@  transition in %.1fs", label, engine.mixTime,
                         "\(engine.isPlaying)", engine.mic.buttonTitle, engine.currentTrack?.title ?? "-", engine.nextTrack?.title ?? "-",
                         engine.transitionStatus?.secondsUntil ?? -1))
        }
        wait(2); report("play  ")
        engine.setMic(on: true); wait(1.5); report("mic on")
        let paused = engine.mixTime; wait(1); report("paused")
        engine.setMic(on: false); wait(1.5); report("resume")
        if let plan = engine.planSkip(to: "dhol-diaries", timing: .nextBar) {
            print("skip plan: \(plan.technique.displayName), starts at track \(String(format: "%.2f", plan.startTime))s, lands on \(plan.landing.label)")
            engine.confirmSkip(plan)
            wait(5); report("skipped")
        }
        if let error = engine.lastError { print("error:", error) }
        engine.stop()
        return abs(paused - engine.mixTime) > 0.5 ? 0 : 1

    case "soak":
        // Hidden test tool (M9 soak): plays the whole mix N times with mic pauses, a skip, holds resumed
        // automatically and a simulated output change, checking the clock never stalls and nothing errors.
        guard let path = arguments.first else { throw CLIError("usage: encore soak <file.encore> [--loops 1]") }
        let loops = Int(option("--loops") ?? "1") ?? 1
        let noSkip = flag("--no-skip")
        var problems: [String] = []
        for loop in 1...loops {
            let engine = PlaybackEngine()
            engine.load(try EncorePackage.load(from: fileURL(path)))
            engine.fader = MicFader(fadeOutSeconds: 0.5, fadeInSeconds: 0.5)
            engine.play()
            var lastTime = -1.0, stalled = 0.0, didMic = false, didSkip = false, didUnplug = false
            let deadline = Date.now.addingTimeInterval(engine.totalDuration * 1.5 + 60)
            while Date.now < deadline {
                RunLoop.main.run(until: .now.addingTimeInterval(0.25))
                let t = engine.mixTime
                if engine.mic.isOn {
                    // Hold point or our mic test: resume after a moment, as the person would.
                    RunLoop.main.run(until: .now.addingTimeInterval(1))
                    engine.setMic(on: false)
                    continue
                }
                if engine.isPlaying {
                    stalled = t > lastTime + 0.01 ? 0 : stalled + 0.25
                    if stalled > 3 { problems.append(String(format: "loop %d: clock stalled at %.1fs", loop, t)); break }
                }
                lastTime = t
                if !didMic, t > 10 { didMic = true; engine.setMic(on: true) }
                if !didUnplug, t > 20 { didUnplug = true; engine.recoverFromConfigurationChange() }
                if !noSkip, !didSkip, t > 30, let target = engine.manifest?.playOrder.last, let plan = engine.planSkip(to: target, timing: .nextBar) {
                    didSkip = true; engine.confirmSkip(plan)
                }
                if !engine.isPlaying, !engine.mic.isOn, t >= engine.totalDuration - 1 { break }
                if let error = engine.lastError { problems.append("loop \(loop): \(error)"); break }
            }
            print(String(format: "loop %d: reached %.1fs of %.1fs, output recoveries %d, holds passed %d", loop, engine.mixTime,
                         engine.totalDuration, engine.outputRecoveries, engine.timeline.filter { ($0.holdAt ?? .infinity) < engine.mixTime }.count))
            engine.stop()
        }
        print(problems.isEmpty ? "Soak passed." : problems.joined(separator: "\n"))
        return problems.isEmpty ? 0 : 1

    case "remotewatch":
        // Hidden debug tool: connect like an iPhone remote and print what the Mac sends.
        let host = arguments.first ?? "127.0.0.1"
        let code = option("--code")
        let client = RemoteClient()
        let send = option("--send")
        client.connect(host: host, port: 52_100, deviceName: "encore-cli", pairingCode: code)
        if let send {
            let wait = Date.now.addingTimeInterval(1)
            while Date.now < wait { RunLoop.main.run(until: .now.addingTimeInterval(0.1)) }
            switch send {
            case "mic-on": client.send(.mic(on: true))
            case "mic-off": client.send(.mic(on: false))
            case "pause": client.send(.pause)
            case "play": client.send(.play)
            default: if send.hasPrefix("skip:") { client.send(.skip(to: String(send.dropFirst(5)), timing: .nextBar)) }
            }
        }
        let end = Date.now.addingTimeInterval(Double(option("--seconds") ?? "4") ?? 4)
        let printer = Task {
            for await message in client.serverMessages { print(message) }
        }
        while Date.now < end { RunLoop.main.run(until: .now.addingTimeInterval(0.1)) }
        printer.cancel()
        print("state:", client.connectionState)
        return 0

    case "--version", "version":
        print("encore 1.0 (format v\(Manifest.currentVersion))")
        return 0

    case "--help", "-h", "help":
        print(usage)
        return 0

    default:
        throw CLIError("unknown command “\(command)”. Run `encore --help`.")
    }
}

do {
    exit(try run())
} catch {
    let message = (error as? LocalizedError)?.errorDescription ?? "\(error)"
    FileHandle.standardError.write(Data("encore: \(message)\n".utf8))
    exit(1)
}
