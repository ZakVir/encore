# Motion

URL: https://developer.apple.com/design/human-interface-guidelines/motion

## Rules & Key Guidance

- **Rely on system components for automatic, adaptive motion.** System components automatically adjust motion for accessibility settings and input methods—for example, Liquid Glass responds with greater tactile emphasis to direct touch and a more subdued effect to trackpad input.
- **Add custom motion purposefully without overshadowing the experience.** Avoid gratuitous or excessive animation that distracts users or causes discomfort.
- **Make motion optional.** Never rely solely on motion to communicate important information; supplement visual feedback with alternatives such as haptics and audio.
- **Keep feedback motion realistic and aligned with gestures.** Animations should match user expectations (e.g., a view revealed by sliding down from the top should not dismiss by sliding to the side).
- **Aim for brevity and precision in feedback animations.** Short, precise animations feel lightweight and unobtrusive while communicating effectively without delaying the user.
- **Avoid animating frequent UI interactions.** System elements already have subtle animations; custom frequent-use controls should not force users to watch repeated unnecessary motion.
- **Let people cancel motion.** Never force users to wait for an animation to finish before interacting, especially for animations they encounter repeatedly.
- **Use animated SF Symbols where appropriate** (SF Symbols 5+) to provide compact, expressive feedback.

## SwiftUI APIs

- Design guidance page; no SwiftUI signatures on page. (Links to the SwiftUI tutorial *Animating views and transitions*.)
