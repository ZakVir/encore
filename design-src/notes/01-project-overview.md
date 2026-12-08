# Encore — project overview

**Goal:** make an AI DJ that mixes a party as well as a $500–1,000/hour professional DJ, using free tools plus a Claude Max subscription, and deliver it in beautiful native Apple apps.

## The three parts
1. **AI DJing (Prompt 2):** Claude Code analyses a folder of songs, recommends clean songs to add, plans the night (blocks, energy arc, special dances, hold points), designs and renders every transition, checks its own work, and compiles everything into ONE `.encore` file.
2. **Encore for Mac (Prompt 1, Part B):** a SwiftUI + Liquid Glass app. It auto-imports `.encore` files, plays them like a pro DJ (Stage), lets you edit every transition (Studio), and runs moments (dances) exactly as cut.
3. **Encore for iPhone (Prompt 1, Part C):** a companion app built the way Apple builds Music. It acts as a remote for the Mac or plays on its own, and features the signature diagonal mix animation.

## Workflow
1. Run **Prompt 1** once (Claude Code, Opus 5.5, medium effort). It builds both apps, the `.encore` format, EncoreKit and the `encore` CLI, and writes `HANDOFF_PROMPT.md`.
2. Bring `HANDOFF_PROMPT.md` back to Claude so Prompt 2 can be aligned to the final format.
3. For each party, fill in the brief (in the app or in Prompt 2) and run **Prompt 2** on the Mac mini. It stops once with a shopping list of clean songs. Get them, then continue.
4. The finished `Party Name.encore` lands in `~/Music/Encore/Mixes/` and appears in the app automatically.
5. Party night: open Stage on the Mac (or use the iPhone as a remote). The night is fully pre-made: no vibe buttons or crowd reactions. The only live controls are the **Mic button** (one tap on Mac or iPhone fades the music out for an announcement; tap again to fade back in from the same spot) and **Emergency Skip** (jump to any song from any point with a live, beat-matched transition). There's a backup mix if anything fails.

## Machines
- **M4 Mac mini:** heavy work (stems, Whisper, renders) and party playback.
- **MacBook Air M2:** editing in Studio (re-renders only what changed).
- **iPhone:** remote, or standalone playback.

## Key decisions (in order)
- Pre-rendered, checked transitions beat live auto-mixing for quality. Live control is limited to the Mic button and Emergency Skip, both built so they still sound professional.
- Use free/open tools only (beat_this, madmom, Essentia, Demucs, Whisper, Rubber Band, pedalboard, pyloudnorm). No YouTube downloading or DRM streaming.
- Clean rule: songs the user adds are always kept, even if explicit. Anything the AI adds must be clean.
- Autodeck (Reddit) was studied as inspiration. Timeline DJ Mix, GlideMix, DJ.Studio and REAPER were evaluated for editing, and a native app with its own format won.
- The format was named `.encore` (the app is Encore), not anything Claude-branded.
- Design follows Apple's "Adopting Liquid Glass" guidance. The iPhone app copies the structure of Apple's Music app as closely as possible.

## Party network
AJ brings his own travel router (GL.iNet Beryl AX). The Mac and iPhone both join its main Wi-Fi (not Guest), with the router in router or repeater mode and no Ethernet. Encore needs no internet. If the devices can't see each other, the app's network check explains how to turn off isolation or switch to router mode; "Connect by IP" is the fallback.
