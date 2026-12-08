# How to make the AI DJ sound like a $500–1,000/hour pro (research summary)

## What separates a pro from an auto-mix
1. **Crowd reading and selection.** This is the biggest gap. Encore's answer: plan one perfect, pre-made order from the brief (no live crowd reactions), with an Emergency Skip for real emergencies and the Mic button for announcements.
2. **Phrasing:** transitions start and end on 8/16/32-bar boundaries (at 128 BPM, 16 bars = 30 s). Hip-hop and pop use short intros and cuts on the downbeat; house uses 16–32-bar blends with a bass swap at bar 17.
3. **Harmonic mixing and an energy arc:** Camelot-compatible keys in long blends; build in waves with resets, and never peak too early.
4. **Genre switches across BPM gaps:** cuts, backspins, echo-outs, wash-outs, half/double-time, or bridge edits. Stretching beyond about ±6–8% sounds bad.
5. **Edits:** pros play DJ-pool Intro/Clean/Quick-Hitter edits, not album versions.
6. **MC, requests and cultural moments:** for example, the bhangra block when the aunties arrive, and a slow song before the cake.
7. **Sound engineering:** gain staging, a limiter, a subwoofer, and never any dead air.

## Key findings
- **Cue placement drives most of the perceived transition quality.** DJustify (arXiv, Oct 2026) used a reason → propose → verify → repair loop. Swapping in a baseline's cue points dropped its score from 5.6 to 4.8. Copy that loop: Claude proposes, Python checkers verify the rendered audio, and Claude repairs.
- **Beats:** beat_this (ISMIR 2024) with madmom DBN post-processing, then spot-check the downbeats, because an off-by-one downbeat ruins every phrase-aligned transition.
- **Structure:** allin1 (intro/verse/chorus/outro + beats); use all-in-one-infer if madmom won't build.
- **Stems:** Demucs htdemucs is good for dropping a vocal or a short acapella, but whole mashups show artifacts on dense Bollywood productions.
- **Loudness:** normalise every track first. Final ≈ −9 to −8 LUFS, true peak −1 dBTP.
- **Tools surveyed:** djay Pro (best off-the-shelf automix), Mixxx (open source, Auto DJ, a community MCP), Autodeck (Claude-native but beta, YouTube-sourced, beat-matches only within 5%), rekordbox/Serato (basic automix), Ableton + AbletonMCP (big build), Strudel "DJ Claude" (a novelty).

## Special dances (moments)
- **Choreographed performances** need the exact edit with nothing mixed into it, a pre-roll, and a cue sheet. A person who knows the routine normally instructs the DJ, so the cue sheet does that job.
- **Garba / dandiya raas:** the DJ starts at a moderate tempo and accelerates through the evening; standard garba runs about 110–140 BPM, rising in the climactic rounds.
- **Bhangra circle:** dhol-heavy, high energy. **Line dances:** clean versions, never cut mid-routine.

## Practical
- Music sourcing: buy the songs or use DJ pools (BPM Supreme, DJcity, zipDJ, Digital DJ Pool, Beatport, plus Desi pools and packs). Spotify/Apple Music audio is DRM-protected, and YouTube downloading is against its terms.
- PA: two powered tops plus a subwoofer for about 100 guests (rent locally), with balanced cables, a mic for the MC, and a backup mix on a phone.
- Chicago Desi DJ pricing context: about $600–1,500 for a 4–6 hour party, and $3,000–4,500+ for a wedding with full production.
