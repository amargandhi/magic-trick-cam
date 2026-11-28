# Magic Trick Cam

A camera for one-person magic tricks. Place virtual objects in your real room, swap the whole background behind you, choose the gesture that makes each one appear or vanish, prop the phone up, press record and perform. A nod of your head (AirPods) or a flick of your wrist (Apple Watch) is the remote, so the audience never sees you touch the phone.

**Status (28 Nov 2026):** built in one day at a hackathon and still in progress. The core trick runs on a real iPhone: placing props, AirPods nod triggers, virtual backgrounds and switching from the back to the front camera. The Watch triggers and several effects are built but not yet proven on hardware; see "What is and isn't tested" below.

## How it works

1. **Set the stage.** Aim at a surface, pick an object, press Place. ARKit pins it to that spot in the room (LiDAR makes this instant and lets real things pass in front of it). Add a virtual background and it fills the frame behind you, like a video-call background, using ARKit people occlusion.
2. **Set the cues.** For each item choose a trigger:
   - **AirPods head gestures:** nod or shake your head.
   - **Apple Watch wrist gestures:** Raise wrist, Turn wrist or Tap Watch.
   - **Your own move:** record a custom head or wrist movement (a 3-second countdown, then 2 seconds of recording) and use it as the cue.
   - **Linked:** tie it to another item so it follows a moment later.
3. **Perform.** Press Perform, choose the back or front camera, wait for the countdown, and do the trick. Each gesture switches its items on or off. Props placed with the back camera stay put when you turn the phone round to film yourself on the front camera.
4. **Share.** Save the take or send it straight from the app, then let your friends work out how you did it.

Effects include Fly in and Take off, Float, Follow me, a sparkle burst and light ring, a parting curtain, a star shower, a drifting night sky, and a hat that sits on your head.

## The phone tech

- **ARKit with LiDAR:** instant placement, a room mesh while scanning, and real things passing in front of props.
- **People occlusion and segmentation:** full-frame virtual backgrounds behind you, on the back and front cameras.
- **AirPods head motion** (`CMHeadphoneMotionManager`): nod and shake triggers.
- **Apple Watch motion:** wrist gestures, plus Start and Stop recording from the Watch.
- **ReplayKit:** records the performance.
- **Adapty:** the paywall and subscriptions.

The full design is in [SPEC.md](SPEC.md).

## Run it

Needs Xcode 27.2. iOS 26.0 and watchOS 26.0 or later. Designed for iPhone 17 Pro Max (LiDAR), portrait only; iPhone only. Needs AirPods for head triggers and an Apple Watch for wrist triggers.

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
| Placing props in the room | Seen working on an iPhone |
| AirPods nod triggers (an item flies in and out on a nod) | Seen working on an iPhone |
| Virtual backgrounds, including on the front camera | Seen working on an iPhone |
| Back-to-front camera hand-over (props stay in place) | Seen working on an iPhone |
| Watch triggers | Built, not yet proven on hardware |
| Recorded custom wrist move | Built, not yet proven on hardware |
| Follow me, hat on the head | Built, not yet proven on hardware |
| Parting curtain, star shower | Built, not yet proven on hardware |
| Prop thumbnails | Built, not yet proven on hardware |
| Cue rules, gesture detection, move matching, camera hand-over maths | Unit tests (`./scripts/test.sh`) |
| Screens | Built and checked in the Simulator |

## Built on

A starter project prepared before the event: the SwiftUI design tokens and components in `App/Kit` and `App/Design`, the build scripts, a StoreKit and [Adapty](https://github.com/adaptyteam/AdaptySDK-iOS) (4.5.0) purchase service, and a Watch app that streams wrist motion. Everything under `App/Features/Stage`, `Setup` and `Perform`, the gesture detection and the cue engine was written on the day.

`AGENTS.md` holds the rules the coding agents followed.
