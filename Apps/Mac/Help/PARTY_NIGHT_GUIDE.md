# Party Night Guide

Encore plays your whole pre-made mix from start to finish on your Mac. Everything is already planned and rendered, so during the night you only need two live controls: **Mic** for announcements and **Skip To** if you need to jump to another song.

## Before guests arrive

Open **Tonight** (⌘1) and run through the **Party Checklist**:

- **Power:** Keep your Mac plugged in all night. Encore stops the Mac from sleeping while it plays.
- **Wi-Fi:** Join your travel router's main network (not a Guest network) on both the Mac and the iPhone, and pause big background syncs.
- **Focus:** Turn on Focus (Do Not Disturb) so notifications stay quiet.
- **Backup mix:** Make sure `backup/full_mix.m4a` exists. Choose **File › Export › Backup Mix** or **File › Re-render Changes** if it does not.
- **Sound check:** In **Settings › Audio**, pick the venue speakers, play a few seconds, and try Mic once.
- **Volume:** Start the Mac and the venue mixer at a comfortable level with room to grow.

## Starting the night

Pick your party on **Tonight** and press **Play** (or **Space**). Open **Now Playing** (⌘2) to see the song, lyrics and queue, and **Studio** (⌘3) to review or change transitions. Encore moves through every block, transition and moment on its own.

## Using Mic

For an announcement, press **Mic** (or the **M** key). Music fades out over 1.5 seconds and pauses on the spot. Encore does not record or route the venue microphone, so speak on the house mic.

Press **Resume Music** when you finish. The music picks up where it stopped and fades in over 2 seconds. While Mic is on, the button turns red, a timer shows the pause, and upcoming times move later.

You can use Mic from the Now Playing screen, **Playback › Mic On**, the menu bar player, or the iPhone (Now Playing, the Lock Screen, the Dynamic Island, Control Center).

## Volume

The volume slider is at the top right of **Tonight** and **Now Playing** (in a smaller window, click the speaker to open it). **⌘↑** and **⌘↓** change it in 5% steps. The iPhone slider and the Watch's Crown move the same volume.

It turns orange whenever it isn't at 100% (a crossed-out speaker at 0%). Encore reopens at the last level you set, even after a crash. It is separate from the Mac's own volume keys, and it never changes your mix or exports.

## Moments

Special dances and ceremonies play when the mix reaches them. If a moment has a hold point, the music fades out and waits. The button reads **Start** followed by the moment's name. Press it when everyone is ready, and the mix continues afterward.

## Skip To

To jump to any song, press **⌘→**, use **Skip To…** in the menu bar player, or choose **Playback › Skip To…**. Pick a song, choose the timing, and confirm:

- **Right Now:** on the next beat.
- **Next Bar:** on the next downbeat (the default).
- **End of Phrase:** at the end of the current phrase, the smoothest hand-off.

A countdown appears. Press **Esc** to cancel before it starts. After the skip, the mix continues in order from that song.

## If something goes wrong

- **iPhone disconnects:** The Mac plays from its own disk, so the music keeps going. Mic (**M**) and Skip To (**⌘→**) still work, and the iPhone reconnects when the network returns.
- **The audio engine fails:** Encore falls back to `backup/full_mix.m4a`.
- **Switch to the backup yourself:** Choose **Playback › Play Backup Mix** (⌥⌘B).

## After the party

Press **Space** to stop, turn down the venue mixer before unplugging, and turn Focus off. Your `.encore` file stays in `~/Music/Encore/Mixes/`.

## Apple Watch

Encore on your Watch is a remote for the iPhone (which passes everything on to the Mac). Keep the iPhone nearby with
Encore open.

- **Now Playing:** Mic, Play/Pause and Skip. Turn the Crown for volume. Double tap = Mic.
- **Mic on:** a big red **Resume Music** (or double tap).
- **Hold point:** **Start <moment>** (or double tap) when you've finished talking.
- **Sets** (layers icon): tap a set, pick Next bar / End of phrase / Now, then **Go to <set>**. Cancel while it counts down.
- **Up Next** (··· or Skip): swipe a song for **Skip Here**.
- **Complications and Smart Stack:** the next mix, the next moment, and a Mic button. Add the **Encore Mic** control
  to Control Center or the Action button.
- If it says **Open Encore on your iPhone**, open the app on the iPhone and tap Try Again.
