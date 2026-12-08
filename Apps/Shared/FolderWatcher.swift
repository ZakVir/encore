import Foundation

/// Watches folders for changes (new, renamed or updated `.encore` packages) and calls back, debounced.
/// Uses kqueue directory vnodes via DispatchSource, which works on macOS and iOS.
/// A package written by Claude Code changes the folder entry when it's created or renamed into place;
/// updates inside an existing package are caught by also watching each package's manifest.json.
final class FolderWatcher: @unchecked Sendable {
    private var sources: [DispatchSourceFileSystemObject] = []
    private let queue = DispatchQueue(label: "app.encore.folder-watcher")
    private var pending: DispatchWorkItem?
    private let debounce: TimeInterval
    private let onChange: @Sendable () -> Void

    init(debounce: TimeInterval = 1.0, onChange: @escaping @Sendable () -> Void) {
        self.debounce = debounce
        self.onChange = onChange
    }

    deinit { stop() }

    /// (Re)starts watching the folders and every `manifest.json` directly inside them.
    func watch(folders: [URL]) {
        queue.async { [self] in
            stopLocked()
            var paths = folders
            for folder in folders {
                let packages = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
                paths += packages.filter { $0.pathExtension == "encore" }.map { $0.appending(path: "manifest.json") }
            }
            for path in paths { add(path) }
        }
    }

    func stop() { queue.sync { stopLocked() } }

    private func stopLocked() {
        sources.forEach { $0.cancel() }
        sources.removeAll()
    }

    private func add(_ url: URL) {
        let fd = open(url.path, O_EVTONLY)
        guard fd >= 0 else { return }
        let source = DispatchSource.makeFileSystemObjectSource(fileDescriptor: fd, eventMask: [.write, .rename, .delete, .extend], queue: queue)
        source.setEventHandler { [weak self] in self?.schedule() }
        source.setCancelHandler { close(fd) }
        source.resume()
        sources.append(source)
    }

    private func schedule() {
        pending?.cancel()
        let work = DispatchWorkItem { [onChange] in onChange() }
        pending = work
        queue.asyncAfter(deadline: .now() + debounce, execute: work)
    }
}
