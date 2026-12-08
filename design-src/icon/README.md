# Encore app icon — Liquid Glass

**Concept:** two album covers overlapping on a diagonal, the same move as Encore's Now Playing mix animation, with a record floating on the front cover. It's built the way Apple's icon kit recommends: a simple gradient background, plus a few large, filled, overlapping shapes, each its own Liquid Glass group. There's no text, no thin lines and no baked-in effects.

## Files
- **`AppIcon.icon/`** — the real Icon Composer file. Drag it straight into Xcode.
  - `icon.json` — background gradient (with a dark version) and **3 glass groups**, front to back:
    1. **Record** (pink): glass, specular highlights, a colored shadow, slight translucency. It floats on top.
    2. **Front Cover** (white): glass, specular highlights, neutral shadow, 25% translucency, so light passes through it.
    3. **Back Cover** (white at 75%; pink in dark mode): frosted glass (blur material 0.5), 50% translucency. The overlap with the front cover refracts.
  - `Assets/1-BackCover.svg`, `2-FrontCover.svg`, `3-Record.svg` — 1024×1024 full-canvas vector layers, unmasked and with no effects baked in.
  - The system makes the Clear and Tinted looks from these layers automatically. Dark has its own background and back-cover colors.
- **`render-with-ictool.sh`** — run it on your Mac to render **Apple's exact Liquid Glass** in all six looks for iOS and macOS, into `renders/`. It uses `ictool`, which ships inside Icon Composer.
- **`preview/`** — `sheet.png` (appearances, size ladder, Home Screen) and `glass-*.png`. These are a close imitation made in a browser; the ictool renders are the real thing.
- **`AppIcon-1024-marketing.png`** — flat, square, no transparency (for App Store Connect or marketing if ever needed).

## Use it
1. On your Mac, run `./render-with-ictool.sh` and look at `renders/`. Or double-click `AppIcon.icon` to open it in Icon Composer and preview it there.
2. Tweak it in Icon Composer if you like: translucency, blur, shadow and specular are per group in the inspector.
3. In Xcode, drag `AppIcon.icon` into the project (target membership on for both the Mac and iPhone apps), remove any old AppIcon from the asset catalog, and set the target's App Icon name to `AppIcon`.

> `icon.json` was written by hand to match Icon Composer's format, following an open-source `.icon` tool (icon-composer-mcp, MIT). The first time you open it, check in Icon Composer that the group order (Record at the front) and the glass settings look right. Icon Composer can fix anything with a click and save.
