# Party Night Guide

Encore plays your entire pre-made mix from start to finish on your Mac. Everything is already planned and rendered, so you only need to think about two live controls during the night: the **Mic button** for announcements and **Emergency Skip** if you need to jump to another song.

## Before guests arrive

Run through the **Party Checklist** in Encore before the room fills up:

- **Power:** Plug your Mac into wall power and keep it plugged in all night. Encore automatically prevents the Mac from sleeping while Stage is open.
- **Wi-Fi:** Turn off regular venue Wi-Fi on your Mac and join only your travel router's main Wi-Fi network (never a Guest network). Join the same network on your iPhone, pause large background syncs, and run **Settings > Computers > Party Network** to confirm both devices see each other.
- **Focus:** Turn on Focus (Do Not Disturb) on the Mac so notification sounds and banners do not interrupt the room or the screen.
- **Backup mix:** Confirm `backup/full_mix.m4a` is exported and ready inside the `.encore` package (or export a copy via **File > Export > Backup Mix**).
- **Sound check:** In **Settings > Audio**, select the venue speakers as your main output, play a few seconds of a track, and test the Mic button once to confirm the fade sounds clean.
- **Volume:** Set the Mac output and venue mixer to a comfortable starting level with headroom for the dance floor later in the night.

## Starting the night

Open your party from the Library and click **Open Stage**. You can switch between **Mix**, **Lyrics**, and **Queue** in the toolbar, or enter Full Screen. Press **Space** (or click Play) to start the mix. Once playing, Encore moves through every block, transition, and scheduled moment automatically.

## Using the Mic button

Whenever someone needs to make an announcement, press the **Mic button** once. Encore fades the music out smoothly over **1.5 seconds** and pauses playback at that exact spot. Encore does not record or route the venue microphone—just speak on the house mic.

Press the button again when the announcement is finished. The music resumes from the exact same spot and fades back in smoothly over **2 seconds**. If you paused mid-transition, the transition finishes cleanly as planned.

You can trigger the Mic button from anywhere:

- **On the Mac:** Click the **Mic** button in the transport bar, press the **M** key, use **Playback > Mic On/Off**, or click the menu bar mini player.
- **On the iPhone:** Tap the **Mic** button on Now Playing, the mini player, the **Lock Screen** Live Activity, the Dynamic Island, or Control Center.

While the mic is active, the button turns red and reads **Resume Music**, a calm timer shows how long the music has been paused, and all upcoming times shift forward automatically.

## Hold points and moments

Special dances and ceremonies play automatically when the mix reaches them—the outgoing song clears out as planned, and the performance edit plays exactly as cut with nothing mixed into it.

If a moment has a **hold point** before it, Encore fades the music out and pauses by itself when it reaches that spot. The Mic button changes to read **Start <moment>** (for example, **Start Couple Dance**). When everyone is in place, press it once on the Mac or iPhone to begin the moment. When the moment ends, the mix continues in the planned order.

## Emergency skip

If you need to jump to any song from any point in the night, tap a song in the Queue and choose **Skip Here**, or press **Command-Right Arrow** (or the Skip button) to search every song in the mix.

A confirmation sheet shows the transition technique Encore will build live and lets you choose the timing:

- **Right Now:** Transitions on the next beat.
- **Next Bar:** Transitions on the next downbeat (default).
- **End of Phrase:** Transitions at the end of the current musical phrase for the smoothest hand-off.

After you confirm, a countdown appears. You can cancel the skip at any time before it starts by pressing **Esc** (or tapping **Cancel**). After the skip lands, the mix continues in the planned order from that song.

## If something goes wrong

- **Your iPhone disconnects:** The Mac is the source of truth and plays locally from disk, so the music keeps playing without interruption. The Mac's **Mic** (`M`) and **Skip** (`Command-Right Arrow`) controls keep working normally, and the iPhone reconnects automatically when the network returns.
- **The audio engine fails:** Encore automatically falls back to playing `backup/full_mix.m4a` so the room never goes silent.
- **Manual backup mix:** If you ever want to switch to the continuous backup mix yourself, press **Option-Command-B** (or choose **Playback > Play Backup Mix**).

## After the party

Press **Space** to stop playback, turn down the venue mixer before unplugging the Mac, and turn Focus off when you are ready. Your `.encore` file remains untouched in `~/Music/Encore/Mixes/`.
