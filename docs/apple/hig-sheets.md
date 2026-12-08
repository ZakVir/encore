# Sheets

URL: https://developer.apple.com/design/human-interface-guidelines/sheets

## Rules & Key Guidance
- A sheet supports a scoped task closely related to the current context (e.g., supplying info to complete an action). On macOS, tvOS, visionOS, and watchOS, sheets are always **modal**; on iOS and iPadOS, they can be **modal or nonmodal**.
- **Avoid sheets for complex/prolonged flows**: On iOS/iPadOS, use a full-screen modal for media or multistep editing; on macOS, prefer a separate window or full-screen mode.
- **One sheet at a time**: Never stack sheets from the main interface—closing a sheet should return users to the parent view. Close the first sheet before opening a second.
- **Nonmodal alternatives**: For supplementary controls that affect the parent view while it remains interactive, use a **panel** on macOS, a **nonmodal sheet** on iOS/iPadOS, or a **split view** on visionOS.
- **Button pairing & placement**: Always pair a **Done** button with **Cancel** (to dismiss without saving) or **Back** (in multi-step flows), and never show Cancel, Done, and Back together. On iOS/iPadOS, place Cancel/Back on the leading edge and Done on the trailing edge of the top toolbar.
- **iOS/iPadOS detents & grabber**: Support `medium` detent on iPhone for progressive disclosure (or `large` only when full height is needed). Show a grabber on resizable sheets (also needed for VoiceOver), support vertical swipe-to-dismiss (confirm unsaved changes with an action sheet), and prefer page or form sheet styles on iPadOS.
- **macOS cardlike sheets**: macOS sheets appear as rounded cards floating over a dimmed parent window. Use a reasonable default size (and support resizing when helpful).
- **macOS multi-window independence**: Let users interact with other app windows without first dismissing a sheet on one window. Use a panel instead of a sheet when users repeatedly enter input and observe results (e.g., Find & Replace).

## SwiftUI APIs
- `View.sheet(item:onDismiss:content:)`
