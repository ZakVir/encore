# Set change renders

Cousin's Party: 3 sets. 44.1 kHz, 16-bit stereo WAV; each file runs about 4 s before the change and 8 s after the new song lands.
Checks: clicks (jump > 0.1), gaps (> 50 ms), peak (> 0.9), loudness jump (>= 2 LU after the set levels).

## 01-dinner-to-dance-echo-out-next-beat.wav

- Change: Dinner → Dance Party, leaving “Saffron Skies” at 15.5 s (Right Now)
- Reason: Moves to Dance Party: a 2-bar echo out on the next beat, landing on Intro.
- Set level: -8 dB → 0 dB (applied -8.0…0.0 dB)
- Checks: max jump 0.000, longest gap 1 ms, peak 0.539, loudness -25.1 → -17.3 dB (expected +8.0), jump 0.2 LU

## 02-dinner-to-cake-filter-sweep-next-bar.wav

- Change: Dinner → Cake Cutting, leaving “Golden Hour Bhangra” at 24.2 s (On the Next Bar)
- Reason: Moves to Cake Cutting: a 2-bar filter sweep on the next bar, landing on Intro.
- Set level: -8 dB → -3 dB (applied -8.0…-3.0 dB)
- Checks: max jump 0.000, longest gap 7 ms, peak 0.382, loudness -24.3 → -20.8 dB (expected +5.0), jump 1.5 LU

## 03-dance-to-dinner-fade-phrase-end.wav

- Change: Dance Party → Dinner, leaving “Chogada Lights” at 35.8 s (At the End of This Phrase)
- Reason: Moves to Dinner: a 4-bar fade at the end of the phrase, landing on Intro.
- Set level: 0 dB → -8 dB (applied -8.0…0.0 dB)
- Checks: max jump 0.001, longest gap 24 ms, peak 0.890, loudness -16.9 → -25.8 dB (expected -8.0), jump 1.0 LU

## 04-dance-to-cake-filter-sweep-next-beat.wav

- Change: Dance Party → Cake Cutting, leaving “Raas Rangeela” at 43.1 s (Right Now)
- Reason: Moves to Cake Cutting: a 2-bar filter sweep on the next beat, landing on Intro.
- Set level: 0 dB → -3 dB (applied -3.0…0.0 dB)
- Checks: max jump 0.001, longest gap 4 ms, peak 0.874, loudness -16.2 → -20.8 dB (expected -3.0), jump 1.5 LU

## 05-cake-to-dinner-fade-next-bar.wav

- Change: Cake Cutting → Dinner, leaving “Saffron Skies” at 15.5 s (On the Next Bar)
- Reason: Moves to Dinner: a 4-bar fade on the next bar, landing on Intro.
- Set level: -3 dB → -8 dB (applied -8.0…-3.0 dB)
- Checks: max jump 0.000, longest gap 27 ms, peak 0.570, loudness -20.0 → -25.8 dB (expected -5.0), jump 0.8 LU

## 06-cake-to-dance-echo-out-phrase-end.wav

- Change: Cake Cutting → Dance Party, leaving “Saffron Skies” at 24.8 s (At the End of This Phrase)
- Reason: Moves to Dance Party: a 2-bar echo out at the end of the phrase, landing on Intro.
- Set level: -3 dB → 0 dB (applied -3.0…0.0 dB)
- Checks: max jump 0.000, longest gap 1 ms, peak 0.573, loudness -20.0 → -17.4 dB (expected +3.0), jump 0.4 LU

## 07-dinner-to-dance-echo-out-next-beat.wav

- Change: Dinner → Dance Party, leaving “Golden Hour Bhangra” at 33.4 s (Right Now)
- Reason: Moves to Dance Party: a 2-bar echo out on the next beat, landing on Intro.
- Set level: -8 dB → 0 dB (applied -8.0…0.0 dB)
- Checks: max jump 0.000, longest gap 5 ms, peak 0.539, loudness -24.2 → -17.3 dB (expected +8.0), jump 1.1 LU

## 08-dinner-to-cake-filter-sweep-next-bar.wav

- Change: Dinner → Cake Cutting, leaving “Saffron Skies” at 43.4 s (On the Next Bar)
- Reason: Moves to Cake Cutting: a 2-bar filter sweep on the next bar, landing on Intro.
- Set level: -8 dB → -3 dB (applied -8.0…-3.0 dB)
- Checks: max jump 0.001, longest gap 27 ms, peak 0.382, loudness -24.8 → -20.8 dB (expected +5.0), jump 1.0 LU

## 09-dance-to-dinner-fade-phrase-end.wav

- Change: Dance Party → Dinner, leaving “Dhol Diaries” at 11.7 s (At the End of This Phrase)
- Reason: Moves to Dinner: a 4-bar fade at the end of the phrase, landing on Intro.
- Set level: 0 dB → -8 dB (applied -8.0…0.0 dB)
- Checks: max jump 0.002, longest gap 14 ms, peak 0.856, loudness -16.5 → -25.8 dB (expected -8.0), jump 1.3 LU

## 10-dance-to-cake-filter-sweep-next-beat.wav

- Change: Dance Party → Cake Cutting, leaving “Chogada Lights” at 26.0 s (Right Now)
- Reason: Moves to Cake Cutting: a 2-bar filter sweep on the next beat, landing on Intro.
- Set level: 0 dB → -3 dB (applied -3.0…0.0 dB)
- Checks: max jump 0.002, longest gap 17 ms, peak 0.857, loudness -16.9 → -20.8 dB (expected -3.0), jump 0.9 LU

## 11-dinner-to-dinner-blend-loop.wav

- Change: Dinner loops: the last song blends back into the first
- Reason: Dinner loops: 9A back to 8A with the same long blend, so nobody notices the repeat.
- Set level: -8 dB → -8 dB (applied -8.0…-8.0 dB)
- Checks: max jump 0.000, longest gap 3 ms, peak 0.476, loudness -24.2 → -25.0 dB (expected +0.0), jump 0.8 LU

## 12-dance-to-cake-echo-out-exit.wav

- Change: Dance Party hands off to Cake Cutting (planned, end: next set → Cake Cutting)
- Reason: Out of the garba into the cake cutting: an echo out, then the song starts clean.
- Set level: 0 dB → -3 dB (applied -3.0…0.0 dB)
- Checks: max jump 0.053, longest gap 1 ms, peak 0.891, loudness -16.3 → -20.3 dB (expected -3.0), jump 0.9 LU
