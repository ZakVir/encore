# Playing audio

URL: https://developer.apple.com/design/human-interface-guidelines/playing-audio

## Rules & Key Guidance

- **Respect silent mode, volume, and headphone behavior.** In silent mode, play only user-initiated audio (media playback, alarms, audio/video messages) and silence nonessential SFX; always let system volume govern final output (adjust relative mix levels internally, never overall volume); reroute seamlessly when headphones connect and pause immediately when disconnected.
- **Permit audio rerouting and use the system volume view.** Allow users to route audio to speakers, Bluetooth, or AirPlay devices via the system volume view (`MPVolumeView`), which provides both volume and route controls.
- **Choose the right `AVAudioSession` category:**
  - `Solo ambient`: nonessential sound that silences other audio, obeys Silent switch, no background.
  - `Ambient`: nonessential sound that mixes with other audio, obeys Silent switch, no background.
  - `Playback`: essential audio (e.g., music/media), ignores Silent switch, can mix and play in background.
  - `Record` / `Play and record`: ignores Silent switch, supports background recording/playback.
- **Respond to external audio controls only when appropriate, and never repurpose them.** Only handle Control Center or headphone controls when actively playing audio, in a clear audio context, or connected via Bluetooth/AirPlay; never redefine standard control meanings or halt another app's audio unexpectedly.
- **Notify other apps when temporary audio ends.** Flag your audio session (`notifyOthersOnDeactivation`) so interrupted apps know they can resume.
- **Handle audio-session interruptions properly.** Inspect interruption options (`shouldResume`) to distinguish resumable interruptions (e.g., phone calls) from nonresumable ones (e.g., user starting another playlist), and avoid silently unmuting microphones after interruptions.
- **Never rely on sound alone to convey important information.** Always pair audio cues with visual or haptic alternatives for accessibility.
- **macOS:** Notification sounds mix with other audio by default.

## SwiftUI APIs

- Design guidance page; no SwiftUI signatures on page. (References `AVAudioSession`, `MPVolumeView`, `AVFoundation`, `AudioToolbox`, and `MusicKit`.)
