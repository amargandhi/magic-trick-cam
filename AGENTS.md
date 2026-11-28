# AGENTS.md: rules for every coding agent

The one rules file for Claude Code, Codex and Antigravity [2026-11-27]. The owner overrides any rule.

## 1. Mission

- **Magic Trick Cam**: place virtual objects and backdrops in a real room, cue them with Apple Watch wrist gestures, record the trick. Read `SPEC.md` first; it is the source of truth for the flow, the words and who owns which files.
- Built in one day. Feature freeze **15:30**, submit **16:40**; after the freeze, only fixes and rehearsal.
- **Demo first.** Every feature shows in a 60-second live demo: open → place → set a cue → perform → the object appears on a wrist gesture.
- **Honest states.** ARKit does not run in the Simulator, so the simulator stage is a labelled stand-in. Never present a stand-in, demo data or an on-screen test button as the real sensor.
- **The AR session lives for the whole app run.** Never tear down or recreate the AR view when moving between setup and perform: it would lose every placed item.

## 2. Project map and commands

- The app lives in `App/` in a file-system-synchronised Xcode project. **New Swift files in `App/` are picked up automatically.**
- **NEVER edit `*.pbxproj` by hand**, except to add a Swift package.
- `./scripts/build.sh` builds. `./scripts/run.sh` launches on the simulator (`-screen stage|perform|onboarding|home|paywall` opens one screen). `./scripts/shot.sh` prints a screenshot path. `./scripts/test.sh` runs tests. No ad-hoc `xcodebuild`.
- From `run.sh` the paywall shows preview prices and cannot buy; test purchases need Xcode or `test.sh`.
- **Copy components; don't write them.** Run exactly: `mkdir -p App/Kit && cp "${JUNO_KIT:-$HOME/Developer/Juno Hack/kit}/Components/"*.swift "${JUNO_KIT:-$HOME/Developer/Juno Hack/kit}/Gallery/KitGallery.swift" App/Kit/`. Never copy `kit/Design/`: `App/Design/Tokens.swift` and `Themes.swift` already mirror it, and a second copy won't compile. Read `$JUNO_KIT/CATALOG.md` (default `~/Developer/Juno Hack/kit`) for usage. App-only constants go in `App/Design/Layout.swift`.
- **Parallel copies or worktrees:** `rsync -a --exclude .build --exclude .git --exclude .shots`, and set a distinct `BUNDLE_SUFFIX` so screenshots never show another agent's build.
- Adapty is the only planned package; ask before adding another.

## 3. Design rules

- **Tokens only.** No literal colours, fonts, spacing, radii or durations in views: use `Tokens.Palette`, `Typo`, `Space`, `Radius`, `Motion`, `Haptic`. Missing one? Add it to `Tokens.swift` with light and dark values.
- **Look.** Quiet and editorial: warm paper and ink, **one accent** (primary action and selection only), hairlines, generous space. No decorative gradients or shadows.
- **Type.** Three voices only: sans for UI, serif for explanation, monospaced digits for numbers and prices. Text styles only, so Dynamic Type works; nothing truncates at the largest size.
- **Liquid Glass.** System components first (`NavigationStack`, `NavigationSplitView`, `TabView`, sheets, `.toolbar`) without custom bar backgrounds. Glass only on the control layer: never on content cards, never glass on glass, never tinted for decoration.
  - Custom control: `.glassEffect()`; at most one cluster, in `GlassEffectContainer`, morphing with `glassEffectID`. Primary action: kit `PrimaryButton(.primary)` (it wraps `.buttonStyle(.glassProminent)` with the accent and an `accent.on` label) or `.glassProminent` directly; one look app-wide. Secondary `.glass`. Never `UIDesignRequiresCompatibility`.
  - Sheets zoom from their source (`matchedTransitionSource` + `navigationTransition(.zoom(...))`). Full-bleed hero: `backgroundExtensionEffect()`.
- **HIG basics.** One primary action per screen. Touch targets 44pt or more. Respect safe areas.
- **Dark mode.** Every colour has light and dark values; dark is re-picked, not inverted.
- **Motion.** One curve, `Tokens.Motion.curve(_:)`, 0.2–0.45s; `Tokens.Motion.resolved(_:reduceMotion:)` honours Reduce Motion. Motion explains a state change, never decorates.
- **Haptics.** `sensoryFeedback` with `Tokens.Haptic`: selection on pick, success on completion or purchase, error on failure. One per event.
- **Accessibility.** VoiceOver label on every control; contrast at least 4.5:1; state never by colour alone.
- **iPhone 17 Pro Max is the target.** Design, check and tune on it: 440 by 956 points, Dynamic Island, LiDAR. Every screenshot review is on the iPhone 17 Pro Max simulator, in portrait and in landscape.
  - Portrait: status chips and Perform at the top, the tray and the one primary button at the bottom in thumb reach, the middle of the stage clear (that is where the reticle is).
  - Landscape (the phone propped sideways): the controls go in a column at the trailing edge, about 340 points wide; the stage keeps the rest.
  - Keep controls clear of the Dynamic Island and the home indicator: respect safe areas, never hard-code insets.
  - Still lay out from size classes and container size, never from device names, fixed screen sizes or `UIScreen.main`, so other iPhones work. iPhone only: no iPad or foldable layouts.
  - The kit still contains fold-aware components (`UnfoldReveal`, `PostureAdaptiveContainer`, `CompactDuoPaywall`) from the starter; do not use them in new screens.
- **States.** Every screen has loading (no layout jump), empty (says what to do next), error (plain reason plus retry) and success. No blank screens or raw error strings.
- **Copy.** Plain UK English, short sentences, sentence case. Verbs on buttons ("Start free trial", not "Continue"). No hype, no exclamation marks, no lorem ipsum. Label sample data as sample.
- **Anti-generic.** Models drift to the average. Banned, with ours instead: purple gradients (one accent); emoji icons (SF Symbols); card in card or shadowed row cards (`List`, hairlines); tracked all-caps eyebrows and big-number heroes (sentence case, one honest number); "how to use" text (the usable screen first). Don't swap in another cliché, such as cream, serif and terracotta.
- **References, not adjectives.** Attach screenshots; say what to take (rhythm, density, type scale) and what to ignore.
- **One signature motion moment** at the demo's peak, reliable every time; the owner tunes its timing.
- Before calling a screen done, remove one element and ask "could this be any app?"

## 4. Adapty rules

- **Paywalls and onboarding come from Adapty**, fetched by placement. No hard-coded products or prices; show the localised price and period the store returns.
- All Adapty and product ids live in `App/Services/Adapty/Placements.swift`, matching `Products.storekit`.
- Gate Pro only on `PurchaseService.isPro`. Views call its `loadPaywall`, `purchase` and `restore`, never Adapty.
- **Local first.** No key tonight, so StoreKit is the default. Adapty switches on only when `Config/Secrets.xcconfig` holds a `public_live_` key.
- **Offline fallback is mandatory.** Local onboarding; never block launch on the network; test in flight mode.
- **Guideline 3.1.2.** Before the purchase button, in readable text: full billed amount and period (most prominent), trial length and the charge after it, auto-renewal until cancelled, **Restore purchases**, working **Terms** and **Privacy** links. A clear close button. No fake urgency. Never real money.
- **SDK: AdaptySDK-iOS 4.5.0.** `Adapty`, `AdaptyUI` and `AdaptyUIBuilder` are already linked, pinned at exactly 4.5.0 (don't bump the version on the day). Never v3 names (`getPaywall`, `.paywall(`, `AdaptyPaywallView`) or `locale:`.
- **Calls.** `Adapty.activate(with:)` first, `AdaptyUI.activate()` before any flow, `Adapty.setFallback(fileURL:)` with bundled `adapty_fallback.json`. Our paywall: `Adapty.getFlow(placementId:)` → `Adapty.getPaywallProducts(flow:)` → `Adapty.makePurchase(product:)`. A flow: `getFlow` → `AdaptyUI.getFlowConfiguration(forFlow:preferredLocales:)` → `.flow(isPresented:flowConfiguration:…)`, fresh each time.
- **Flow gotchas.** Passing `didPerformAction` replaces the defaults: handle `.close` and `.openURL` or Terms and Privacy break. `didFinishPurchase` fires on cancel too; never dismiss on cancel. On `didReceiveError`, show our paywall.
- **Never purchase while a system alert or sheet is up** (iOS 27 error 1006).
- **Dashboard (owner):** products with our ids and access level `premium`; flow published; placements for All Users; fallback re-downloaded after each publish.

## 5. Agent workflow

Every change: **plan → small diff → build → screenshot → critique → fix.**

1. **Plan** in three lines: what the user sees, which files, where in the demo.
2. **Small diff**: one screen or one behaviour.
3. **Build.** **Never leave the build red**; if you cannot fix it, revert your diff.
4. **Screenshot** in light and dark, and look at the image. Never claim a screen works unseen.
5. **Critique against the HIG**, naming each defect and fix: obvious primary action, grid spacing, at most three type sizes, one accent, glass only on navigation. Would it pass as Apple-made?
6. **Fix** and repeat, at most 3 rounds.

- **Independent critic** per new screen and before the freeze: another vendor's model (Claude built → Astra; Codex built → Fable), fresh context, read-only, scores screenshots 1–5 on the HIG principles (Purpose, Agency, Responsibility, Familiarity, Flexibility, Simplicity, Craft, Delight) and returns only the top 5 issues, each with a token-level fix.
- **One writer per file and per task.** Run `git status` first. Leave other agents' changes alone.
- **Escalate** architecture questions and any bug that beat its lane twice to Fable 5.2 or GPT-6.2 Astra as read-only advisers; the lane owner applies the fix.
- **Commit small** after each green build, on your own branch. Push only when the owner says.
- **No secrets in git.** The key goes in git-ignored `Config/Secrets.xcconfig`.
- Owner-only: accounts, purchases, anything public.
- Do routine steps without asking. Report verdict first, then checks run and their limits.

## 6. Speed rules

- **Model lanes** (owner, 28 Nov). Core design is reviewed by Fable 5.2 and GPT-6.2 Astra, read-only. Backend and other non-UI code (models, engines, detectors, services, scripts, compile errors) is built by GPT-6.2 Sol fast (`codex exec -p fast`). UI and SwiftUI view files are built by Opus 5.5, with Gemini 4 Neon (`agy -p … --model gemini-4-neon-high`) as its second pair of eyes on screenshots and flows. One writer per file and one build at a time, whoever the writer is.
- **Time-box any bug to 10 minutes.** Then simplify: use a system component, cut the feature, or fake the data honestly. Say what you cut.
- Prefer the boring system API. No refactors or new abstractions.

## 7. Definition of done

- [ ] Shows in the 60-second demo path.
- [ ] `./scripts/build.sh` green, no new warnings.
- [ ] Screenshots checked on the iPhone 17 Pro Max simulator in light and dark, at default and largest Dynamic Type.
- [ ] Works in portrait and landscape on iPhone 17 Pro Max, with the middle of the stage clear.
- [ ] Loading, empty, error and success states exist.
- [ ] Tokens and kit components only.
- [ ] VoiceOver labels, 44pt targets, Reduce Motion, haptics.
- [ ] Works offline; any paywall on the path meets 3.1.2.
- [ ] Plain UK English copy, no placeholders.
- [ ] Small commit, no secrets, build left green.
