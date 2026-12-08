# Party Night Network Guide

Encore connects your iPhone remote to your Mac over Wi-Fi so you can trigger the **Mic button**, run **Emergency Skips**, and watch transitions in sync from anywhere in the room.

No internet connection is required. A small travel router (such as a GL.iNet Beryl AX) gives your Mac and iPhone their own reliable Wi-Fi network, completely independent of the venue's Wi-Fi rules.

---

## Quick Setup Checklist

1. **Join the router's main Wi-Fi on both devices.**
   - Connect both your Mac and your iPhone to the router's **main** Wi-Fi network.
   - **Never use a Guest network.** Guest Wi-Fi networks almost always block devices from talking to each other.
2. **Router mode vs. Repeater mode.**
   - **Router mode (recommended):** The travel router creates its own private Wi-Fi network with no internet needed. This is the most reliable setup for party night.
   - **Repeater mode:** The travel router shares the venue's Wi-Fi/internet. Encore works in repeater mode too, **as long as client/AP isolation is turned off** (see below).
   - Encore does not depend on any specific router brand, IP range, or internet access.
3. **Check the Mac's power & background settings.**
   - Encore automatically prevents your Mac from sleeping while in **Stage** mode, and you should keep the Mac plugged into power.
   - Pause large background syncs (iCloud Photos, Backups, Downloads) so the local Wi-Fi stays quiet and responsive.
4. **Run the Party Network Check.**
   - Open **Settings › Computers** (or pair from the **Mac** tab on iPhone) to run the built-in **Party Network** check. It verifies both devices are on the same Wi-Fi subnet, measures round-trip latency, and warns you if either device is on a different or Guest network.

---

## Troubleshooting: "Devices Can't See Each Other"

### Client / AP Isolation
If both your Mac and iPhone are on the same Wi-Fi network but can't find each other, your router is likely blocking device-to-device traffic:

> **Your router is keeping devices apart (client/AP isolation). Turn off isolation in its settings, or switch it to router mode.**

- **Why this happens:** Some travel routers turn **AP Isolation** / **Client Isolation** on automatically when running in **Repeater mode** or on a **Guest** SSID.
- **How to fix it:**
  1. Open your travel router's admin page in a browser.
  2. Look for **AP Isolation**, **Client Isolation**, or **Wireless Isolation** under Wi-Fi settings and turn it **Off**.
  3. Or switch the router from **Repeater mode** to **Router mode**.

---

## Faster Reconnection & Fallbacks

Encore remembers your paired Mac so reconnecting is instant. When connecting, the iPhone tries three methods in order:

1. **Bonjour discovery (automatic):** Finds your Mac on the local Wi-Fi automatically.
2. **Last known address (automatic):** If Bonjour is slow or blocked, Encore tries the paired Mac's last saved IP address.
3. **Connect by IP (manual fallback):** In the iPhone app's **Mac** tab, tap **Connect by IP** (pre-filled with your Mac's last known address) and enter the Mac's local IP address shown in Encore on the Mac.

> **Tip (optional):** In your travel router's DHCP settings, you can assign a **Reserved IP** (static DHCP lease) to your Mac. It's not required, but it guarantees your Mac always gets the same IP address for instant fallback reconnection.

---

## If the Network Fails Mid-Party

**The music never stops.**

- Your **Mac is the source of truth** and plays the entire mix locally from disk.
- If the Wi-Fi drops or the router loses power, the Mac keeps playing without interruption, and the **Mic button** (`M`) and **Emergency Skip** (`⌘→`) continue working directly on the Mac.
- Your iPhone will display **Reconnecting…** and automatically reconnect as soon as the network comes back.
