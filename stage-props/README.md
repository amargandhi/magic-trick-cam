# Magic Trick Cam stage props

Six original 3D models with a vintage magic-show palette. The rocket is a toy with candy-red fins and a turquoise porthole. The hat has a recessed opening for a rabbit reveal. Each model has baked geometry and USD Preview Surface materials. The models are static, so the app can apply the same cue and animation logic to each one.

| Prop | Bundle filename | Size, W × H × D (metres) | Selection ring radius (metres) | Triangles |
| --- | --- | --- | --- | ---: |
| Retro Rocket | `RetroRocket.usdz` | 0.383 × 0.713 × 0.434 | 0.272 | 8,304 |
| Magician’s Hat | `MagiciansHat.usdz` | 0.467 × 0.245 × 0.392 | 0.258 | 4,184 |
| Magic Rabbit | `MagicRabbit.usdz` | 0.247 × 0.435 × 0.250 | 0.165 | 15,736 |
| Star Wand | `StarWand.usdz` | 0.433 × 0.524 × 0.043 | 0.255 | 3,464 |
| Ace Fan | `AceFan.usdz` | 0.367 × 0.327 × 0.033 | 0.211 | 1,960 |
| Fortune Crystal | `FortuneCrystal.usdz` | 0.236 × 0.374 × 0.236 | 0.146 | 5,610 |

## Placement in the app

- The assets use metres and Y-up. Their lowest vertex is at Y = 0, and their front faces +Z, matching `StageItemBuilder`.
- Add the USDZs to the iPhone target’s resources. Load each model with RealityKit’s asynchronous `Entity(named:in:)` initializer, cache the templates, and clone the appropriate entity for each placement. This keeps model loading out of the placement path. [Apple’s RealityKit loading guide](https://developer.apple.com/documentation/realitykit/loading-entities-from-a-file)
- Start with the rocket as a new item kind. The hat and card fan can also take the places of existing built-in models. Use the existing stage anchor, ghost opacity, and hit-testing flow. For more forgiving tap targets on the wand and cards, use a simple box collision shape.
- Give the rocket a short fly-in that settles at its stage anchor. A later cue can lift it straight up. Keep the countdown, cue feedback, and recording controls in the app’s existing UI.

## Verification

All six packages passed `usdchecker --arkit --strict`. The preview was rendered from the packaged geometry and materials. The assets have yet to be bundled or tested on an iPhone.
