<img src="docs/media/app-icon.png" align="right" width="112" alt="Magic Trick Cam icon: a wand across three playing cards inside a viewfinder">

# Magic Trick Cam

Magic Trick Cam turns an iPhone into a one-person magic show: put 3D props and backgrounds in your real room, then make them appear with a nod of your head or a flick of your wrist, without touching the phone.

**Status.** Built in one day at the Juno × Adapty hackathon, 28 November 2026. The core trick runs on a real iPhone 17 Pro Max: placing props, AirPods nod cues, virtual backgrounds, and switching to the front camera with props kept in place. Apple Watch cues and several effects are built but not yet proven on hardware. The table below says which is which.

<p align="center">
  <img src="docs/media/hero.jpg" width="720" alt="Three frames from the demo on an iPhone. Left: the Add to your scene sheet on the Accessories tab, offering Add hat on my head. Middle: a retro rocket placed on a table, cued on Raise wrist, with Add more, Test and Perform buttons. Right: on the front camera, a starry night-sky background replaces the room and the rocket appears above the performer's head.">
</p>

<p align="center"><a href="docs/media/demo.mp4"><b>Watch the 46-second demo</b></a> (recorded on the iPhone, unedited)</p>

## The trick in four steps

1. **Set the stage.** Aim at a surface, pick a prop and press Place. ARKit and LiDAR pin it to that spot, so real things can pass in front of it. Add a background and it replaces everything behind you, using people occlusion.
2. **Set the cues.** Give each item a trigger: an AirPods nod or head shake, an Apple Watch wrist gesture (Raise wrist, Turn wrist, Tap Watch), a move you record yourself, or a link to another item.
3. **Perform.** Prop the phone up, press Perform, choose the back or front camera, and wait for the 3-second countdown. Each cue switches its items on or off. Props placed with the back camera stay put when you turn the phone round to film yourself.
4. **Share.** Save the take to Photos or send it from the app, and let your friends work out how you did it.

## Try it

You need Xcode 27.2 on a Mac. No device or account is needed for the Simulator. From the repository root:

```bash
./scripts/run.sh
```

This builds and opens the app in an iPhone 17 Pro Max simulator. ARKit does not run in the Simulator, so the AR stage is a labelled stand-in: you can walk through the add flow, cues and Perform screens, but no prop is placed in a real room.

To run the real thing you need an iPhone with LiDAR on iOS 26 or later (designed for iPhone 17 Pro Max, portrait only), AirPods for head cues, and a paired Apple Watch on watchOS 26 or later for wrist cues:

1. Copy `Config/Secrets.example.xcconfig` to `Config/Secrets.xcconfig` and set your development team.
2. Open `MagicTrickCam.xcodeproj` and run the `MagicTrickCam` scheme on the iPhone.

Run the unit tests with:

```bash
./scripts/test.sh
```

## What works today, on a real iPhone

- **Placing props in the room.** Six original 3D props (rocket, top hat, rabbit, star wand, card fan, crystal ball) sit on real surfaces at real scale.
- **AirPods nod cues.** A prop flies in on a nod and out on the next.
- **Virtual backgrounds** on the back and front cameras, with you kept in front.
- **Back-to-front camera hand-over.** Props stay where you put them when you flip to the front camera. The phone's log showed 1 to 12 cm of drift for near objects while held steady.
- **Recording a take** with ReplayKit and saving it to Photos.

## Built, not yet proven on hardware

- Apple Watch wrist cues, and starting or stopping a take from the Watch.
- Recording your own head or wrist move as a cue.
- Follow me, and the hat that sits on your head.
- The parting curtain and star shower effects.
- Saved scenes: a scene is lost when the app closes.

| Part | How it was checked |
|---|---|
| Props, AirPods nod cues, backgrounds, camera hand-over | Seen working on an iPhone 17 Pro Max |
| Front camera, Accessories tab, background and rocket appearing in a take | Visible in the demo video |
| Cue rules, gesture detection, move matching, camera hand-over maths | Unit tests (`./scripts/test.sh`) |
| Screens and flows | Checked in the Simulator |
| Watch cues, recorded moves, Follow me, curtain, star shower | Built; not yet seen working on a device |

## How it is built

| Phone feature | What it does here |
|---|---|
| ARKit with LiDAR scene reconstruction | Instant placement, a room mesh while scanning, real objects passing in front of props |
| People occlusion and segmentation | Full-frame virtual backgrounds behind the performer |
| ARKit face tracking | Keeps the stage on the front camera |
| `CMHeadphoneMotionManager` (AirPods) | Nod and head-shake cues |
| watchOS motion and WatchConnectivity | Wrist cues, and Start and Stop from the Watch |
| RealityKit | Renders the props and effects |
| ReplayKit | Records the performance |
| StoreKit and [Adapty](https://github.com/adaptyteam/AdaptySDK-iOS) 4.5.0 | Paywall and subscriptions, local StoreKit by default |

The app is SwiftUI throughout, with one AR session that lives for the whole app run so placed items are never lost between setup and performing.

## Where things are

| Path | What it holds |
|---|---|
| [`App/Features/Stage`](App/Features/Stage) | The AR stage: placing, rendering and the camera hand-over |
| [`App/Features/Setup`](App/Features/Setup) | The add flow (What, Where, Action, Trigger) and the scene panel |
| [`App/Features/Perform`](App/Features/Perform) | Countdown, recording and the cue engine at run time |
| [`App/Resources/Props`](App/Resources/Props) | The six USDZ props; their sources and sizes are in [`stage-props/`](stage-props/README.md) |
| [`Watch/`](Watch) | The Watch app: Remote, Record and Tuning pages |
| [`Shared/`](Shared) | Code shared by the iPhone and Watch apps |
| [`Tests/`](Tests) | Unit tests |
| [`SPEC.md`](SPEC.md) | The product design: the flow, the words and the data model |
| [`AGENTS.md`](AGENTS.md), [`prompts/`](prompts) | The rules and prompts the coding agents worked from |

## Built on

A starter project prepared before the event: the SwiftUI design tokens and components in `App/Kit` and `App/Design`, the build scripts, a StoreKit and Adapty purchase service, and a Watch app that streams wrist motion. The AR stage, the add flow, gesture detection, the cue engine, the camera hand-over and the Perform flow were written on the day, with Claude Code and Codex as coding agents.

## Licence

Magic Trick Cam is licensed under [Apache-2.0](LICENSE), including the six 3D props.
