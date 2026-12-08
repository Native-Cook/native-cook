# NitroUI Choose Your Ball

The Choose Your Ball block as a standalone **[NitroUI](https://nitro-ui.com)** 0.3.0 app for iOS. A belt of 26 balls, one at a time on a 3D stage. The ground takes the colour of the ball, the name sets in big type behind it, and the belt runs along the bottom. Swipe sideways or tap the belt to change ball, and drag up or down to look over and under it.

It is a port of the React Native version (`react-native/src/blocks/pickers/choose-your-ball`):

- The ball is the Swift version's RealityKit stage (`ChooseYourBallStageScene`, a non-AR `ARView`), with its model, shell paints and light, in a NitroUI view (`NativeBallStageView`). React Native draws the ball with Filament; the Swift version is matched to it.
- Everything React Native draws with Skia is drawn with [Tencent tgfx](https://github.com/Tencent/tgfx) on Metal in `Modules/BallFX/render/BallCanvasView.mm`: the ground and its falloff (`BallBackdrop`), the wordmark that morphs from one name to the next (`MorphingText`), and the balls on the belt (`PokeBallGraphic`).
- The header and the chips are UIKit labels (`NativeBallTextView`) for the letter spacing and tabular digits NitroUI's `Text` lacks. The button's label rolls with SwiftUI's numeric text transition (`NativeBallActionView`), like the Swift version.
- `src/motion.ts` holds the carousel spring, the pan and fling, and the tilt, from `useChooseBallCarousel.ts`, `useBallTilt.ts` and `ballStageMotion.ts`. One `requestAnimationFrame` loop runs them and moves the views. `src/ballCatalog.ts` and `src/ballEditorial.ts` are the React Native files.
- Touches come from `NativeTouchView`, which reports each touch with its position. NitroUI's gesture recognizers give no position. The race between the sideways pan and the vertical tilt is the React Native `Gesture.Race`.

Differs from React Native: a touch that stops the carousel while it moves, and then turns out to be a tilt or a tap, lets the carousel carry on to its slot; the React Native version leaves the ball between two slots there. The room light of the RealityKit stage is built from the environment's HDR file on iOS 18 and later, because Swift packages copy the `.skybox` folder instead of compiling it; earlier systems show the ball without it.

## Run it

You need a Mac with [Bun](https://bun.sh) and Xcode. The app targets iOS 16 and up.

```sh
bun install                 # also fetches tgfx (about 180 MB) and runs `nitro-ui prepare`
bun run typecheck
bun run test                # the motion maths
bun run ios --device <simulator-id> --release
```

To start on another ball, for comparing frames with the other versions, launch with `-ballSlot <n>` (0 is the first ball of the belt):

```sh
xcrun simctl launch <simulator-id> dev.nativecook.nitro.chooseyourball -ballSlot 5
```

## Layout

- `src/App.tsx`: the screen size, safe area and the launch argument.
- `src/ChooseYourBall.tsx`: the screen, the touches and the frame loop.
- `src/motion.ts`: the springs, the pan, the tilt and the geometry.
- `Modules/BallFX/`: the native views. `render/` is the tgfx drawing (on `TgfxCanvasView`, the base class of the RPG Inventory app). `ios/` has the NitroUI bindings, the RealityKit stage, the labels, the touch view and launch arguments. `Resources/` holds the Swift version's model, paints and environment.
- `Modules/MotionPreferences/`: Reduce Motion.

## Credits

- [NitroUI](https://github.com/margelo/nitro-ui) and [Nitro Modules](https://github.com/mrousavy/nitro) by [Margelo](https://margelo.com).
- [tgfx](https://github.com/Tencent/tgfx) by Tencent (BSD 3-Clause), prebuilt by [react-native-tgfx](https://www.npmjs.com/package/react-native-tgfx) (MIT, Margelo). See `Modules/BallFX/tgfx/`.
- The model, paints and environment are the Swift version's, converted from the React Native assets; the environment comes from Poly Haven's CC0 `empty_warehouse_01_1k`. See `catalog/pickers/choose-your-ball.md`.
