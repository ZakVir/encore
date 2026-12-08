import EncoreKit
import Foundation

// `encore`: the command-line toolkit for the .encore format, used by the AI DJ while mixing.

let usage = """
encore — tools for Encore mix files (.encore / .encorez)

USAGE
  encore validate <file> [--json]          Check a mix; numbered errors. Exit 1 if invalid.
  encore info <file> [--json]              Summary: event, blocks, moments, run time.
  encore schema                            Print the manifest JSON Schema.
  encore new --brief <brief.json> <out.encore>   Create an empty skeleton from a brief.
  encore pack <file.encore> [out.encorez]  Zip a mix for AirDrop / sharing.
  encore unpack <file.encorez> [dir]       Unzip a shared mix.
  encore skipplan <file> --from <id> --at <seconds> --to <id> [--timing next_beat|next_bar|phrase_end]
                                           Show the Emergency Skip plan the engine would use.
  encore skiptest <file> [--count 500]     Plan random emergency skips and report any problems.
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

    case "info":
        let json = flag("--json")
        guard let path = arguments.first else { throw CLIError("usage: encore info <file>") }
        let package = try EncorePackage.load(from: try openPackage(path))
        let summary = ManifestSummary(package.manifest)
        if json {
            struct Info: Encodable {
                var name: String, date: String, tracks: Int, transitions: Int, moments: Int, holdPoints: Int, runTimeSeconds: Double
            }
            let m = package.manifest
            try printJSON(Info(name: m.event.name, date: m.event.date, tracks: summary.trackCount, transitions: m.transitions.count,
                               moments: m.moments.count, holdPoints: m.holdPoints.count, runTimeSeconds: summary.totalDuration))
        } else {
            print(summary.text)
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
        guard let path = arguments.first else { throw CLIError("usage: encore skiptest <file> [--count 500]") }
        let manifest = try EncorePackage.load(from: try openPackage(path)).manifest
        let result = SkipTester(manifest: manifest).run(count: count)
        print(result.text)
        return result.problems.isEmpty ? 0 : 1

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
