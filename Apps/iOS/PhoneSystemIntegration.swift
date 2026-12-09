import ActivityKit
import EncoreKit
import Foundation
import MediaPlayer

/// Lock Screen, Live Activity, Dynamic Island and Control Center (C2, B4): keeps them in step with `PhoneModel`,
/// and routes their buttons back into it.
@MainActor
final class PhoneSystemIntegration {
    private weak var model: PhoneModel?
    private var activity: Activity<EncoreActivityAttributes>?
    private var lastState: EncoreActivityAttributes.ContentState?
    private var loop: Task<Void, Never>?
    private var artwork: MPMediaItemArtwork?
    private var artworkTrackID: String?

    /// Nonisolated: MediaPlayer calls the image handler on its own queue.
    nonisolated private static func artwork(_ image: UIImage) -> MPMediaItemArtwork {
        MPMediaItemArtwork(boundsSize: image.size) { _ in image }
    }

    init(model: PhoneModel) {
        self.model = model
        EncoreIntentBridge.setMic = { [weak model] on in model?.setMic(on: on) }
        EncoreIntentBridge.togglePlayback = { [weak model] in model?.togglePlayPause() }
        let commands = MPRemoteCommandCenter.shared()
        commands.playCommand.addTarget { [weak model] _ in
            guard let model, !model.isPlaying else { return .success }
            model.togglePlayPause(); return .success
        }
        commands.pauseCommand.addTarget { [weak model] _ in
            guard let model, model.isPlaying else { return .success }
            model.togglePlayPause(); return .success
        }
        commands.togglePlayPauseCommand.addTarget { [weak model] _ in model?.togglePlayPause(); return .success }
        // No seeking or track skipping from the Lock Screen: the night is planned (skips use the skip sheet).
        commands.nextTrackCommand.isEnabled = false
        commands.previousTrackCommand.isEnabled = false
        commands.changePlaybackPositionCommand.isEnabled = false
        loop = Task { [weak self] in
            // A relaunch leaves the last run's activities on screen: end them all before starting a new one.
            await Self.endAllActivities()
            while !Task.isCancelled {
                await self?.refresh()
                try? await Task.sleep(for: .seconds(1))
            }
        }
    }

    private static func endAllActivities() async {
        for existing in Activity<EncoreActivityAttributes>.activities {
            nonisolated(unsafe) let old = existing // ActivityKit isn't Sendable-annotated yet
            await old.end(nil, dismissalPolicy: .immediate)
        }
    }

    private func refresh() async {
        guard let model else { return }
        updateNowPlayingInfo(model)
        await updateActivity(model)
    }

    private func updateNowPlayingInfo(_ model: PhoneModel) {
        guard let track = model.nowTrack else {
            MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
            return
        }
        var info: [String: Any] = [
            MPMediaItemPropertyTitle: track.title,
            MPMediaItemPropertyArtist: track.artist,
            MPMediaItemPropertyAlbumTitle: model.manifest?.event.name ?? "Encore",
            MPMediaItemPropertyPlaybackDuration: track.duration,
            MPNowPlayingInfoPropertyElapsedPlaybackTime: model.position,
            MPNowPlayingInfoPropertyPlaybackRate: model.isPlaying ? 1.0 : 0.0,
        ]
        if artworkTrackID != track.id {
            artworkTrackID = track.id
            artwork = track.art.flatMap { model.party?.url.appending(path: $0) }.flatMap { UIImage(contentsOfFile: $0.path) }.map(Self.artwork)
        }
        if let artwork { info[MPMediaItemPropertyArtwork] = artwork }
        MPNowPlayingInfoCenter.default().nowPlayingInfo = info
        MPNowPlayingInfoCenter.default().playbackState = model.isPlaying ? .playing : (model.mic.isOn ? .paused : .stopped)
    }

    private func updateActivity(_ model: PhoneModel) async {
        guard ActivityAuthorizationInfo().areActivitiesEnabled else { return }
        let active = model.isPlaying || model.mic.isOn
        guard active, let now = model.nowTrack, let manifest = model.manifest else {
            if activity != nil || !Activity<EncoreActivityAttributes>.activities.isEmpty {
                activity = nil
                lastState = nil
                await Self.endAllActivities()
            }
            return
        }
        let transition = model.upcomingTransition
        // Round the mix time so small clock jitter doesn't cause constant updates.
        let mixAt = Date(timeIntervalSinceNow: (transition?.secondsUntil ?? 0).rounded())
        let state = EncoreActivityAttributes.ContentState(nowTitle: now.title, nextTitle: model.nextTrack?.title ?? "",
                                                          transitionStyle: transition?.style ?? "",
                                                          mixAt: mixAt, micOn: model.mic.isOn, micSince: model.mic.isOn ? model.mic.since : nil,
                                                          setName: model.hasSets ? model.currentSet?.name : nil,
                                                          holdSetName: model.hasSets ? model.holdingForSetID.flatMap { model.setName(for: $0) } : nil)
        if let last = lastState, last.nowTitle == state.nowTitle, last.micOn == state.micOn, last.nextTitle == state.nextTitle,
           last.setName == state.setName, last.holdSetName == state.holdSetName,
           abs(last.mixAt.timeIntervalSince(state.mixAt)) < 3 {
            return
        }
        lastState = state
        if let activity {
            nonisolated(unsafe) let current = activity // ActivityKit isn't Sendable-annotated yet
            await current.update(ActivityContent(state: state, staleDate: nil))
        } else {
            await Self.endAllActivities() // never stack a second one
            activity = try? Activity.request(attributes: EncoreActivityAttributes(partyName: manifest.event.name),
                                             content: ActivityContent(state: state, staleDate: nil))
        }
    }
}
