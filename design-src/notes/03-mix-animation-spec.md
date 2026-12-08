# Signature mix animation — spec

Everything is driven by the audio engine's beat/bar clock, not by wall-clock timers.

## Now Playing (frames iNowPlaying → iNP2 → iNP3 → iNP4)
0. **Before:** one quiet line under the scrubber reads "Next: <song> · <style> in 0:42".
1. **Step back (1 bar before the mix):** the current cover springs smaller and up to the top-left (~0.6 s) while the next cover glides in from the right edge, lower down. The two settle **diagonally**.
2. **Transition card:** a glass card fades in, in the open top-right corner, showing the style name with a waveform symbol, the time left, and **one segment per bar**. Finished bars fill in, and the current bar pulses on the beat. A footnote says what's happening ("Saffron Skies fades out").
3. **Title hand-off:** the title area cross-fades to the incoming song with "mixing from <old song>". The scrubber switches to the new track.
4. **Settle (last bar):** the old cover fades, the new cover grows to full size in the centre (`matchedGeometryEffect`), the card dissolves, and the mesh-gradient background cross-fades to the new colours over 1.5 s.

## Mini player (frames iT1 → iT4)
1. The subtitle becomes "Up Next in 0:42".
2. About 15 s out, the accessory unfolds upward (glass morph) to show the next song and its style.
3. During the mix, both covers sit diagonally beside the same bar segments and time left.
4. It folds back to a normal mini player with the new song.

## Mac Stage — Mix view
The transition card sits between the Now Playing and Up Next covers, with a countdown ring, the style, a crossfade curve, and key/tempo match. The queue sidebar shows a "Mixing in" tag.

## Implementation
- `MixTransitionView`: `KeyframeAnimator` for the covers, and `TimelineView(.animation)` reading the engine's bar position for the segments.
- SwiftUI Previews scrub through every phase.
- Reduce Motion: a simple cross-fade of covers and text.

## Mic button (frames iMic, iMicMini, iLock, MacMic)
- Tap (Mac or iPhone, key M on Mac): music fades out over 1.5 s (equal-power), then pauses at that sample. Both apps switch together.
- Mic on: the cover dims, a glass banner reads "Mic on · music paused · 0:24", and the transport becomes one red capsule "Resume Music". The mini player's Mic button turns red. Transition animations and countdowns freeze.
- Tap again on either device: resumes from the same spot and fades in over 2 s; the banner dissolves.
- Hold point (frame iHold): same state reached automatically at a planned spot; the button reads "Start <moment>".

## Emergency skip (frames iSkip, MacSkip)
- Tap a song in the queue (or the Skip button / ⌘→) → sheet: target song, timing (next bar · right now · end of phrase) with the auto-picked technique, Cancel / Skip.
- After Skip, the normal transition card appears with its bar segments and countdown, so the skip looks exactly like a planned mix. Skipped songs grey out in the queue.
