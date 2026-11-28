# Magic Trick Cam: spec

A camera for one-person magic tricks. You place virtual objects in your real room, add virtual backgrounds that fill the frame behind you, choose which wrist gesture switches each one on or off, prop the phone up, press record and perform. An Apple Watch on your wrist is the remote, with AirPods as a backup (a nod or a shake): nobody watching the video sees you touch anything.

## Target device

iPhone 17 Pro Max: 440 by 956 points, LiDAR, with an Apple Watch and AirPods Pro as the remotes. The app is iPhone only. In portrait the controls sit at the top and bottom with the middle of the stage clear; in landscape (the phone propped sideways) they move to a column at the trailing edge.

## The flow

1. **Open.** The app opens straight on the camera. No tour.
2. **Set the stage.** Aim the reticle at a surface, pick an object from the tray, press Place. Placed objects show as ghosts so you can see where they are. Pick a virtual background and press Add: it fills the frame straight away so you can see it.
3. **Set the cues.** Tap an item (in the room or in the Cues list). Choose what switches it: Raise wrist, Turn wrist or Tap Watch (Apple Watch), Nod head or Shake head (AirPods), or "with another item" (a link, with a delay). Choose whether it starts visible. Press Try it to rehearse.
4. **Perform.** Press Perform, prop the phone up and press Start. Recording starts first (the system asks permission), then a 5-second countdown gives you time to step into frame. The controls and ghosts are gone. Each gesture gives one tap on the wrist as it fires. Tap the screen to finish, then save or share the video, or press Retake.

## Words

| Word | Meaning |
|---|---|
| Item | One placed object or virtual background |
| Trigger | A gesture that switches items: Raise wrist, Turn wrist, Tap Watch (Apple Watch), Nod head, Shake head (AirPods) |
| Cue | An item's rule: which trigger switches it, or which item it follows |
| Link | "Follows another item, N seconds later" |
| Ghost | A hidden object drawn faintly during setup (backgrounds have no ghost) |

## Cue rules (version 1)

- A trigger **switches** every item set to it: hidden becomes shown, shown becomes hidden.
- A linked item copies its leader after its delay. Links can chain. A loop stops after one pass.
- Gestures work during setup too, so cues can be rehearsed with ghosts on.
- A performance starts with only the "starts visible" items shown.
- The rules are pure code in `CueEngine` (`App/Features/Stage/StageModels.swift`) with unit tests.

## Triggers

Both motion triggers are worked out on the Watch from Core Motion at 50 Hz, and sent to the iPhone the moment they happen.

| Trigger | Fires when | Re-arms when |
|---|---|---|
| Raise wrist | The hand rises from below the elbow to at least 25° above level | The hand drops below 10° under level |
| Turn wrist | The forearm rolls about 90° (75° or more within 0.6 s) | 0.8 s later |
| Tap Watch | The button on the Watch, or the double-tap hand gesture | At once |
| Nod head | AirPods: the head dips at least 12° and comes back within 0.8 s, with little sideways turn | 1 s later |
| Shake head | AirPods: the head turns at least 15° one way then back past centre within 1 s, with little up-and-down | 1 s later |

The two head triggers are the backup remote. They come from AirPods Pro (or any AirPods with head tracking) through `CMHeadphoneMotionManager` on the iPhone itself, so they need no Watch and no Watch app.

Thresholds are constants in one place and the Watch shows the live angles, so they can be tuned on the wrist.

## What can be placed

- **Objects:** retro rocket, top hat, rabbit, star wand, ace fan and fortune crystal are 3D models bundled with the app (USDZ, in `App/Resources/Props`), loaded once and copied for each placement. Gift box, balloon and "Ta-da" sign are built in code, and every model has a code-built stand-in if its file fails to load.
- **Virtual backgrounds:** stage curtain, night sky, spotlight, studio wall. A background fills the whole frame behind you, like the virtual background in a video call, and a trigger switches it on or off. It is drawn with ARKit's own people occlusion (person segmentation with depth): the image sits far behind everything, and ARKit draws people in front of it. Placed objects also stay in front. Only one background shows at a time: switching one on switches the other off. A background needs no surface, so it is added, not placed, and it has no ghost.

## Effects

A trigger still only switches an item on and off. The effect decides what on and off look like, so "fly in on one trigger, take off on the next" needs no extra cue.

| Effect | Switching on | Switching off | State |
|---|---|---|---|
| Appear | Pops in on its spot | Pops out | Built |
| Fly in | Swoops in from out of frame, up and to the right, turns once and lands on its spot | Takes off: lifts, spins and fades out of the top of the frame | Built |
| Float | Pops in, rises 25 cm and hovers with a slow turn | Pops out | Built |
| Follow me | Stays above the performer | | Later |

Virtual backgrounds always fade. With Reduce Motion on, every effect is a fade and Float holds still at its height. New rockets start with Fly in and new balloons with Float.

## Architecture

```
Watch (Core Motion, workout session keeps it awake)
   │  gesture, sent at once over WatchConnectivity
   ▼
WatchLink (iPhone) ──► StageStore.handle(gesture)      ◄── HeadLink (AirPods motion on the iPhone) ──► CueEngine ──► StageRendering (ARKit + RealityKit)
                              ▲
        Setup and perform screens read and edit the store
```

| Part | Files | Owner branch |
|---|---|---|
| Contract: models, cue engine, store | `App/Features/Stage/StageModels.swift`, `Shared/SensorFrame.swift` (gesture names) | main |
| AR stage: session, reticle, placing, objects, virtual backgrounds, ghosts, appear effect, simulator stand-in | `App/Features/Stage/AR/` | `stage` |
| Watch triggers: gesture detection, sending, Watch screen, iPhone receiver | `Watch/`, `Shared/`, `App/Services/Watch/` | `watch` |
| Head triggers: AirPods motion, nod and shake detection | `App/Services/Head/`, `Tests/HeadGesture*.swift` | `airpods` |
| Screens: tray, cue editor, cues list, perform, record, root flow, engine tests | `App/Features/Setup/`, `App/Features/Perform/`, `App/RootView.swift`, `App/MagicTrickCamApp.swift`, `Tests/` | `screens` |

## Limits, stated plainly

- ARKit does not run in the Simulator. There the stage is a labelled stand-in so the screens can be built and checked; the real thing needs an iPhone, and LiDAR (Pro models) for instant placing and for real objects passing in front of virtual ones.
- Placed items last for one session. Closing the app clears the stage.
- The video is a screen recording (ReplayKit). There is no live streaming.
- Nothing here has run on a real iPhone or Watch yet. Gesture thresholds and Watch-to-phone delay are untested.
