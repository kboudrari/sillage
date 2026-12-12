# Sillage

Play Spotify on a Bluetooth speaker while a browser video plays through your Mac speakers. Sillage lets you choose a separate output for each app and remembers your choices when devices reconnect.

[Website and interactive demo](https://kboudrari.github.io/sillage/) · [Download for Apple Silicon](https://github.com/kboudrari/sillage/releases/latest)

## Install

Download the ZIP for an Apple Silicon Mac running macOS 14.2 or later. Unzip it and move Sillage to Applications. The distributed app uses a local signature and has not been notarized by Apple. You can also build the app from source.

## Route two apps

1. Connect your Bluetooth speaker to the Mac. If Spotify Connect is streaming to another device, choose this computer in Spotify.
2. Start a track in the Spotify desktop app and a video in your browser.
3. Open Sillage. Select the Bluetooth speaker beside Spotify and the Mac speakers beside the browser. Grant system audio recording access when macOS asks. Audio is forwarded in memory.
4. Pause each source in turn to check the two outputs.

Drag the slider beside an app to set its volume from 0% (muted) to 100% (original level). Each app remembers its own level, including when it follows the system output. Select **System output** and 100% to release one app’s route. Closing the window keeps routes running. Click the Dock icon to reopen it, or press **⌘Q** to release all routes. When a device disconnects, an app at full volume resumes its original output. An app with a reduced volume follows the current system output at its saved level. Sillage reapplies the saved route when the device returns.

## Mixer and editions

Open the menu bar mixer for a quick volume or output change. Open the full mixer to see signal paths for playing apps and select a connected output in the sidebar to filter its apps. Click a speaker beside an app to mute it and click again to restore its previous level.

Free includes per-app routing, volume, mute, the quick mixer and the signal map. Pro adds named mixes. Choose **Save mix**, enter a name, then click the saved mix in the sidebar to recall its app outputs and volume levels. Apps outside that snapshot return to the defaults. A remembered app can pick up its mix settings when it next starts. The Pro store is coming soon. The planned launch offer is US$4.95 paid once for lifetime access, with a planned regular price of US$10.

## Troubleshooting

- Start playback to make an app’s audio process visible. **Show all apps** lets you pick an output before playback starts.
- Browser tabs that share an audio process share one output. A browser may expose a separate audio service. If Sillage cannot associate it with its parent app, look for the service that shows **Playing**.
- For a silent route, choose **System output**, then check Sillage’s system audio recording permission in System Settings under Privacy & Security. Reopen Sillage and reselect the device. Protected content can restrict capture.

## Build from source

Use Swift 5.10 or later and a macOS 14.2 or newer SDK.

```sh
./build.sh
```

This repository builds Sillage Free.

The build script creates a locally signed app bundle at `build/Sillage.app` for the build machine’s architecture. Open `Package.swift` in Xcode to edit the project. Use the bundled app when testing audio capture so macOS can display its permission message.

## Audio engine

The SwiftUI interface lists Core Audio clients and available outputs. Each route uses a private stereo process tap with `mutedWhenTapped` and a private aggregate device for capture. A HAL output unit plays the samples on the selected device. A source already using the chosen output can keep playing directly.

Each route has a ring buffer between its capture and playback clocks. Playback adjusts for different sample rates and mixes stereo down for mono devices. Preferences store app and device associations. [Apple’s Core Audio tap documentation](https://developer.apple.com/documentation/coreaudio/capturing-system-audio-with-core-audio-taps)

## Test the audio pipeline

```sh
mkdir -p build
clang++ -std=c++17 -fsanitize=undefined Tests/AudioBridgeTests/StereoPipeTests.cpp -o build/test-audio
./build/test-audio
```

The synthetic test covers route isolation, stereo and mono output, resampling, pitch, underrun, overrun and buffer wraparound. The two-app procedure above checks playback with physical devices.
