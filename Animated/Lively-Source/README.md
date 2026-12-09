# S7R-d Lively wallpaper: source

These are the editable files of `S7Rd-Lively.zip` (Lively Wallpaper, 3D animated: rotating bolt, orbit rings, particles, neon grid, live clock, CPU/RAM/NET/battery HUD and an audio-reactive equalizer). 100% offline.

The zip also contains `three.min.js` (Three.js r147, MIT), `portrait-ghost.png`, `thumbnail.jpg` and `preview.gif`. Those are kept out of this repository; copy them from your pack next to these files and zip the folder to rebuild.

**Install:** open Lively Wallpaper and drag `S7Rd-Lively.zip` onto its window, or use *Add wallpaper > Browse*.

**Fixes in this version**
- The RAM and NET bars now show Lively's real system data. Before, browser fallbacks overwrote it: RAM showed the tab's memory, and NET showed a link type such as "4G".
- The equalizer bars fall back down when the music stops instead of freezing.
- The equalizer canvas is no longer reallocated on every frame.
- Desktops with no battery no longer show "BAT 100%+".
- When the HUD is turned off, it does no work in the background.
- The two missing phone-app files are no longer requested, so there are no console errors.
