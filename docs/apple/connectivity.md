# Apple Connectivity Frameworks — Availability & Architecture Notes

Reference notes from Apple's documentation (fetched via `.md` endpoints on `developer.apple.com/documentation`) for Encore's Mac ↔ iPhone remote control link (Part 0 & C4).

## Framework Availability Matrix

| Framework / API | Availability (Apple Docs) | Can Be Mac ↔ iPhone Link? | Role in Encore |
|---|---|---|---|
| **Network** (`NWListener`, `NWBrowser`, `NWConnection`) | iOS 12.0+, iPadOS 12.0+, Mac Catalyst 13.0+, macOS 10.14+, tvOS 12.0+, visionOS 1.0+, watchOS 6.0+ (`NWBrowser`: iOS 13.0+, macOS 10.15+) | **Yes (Primary)** | Bonjour discovery (`_encore._tcp`), TLS-encrypted framed JSON/WebSocket transport, and resumable `.encore` file sync. |
| **Building a custom peer-to-peer protocol** (Sample) | Xcode 15.0+, iOS 16.0+, tvOS 16.0+, watchOS 9.0+ (uses Network.framework APIs available on macOS 10.15+ / iOS 13.0+) | **Yes (Pattern)** | Reference architecture for Bonjour advertising/browsing, TLS PSK/passcode pairing, and framed messages. |
| **DeviceDiscoveryUI** | iOS 26.0+, iPadOS 26.0+, Mac Catalyst 26.0+, tvOS 16.0+ | **No** (no native macOS) | Not available on native macOS; build a native SwiftUI `List` picker backed by `NWBrowser` on iOS instead. |
| **Wi-Fi Aware** | iOS 26.0+, iPadOS 26.0+ | **No** (iOS/iPadOS only) | Cannot connect to macOS. Useful only for future iPhone-to-iPhone direct links without a router. |
| **AccessorySetupKit** | iOS 18.0+, iPadOS 18.0+, Mac Catalyst | **No** | Designed for third-party hardware accessories (BLE/Wi-Fi accessories), not Mac ↔ iPhone app pairing. |
| **Multipeer Connectivity** (`MCSession`) | iOS 7.0–27.0, iPadOS 7.0–27.0, Mac Catalyst 13.1–27.0, macOS 10.10–27.0, tvOS 10.0–27.0, visionOS 1.0–27.0 | **Technically yes, not recommended** | Older abstraction; less control over TLS, framing, reconnection, and IP fallback than Network.framework. Prefer Network.framework. |
| **Nearby Interaction** | iOS 14.0+, iPadOS 14.0+, Mac Catalyst 14.0+, macOS 11.0+, watchOS 8.0+ | **No** (ranging only, not data transport) | UWB distance/direction only; Macs lack UWB chips for direct iPhone↔Mac ranging. Skip for Encore. |
| **NSUserActivity** (Handoff) | iOS 8.0+, iPadOS 8.0+, Mac Catalyst 13.1+, macOS 10.10+, tvOS 9.0+, visionOS 1.0+, watchOS 2.0+ | **No** (requires iCloud/Handoff, not real-time control) | Optional future enhancement to hand off Now Playing state; not suitable for low-latency party remote control. |
| **Keychain Services** (Security) | iOS 2.0+, iPadOS 2.0+, Mac Catalyst 13.0+, macOS 10.0+, tvOS 9.0+, visionOS 1.0+, watchOS 2.0+ | Supporting | Store the 6-digit pairing key / TLS PSK and paired Mac identity securely on both macOS and iOS. |
| **BackgroundTasks** | iOS 13.0+, iPadOS 13.0+, Mac Catalyst 13.1+, tvOS 13.0+, visionOS 1.0+ | Supporting (iOS only) | Manage background sync tasks sensibly when the iPhone app is backgrounded. |
| **AVAudioSession** | iOS 3.0+, iPadOS 3.0+, Mac Catalyst 13.1+, tvOS 9.0+, visionOS 1.0+, watchOS 2.0+ | Supporting (iOS only) | Keep audio playing in background and route properly in "Play on iPhone" mode. |
| **MPNowPlayingInfoCenter** | iOS 5.0+, iPadOS 5.0+, Mac Catalyst 13.1+, macOS 10.12.2+, tvOS 5.0+, visionOS 1.0+, watchOS 5.0+ | Supporting | Publish Now Playing metadata to Lock Screen / Control Center on both iOS and macOS. |
| **MPRemoteCommandCenter** | iOS 7.1+, iPadOS 7.1+, Mac Catalyst 13.1+, macOS 10.12.2+, tvOS 7.1+, visionOS 1.0+, watchOS 5.0+ | Supporting | Handle Lock Screen / media key play/pause/skip commands on both iOS and macOS. |

### Technical Notes Reviewed
- **TN3179: Understanding local network privacy** — Governs the local network permission prompt, `Info.plist` keys, Bonjour rules, and macOS/iOS differences.
- **TN3111: iOS Wi-Fi API overview** — Confirms that standard local-network app-to-app communication over a shared Wi-Fi router belongs on `Network.framework` + Bonjour rather than hotspot/NEHotspotConfiguration APIs.

---

## Recommendation

Use **Network.framework** (`NWListener` on macOS, `NWBrowser` on iOS, `NWConnection` on both) with **Bonjour (`_encore._tcp`)** and **TLS** (using a 6-digit pairing passcode stored in the Keychain), following Apple's *Building a custom peer-to-peer protocol* sample architecture.

- **Why:** It is the only modern, first-party Apple transport that works natively across both **macOS 26** and **iOS 26**, supports Bonjour discovery *and* direct IP fallback (`NWEndpoint.hostPort`), handles local network privacy cleanly via `waitsForConnectivity`/waiting states, and works over a travel router with zero internet access.
- **Picker UI:** Because `DeviceDiscoveryUI` is unavailable on native macOS (and `Wi-Fi Aware` is iOS/iPadOS only), build a native SwiftUI `List` picker on iOS driven by `NWBrowser.browseResults`.

### Required `Info.plist` Keys

Add both keys to the iOS and macOS targets:

```xml
<key>NSLocalNetworkUsageDescription</key>
<string>Encore finds your Mac on this Wi-Fi so you can control the party from your phone.</string>
<key>NSBonjourServices</key>
<array>
    <string>_encore._tcp</string>
</array>
```

- **Multicast entitlement (`com.apple.developer.networking.multicast`):** **Not required.** Per TN3179, declaring a specific Bonjour service type (`_encore._tcp`) in `NSBonjourServices` does not require the multicast entitlement on iOS, and the multicast entitlement is never required on macOS.

### TN3179 Local Network Privacy Rules

1. **When the prompt appears:** An app starts in the *undetermined* state. The first time it performs a local network operation (such as starting `NWBrowser` or `NWListener` with Bonjour, or connecting to a local IP), the system automatically displays the local network permission alert. The user's Allow/Deny decision is persisted by the system and can be changed later in Settings.
2. **Defer until user intent:** There is no public API to pre-request permission cleanly (FB8711182). Do **not** start `NWBrowser` at app launch—start it only when the user taps **"Connect to Mac"** so the prompt appears in context.
3. **Waiting for user response:** When the system presents the alert, it may initially hold or fail the operation before the user taps Allow. `Network.framework` handles this gracefully by entering `.waiting(...)` and resuming automatically once approved.
4. **Detecting denial:** In `NWBrowser.stateUpdateHandler`, check for `.waiting(.dns(DNSServiceErrorType(kDNSServiceErr_PolicyDenied)))` (`-65570`) to detect that local network access was denied and guide the user to Settings.
5. **Do not assume `en0`:** Never hardcode `en0` as the Wi-Fi interface; let Bonjour / `Network.framework` handle interface selection.

---

## Swift Snippets (Network.framework)

### Advertising on Mac (`NWListener`)

```swift
import Network

func startEncoreListener(parameters: NWParameters, deviceName: String) throws -> NWListener {
    let listener = try NWListener(using: parameters)
    listener.service = NWListener.Service(name: deviceName, type: "_encore._tcp")

    listener.stateUpdateHandler = { state in
        switch state {
        case .ready:
            if let port = listener.port {
                print("Encore listener ready on port \(port)")
            }
        case .failed(let error):
            print("Encore listener failed: \(error)")
        default:
            break
        }
    }

    listener.newConnectionHandler = { connection in
        // Accept and authenticate incoming iPhone remote connection
        connection.start(queue: .main)
    }

    listener.start(queue: .main)
    return listener
}
```

### Browsing on iPhone (`NWBrowser`)

```swift
import Network

func startEncoreBrowser(
    onResultsChanged: @escaping (Set<NWBrowser.Result>) -> Void,
    onPermissionDenied: @escaping () -> Void
) -> NWBrowser {
    let parameters = NWParameters()
    parameters.includePeerToPeer = true

    let browser = NWBrowser(
        for: .bonjour(type: "_encore._tcp", domain: nil),
        using: parameters
    )

    browser.stateUpdateHandler = { state in
        switch state {
        case .waiting(.dns(let error)) where error == DNSServiceErrorType(kDNSServiceErr_PolicyDenied):
            onPermissionDenied()
        case .failed(let error):
            print("Encore browser failed: \(error)")
        default:
            break
        }
    }

    browser.browseResultsChangedHandler = { results, _ in
        onResultsChanged(results)
    }

    browser.start(queue: .main)
    return browser
}
```
