import Foundation

extension MixRenderer {
    /// Renders a 40-second preview of a single transition (`20 s` before to `20 s` after the transition start),
    /// mixing the two neighbouring schedule items at their relative mix times and applying the peak limiter.
    public func renderTransitionPreview(
        transitionID: String,
        package: EncorePackage,
        windowHalfSeconds: Double = 20
    ) throws -> Output {
        let manifest = package.manifest
        guard let transition = manifest.transition(id: transitionID) else {
            throw EncoreError.invalidManifest("unknown transition \(transitionID)")
        }

        let schedule = MixSchedule(manifest: manifest)
        let items = schedule.items
        guard let fromIndex = items.indices.dropLast().first(where: {
            items[$0].trackID == transition.from && items[$0 + 1].trackID == transition.to
        }) else {
            throw EncoreError.invalidManifest("transition \(transitionID) (\(transition.from) -> \(transition.to)) is not adjacent in the timeline")
        }

        let toIndex = fromIndex + 1
        let cache = AudioCache(capacity: 4)
        let fromPiece = try renderPiece(
            item: items[fromIndex],
            previous: fromIndex > 0 ? items[fromIndex - 1] : nil,
            next: items[toIndex],
            index: fromIndex,
            package: package,
            cache: cache
        )
        let toPiece = try renderPiece(
            item: items[toIndex],
            previous: items[fromIndex],
            next: toIndex + 1 < items.count ? items[toIndex + 1] : nil,
            index: toIndex,
            package: package,
            cache: cache
        )

        let transitionStart = items[toIndex].start
        let windowStart = max(0, transitionStart - windowHalfSeconds)
        let windowEnd = transitionStart + windowHalfSeconds
        let totalFrames = max(1, Int((windowEnd - windowStart) * sampleRate))
        var out = [[Float]](repeating: [Float](repeating: 0, count: totalFrames), count: 2)

        for piece in [fromPiece, toPiece] {
            let offset = Int((piece.mixStart - windowStart) * sampleRate)
            for channel in 0..<min(out.count, piece.channels.count) {
                let src = piece.channels[channel]
                let dstStart = max(0, offset)
                let dstEnd = min(totalFrames, offset + src.count)
                guard dstStart < dstEnd else { continue }
                for dstIndex in dstStart..<dstEnd {
                    out[channel][dstIndex] += src[dstIndex - offset]
                }
            }
        }

        limit(&out)
        return Output(channels: out, sampleRate: sampleRate)
    }
}
