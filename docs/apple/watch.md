# Apple notes for the Encore Watch app (short)

- **WatchConnectivity:** `WCSession.default`, activate on both sides. `sendMessage(_:replyHandler:)` needs the
  counterpart reachable (Watch app in front, iPhone app running or wakeable); `transferUserInfo` queues and delivers
  in order; `updateApplicationContext` keeps only the latest dictionary. Payloads are limited (~64 KB per message).
- **TN3135 (networking on watchOS):** ordinary watchOS apps can't open their own TCP/UDP connections (only audio
  streaming apps and a few cases may); use URLSession or the iPhone. Encore relays through the iPhone.
- **HIG (watchOS):** glanceable, one main action per screen, big tap targets, Digital Crown for continuous values,
  Always On shows a dimmed, simplified state; respect Dynamic Type and Reduce Motion.
- **Liquid Glass:** use system materials (`.glassEffect`, `.buttonStyle(.glass)`), not imitations; keep content
  legible over the glass.
- **Double tap:** `handGestureShortcut(.primaryAction)` on the screen's main button.
- **WidgetKit on watchOS:** accessory families (circular, rectangular, inline, corner) are complications and Smart
  Stack widgets; `TimelineEntryRelevance` raises a widget in the Smart Stack. `ControlWidget` works in Control Center
  and on the Action button (Ultra).
- **Live Activities on Watch:** an iPhone Live Activity appears in the Smart Stack; `.supplementalActivityFamilies([.small])`
  plus `@Environment(\.activityFamily)` gives it a Watch layout.
