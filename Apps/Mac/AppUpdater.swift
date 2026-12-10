import AppKit
import Foundation
import Observation
import SwiftUI

/// "Check for Updates…": Encore is built from its GitHub source, so an update is a `git pull` of the source folder,
/// a Release build with `xcodebuild`, and a swap of the running app for the new one (then a relaunch).
/// The source folder is the one this app was built from (Info.plist `EncoreSourceRoot`), or a copy cloned into
/// Application Support on a Mac that never had one.
@MainActor @Observable
final class AppUpdater {
    enum Phase: Equatable {
        case idle
        case checking
        case upToDate
        case available(count: Int, summary: [String])
        case updating(String)
        case ready
        case failed(String)
    }

    static let shared = AppUpdater()
    static let repoURL = "https://github.com/ZakVir/encore.git"

    private(set) var phase: Phase = .idle
    private(set) var log = ""
    var showWindow = false

    /// Where the source lives.
    var sourceRoot: URL {
        if let custom = UserDefaults.standard.string(forKey: "updater.sourceRoot"), !custom.isEmpty { return URL(filePath: custom) }
        if let built = Bundle.main.object(forInfoDictionaryKey: "EncoreSourceRoot") as? String, !built.isEmpty, !built.hasPrefix("$"),
           FileManager.default.fileExists(atPath: URL(filePath: built).appending(path: ".git").path) {
            return URL(filePath: built)
        }
        return URL.applicationSupportDirectory.appending(path: "Encore/source")
    }

    private var hasSource: Bool { FileManager.default.fileExists(atPath: sourceRoot.appending(path: ".git").path) }

    func check() {
        guard !isBusy else { return }
        showWindow = true
        phase = .checking
        log = ""
        Task {
            do {
                if !hasSource {
                    phase = .available(count: 1, summary: ["Download Encore's source (first update on this Mac)"])
                    return
                }
                let branch = try await run("git", ["rev-parse", "--abbrev-ref", "HEAD"])
                try await run("git", ["fetch", "--quiet", "origin", branch])
                let count = Int(try await run("git", ["rev-list", "--count", "HEAD..origin/\(branch)"])) ?? 0
                if count == 0 { phase = .upToDate; return }
                let subjects = try await run("git", ["log", "--format=%s", "-n", "8", "HEAD..origin/\(branch)"])
                phase = .available(count: count, summary: subjects.split(separator: "\n").map(String.init))
            } catch {
                phase = .failed(error.localizedDescription)
            }
        }
    }

    func update() {
        guard !isBusy else { return }
        Task {
            do {
                if !hasSource {
                    phase = .updating("Downloading the source…")
                    try FileManager.default.createDirectory(at: sourceRoot.deletingLastPathComponent(), withIntermediateDirectories: true)
                    try await run("git", ["clone", "--depth", "50", Self.repoURL, sourceRoot.path], in: sourceRoot.deletingLastPathComponent())
                } else {
                    phase = .updating("Downloading changes…")
                    try await run("git", ["pull", "--ff-only"])
                }
                if FileManager.default.fileExists(atPath: sourceRoot.appending(path: "project.yml").path),
                   (try? await run("which", ["xcodegen"])) != nil {
                    phase = .updating("Preparing the project…")
                    try await run("xcodegen", ["generate"])
                }
                phase = .updating("Building Encore (a few minutes)…")
                let derived = sourceRoot.appending(path: "build/update")
                try await run("xcodebuild", ["-project", "Encore.xcodeproj", "-scheme", "EncoreMac", "-configuration", "Release",
                                             "-destination", "platform=macOS", "-derivedDataPath", derived.path, "build", "-quiet"])
                let built = derived.appending(path: "Build/Products/Release/Encore.app")
                guard FileManager.default.fileExists(atPath: built.path) else { throw UpdateError("The build finished but Encore.app is missing.") }
                phase = .ready
                staged = built
            } catch {
                phase = .failed(error.localizedDescription)
            }
        }
    }

    private var staged: URL?

    /// Quits, swaps the app bundle in place, and opens the new one.
    func relaunch() {
        guard let staged else { return }
        let target = Bundle.main.bundleURL
        let pid = ProcessInfo.processInfo.processIdentifier
        let script = """
        while kill -0 \(pid) 2>/dev/null; do sleep 0.2; done
        rm -rf "\(target.path).old"
        mv "\(target.path)" "\(target.path).old" && ditto "\(staged.path)" "\(target.path)" && rm -rf "\(target.path).old" \
          || { rm -rf "\(target.path)"; mv "\(target.path).old" "\(target.path)"; }
        open "\(target.path)"
        """
        let process = Process()
        process.executableURL = URL(filePath: "/bin/sh")
        process.arguments = ["-c", script]
        try? process.run()
        NSApp.terminate(nil)
    }

    var isBusy: Bool {
        switch phase { case .checking, .updating: true; default: false }
    }

    struct UpdateError: LocalizedError {
        let message: String
        init(_ message: String) { self.message = message }
        var errorDescription: String? { message }
    }

    /// Runs a tool from the source folder off the main thread; returns trimmed stdout, throws with the output tail.
    @discardableResult
    private func run(_ tool: String, _ args: [String], in directory: URL? = nil) async throws -> String {
        let cwd = directory ?? sourceRoot
        let result = try await Task.detached(priority: .userInitiated) { () -> (Int32, String) in
            let process = Process()
            process.executableURL = URL(filePath: "/usr/bin/env")
            process.arguments = [tool] + args
            process.currentDirectoryURL = cwd
            var env = ProcessInfo.processInfo.environment
            env["PATH"] = "/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin:" + (env["PATH"] ?? "")
            process.environment = env
            let pipe = Pipe()
            process.standardOutput = pipe
            process.standardError = pipe
            try process.run()
            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            process.waitUntilExit()
            return (process.terminationStatus, String(decoding: data, as: UTF8.self))
        }.value
        log += "$ \(tool) \(args.joined(separator: " "))\n\(result.1)\n"
        guard result.0 == 0 else {
            let tail = result.1.split(separator: "\n").suffix(4).joined(separator: "\n")
            throw UpdateError("\(tool) failed: \(tail.isEmpty ? "exit \(result.0)" : tail)")
        }
        return result.1.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

/// The small window "Check for Updates…" opens.
struct UpdaterView: View {
    @State private var updater = AppUpdater.shared
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Label("Encore Updates", systemImage: "arrow.triangle.2.circlepath").font(.title3.weight(.semibold))
            switch updater.phase {
            case .idle, .checking:
                HStack { ProgressView().controlSize(.small); Text("Checking GitHub for a newer Encore…") }
            case .upToDate:
                Text("You're on the newest Encore.")
                HStack { Spacer(); Button("OK") { dismiss() }.keyboardShortcut(.defaultAction) }
            case .available(let count, let summary):
                Text(count == 1 ? "1 new change is ready." : "\(count) new changes are ready.")
                VStack(alignment: .leading, spacing: 4) {
                    ForEach(summary, id: \.self) { Text("• \($0)").font(.callout).foregroundStyle(.secondary).lineLimit(2) }
                }
                Text("Updating rebuilds Encore on this Mac, then restarts it. Don't update in the middle of a party.")
                    .font(.caption).foregroundStyle(.secondary)
                HStack {
                    Spacer()
                    Button("Later") { dismiss() }
                    Button("Update") { updater.update() }.keyboardShortcut(.defaultAction)
                }
            case .updating(let step):
                HStack { ProgressView().controlSize(.small); Text(step) }
            case .ready:
                Text("The new Encore is built. Restart to use it.")
                HStack { Spacer(); Button("Later") { dismiss() }; Button("Restart Encore") { updater.relaunch() }.keyboardShortcut(.defaultAction) }
            case .failed(let message):
                Text("The update didn't work.").font(.headline)
                Text(message).font(.caption.monospaced()).foregroundStyle(.secondary).textSelection(.enabled).lineLimit(6)
                HStack { Spacer(); Button("Close") { dismiss() }; Button("Try Again") { updater.check() } }
            }
        }
        .padding(20)
        .frame(width: 440)
        .tint(.encorePink)
    }
}
