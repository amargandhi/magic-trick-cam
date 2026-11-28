# Magic Trick Cam

A camera for one-person magic tricks. Place virtual objects in your real room, swap the whole background behind you, choose which wrist gesture switches each one on or off, prop the phone up, press record and perform. An Apple Watch on your wrist is the remote.

**Status (28 Nov 2026):** built in one day at a hackathon and still in progress. Nothing here has run on a real iPhone or Apple Watch yet; see "What is and isn't tested" below.

## How it works

1. **Set the stage.** Aim at a surface, pick an object, press Place. ARKit pins it to that spot in the room (LiDAR makes this instant and lets real things pass in front of it). Add a virtual background and it fills the frame behind you, like a video-call background, using ARKit people occlusion.
2. **Set the cues.** For each item choose a trigger: Raise wrist, Turn wrist or Tap Watch. Or link it to another item so it follows a moment later.
3. **Perform.** Press Perform, wait for the countdown, and do the trick. Each gesture switches its items on or off, with a tap on your wrist as it fires.

The full design is in [SPEC.md](SPEC.md).

## Run it

Needs Xcode 27.2. iOS 26.0 and watchOS 26.0 or later. Designed for and checked on iPhone 17 Pro Max (LiDAR), in portrait and landscape; iPhone only.

```bash
./scripts/run.sh
```

That builds and launches in an iPhone 17 Pro Max simulator, where the AR stage is a labelled stand-in (ARKit needs a real device). To run the real thing, open `MagicTrickCam.xcodeproj`, set your team in `Config/Secrets.xcconfig` (copy `Config/Secrets.example.xcconfig`), and run the `MagicTrickCam` scheme on an iPhone with the Watch paired.

```bash
./scripts/test.sh
```

## What is and isn't tested

| Part | State |
|---|---|
| Cue rules (`CueEngine`) | Unit tests |
| Screens | Built and checked in the Simulator |
| AR placing, occlusion, virtual backgrounds | Not yet run on a device |
| Watch gestures and Watch-to-phone delay | Not yet run on a device |
| Recording | Not yet run on a device |

## Built on

A starter project prepared before the event: the SwiftUI design tokens and components in `App/Kit` and `App/Design`, the build scripts, a StoreKit and [Adapty](https://github.com/adaptyteam/AdaptySDK-iOS) (4.5.0) purchase service, and a Watch app that streams wrist motion. Everything under `App/Features/Stage`, `Setup` and `Perform`, the gesture detection and the cue engine was written on the day.

`AGENTS.md` holds the rules the coding agents followed.
