# RetroHU — No Map Edition

RetroHU is a landscape automotive dashboard built with Flutter. On Android,
the Bluetooth page connects to an already-paired classic Bluetooth OBD-II
adapter and reads engine RPM and vehicle speed. The media panel can play MP3
files from a folder the user explicitly selects.

## Dashboard UI

- Live digital clock and date.
- Speedometer and tachometer populated from OBD-II Bluetooth readings.
- Dashboard background image from `lib/asset/banner.png`.
- Local MP3 player with playlist, metadata, artwork, playback, shuffle, repeat,
  and a live 16-band FFT spectrum display.
- Bluetooth connection status.
- Vehicle telemetry panel for location, altitude, coolant, voltage, throttle,
  weather, ACC, GPS, and OBD-II status.
- Bluetooth pairing shortcut and paired-device connection controls.
- Solid cards with transparent speedometer and tachometer backgrounds.
- Deep navy and electric-blue palette matched to the dashboard banner.

RPM and speed remain `--` until an OBD-II adapter supplies readings. Location,
altitude, coolant, voltage, throttle, weather, GPS, and ACC values remain
placeholders until their respective data sources are connected. Bluetooth
OBD-II currently requires Android and a paired classic Bluetooth adapter. If
Bluetooth is off at startup,
RetroHU asks Android to enable it; the user must approve the system prompt.
To use local music, choose the folder containing MP3 files in the media panel.
Android grants RetroHU
persistent read access only to that folder and its subfolders; no broad storage
or notification-access permission is requested. Choose a track from the
playlist or use the playback controls. Playback does not start automatically
when a folder is selected. The spectrum uses Android's visualizer on the
player's audio output. Android requires microphone permission for this API;
RetroHU analyzes only its own player output and does not record or save
microphone audio.

## Run and validate

```shell
flutter run
flutter analyze
flutter test
```
# laucher-headunit
