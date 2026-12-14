# SkyNav for Garmin

A paragliding vario and flight pages for Garmin watches: **Forerunner 255 / 265 / 955 / 965** (all sizes), **fēnix 7 / 7 Pro**,
**epix Pro** and **fēnix 8** (the full list: devices.txt). Made on a Forerunner 265; the others are built but not yet tried.
A separate project from the SkyNav Android and iPhone apps: no shared code, so changes on either side don't affect the other.

## What it does
- **Vario** from the watch's barometer, with beeps (higher and quicker in stronger lift, a low tone in strong sink) and a buzz on the wrist in lift.
- **Pages**, changed on the watch (hold Up → Pages):
  - 5 numbers: two on top, one large in the middle, two at the bottom
  - 3 numbers: one on top, one large, one at the bottom
  - Grid: 2 to 6 numbers
  - Thermal arrow: the way to the thermal's core
  With the climb in the middle, an arrow up or down beside it and the screen tinted green in lift, red in strong sink.
- **Numbers**: vario, 30 s average, thermal average and gain, best climb, netto, altitude, ATO (height above takeoff), GPS altitude, highest, ground speed, glide ratio, track, wind (from circling), flight time, clock, distance from takeoff, XC distance, distance flown, temperature. In the watch's units (Settings → System → Units).
- **Recording**: takeoff is found by itself (5 s faster than 15 km/h), or press Start. Landing is found by itself (30 s slow and level) and asks "Landed?"; saved by itself after 2 minutes. The flight is a Garmin activity and goes to Garmin Connect.

## Buttons
| Button | On the ground | In flight |
|---|---|---|
| Up / Down (or swipe) | pages | pages |
| Start | start the flight now | flight menu: resume, save, discard |
| Back | leave SkyNav | flight menu (a flight isn't lost by mistake) |
| Hold Up | menu: pages, vario sound, buzz in lift, test sound | same |

## Getting it onto the watch
Every push builds the app (GitHub Actions) and puts it on the release **garmin-latest**:
1. Download the file for your watch: `SkyNav-fr265.prg`, `SkyNav-fr265s.prg` (265S), `SkyNav-fenix7pro.prg` … (the names are in devices.txt).
2. Connect the watch to the computer with its USB cable (on Windows it shows up as a drive / device "Forerunner 265").
3. Copy the file into `GARMIN/APPS` on the watch.
4. Unplug. SkyNav is in the watch's list of activities and apps (press Start).

Beeps: the watch's own "Alert Tones" (Settings → System → Sound & Vibe) must be on.

## Building it yourself
Visual Studio Code with the Monkey C extension and the Connect IQ SDK (Forerunner 265 device files from the SDK Manager), then *Monkey C: Build for Device*. The simulator runs it on a picture of the watch.
