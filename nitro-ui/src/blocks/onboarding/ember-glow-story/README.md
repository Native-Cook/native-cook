# NitroUI Ember Glow Story

The Ember Glow Story block as a standalone **[NitroUI](https://nitro-ui.com)** 0.3.0 app for iOS. A short argument is told one sentence a page on black, over a glow that rises from the bottom edge and changes colour with each page. Sentences are written word by word, and then their key words light up. A tap goes on, a swipe down goes back, and the glow comes under a finger resting on the button. The last page's "Unlock" floods the screen with light before the first page returns.

It is a port of the React Native version (`react-native/src/blocks/onboarding/ember-glow-story`), value for value:

- `src/motion.ts` is the React Native `motion.ts` unchanged (without the `'worklet'` lines). Every pose is a function of the time since the page changed.
- The glow, which React Native draws with Skia, is drawn with [Tencent tgfx](https://github.com/Tencent/tgfx) on Metal (`Modules/EmberFX/render/EmberGlowCanvasView.mm`). For each colour, a tint runs from a line on the screen down to the bottom edge, and a radial hot spot sits half below the edge. One more spot is the amber streak.
- The words are UIKit labels (`NativeWordView`): the system font's bold, upright or italic, with −0.3 pt letter spacing and a text-shadow halo. NitroUI's `Text` has neither italic, letter spacing nor shadows. The glyphs are NitroUI `Text` in a five-glyph subset of Material Icons, the font the React Native version uses.
- One `requestAnimationFrame` loop computes every pose. It moves the views through their refs and sends the glow one pose a frame (`setPose`). React does not re-render while the story plays.
- Touches come from `NativeTouchView`, which reports each touch with its position. NitroUI's gesture recognizers give no position, and the hot spot follows the finger.

## Run it

You need a Mac with [Bun](https://bun.sh) and Xcode. The app targets iOS 16 and up.

```sh
bun install                 # also fetches tgfx (about 180 MB) and runs `nitro-ui prepare`
bun run typecheck
bun run ios --device <simulator-id> --release
```

The demo plays by itself every 11 seconds, as in the gallery. A touch pauses the loop for 3 seconds, and then the loop starts again from the first page.

To hold the loop still at a moment, for comparing frames with the other versions, launch with `-emberAt <seconds>`:

```sh
xcrun simctl launch <simulator-id> dev.nativecook.nitro.emberglowstory -emberAt 6.0
```

## Layout

- `src/App.tsx`: the screen size, Reduce Motion and the launch argument.
- `src/EmberGlowStory.tsx`: the pages, the layout of the words, the touches, the loop and the frame loop.
- `src/motion.ts`: the timing, shared with the React Native version.
- `Modules/EmberFX/`: the native views. `render/` is the tgfx glow (on `TgfxCanvasView`, the base class of the RPG Inventory app). `ios/` has the NitroUI bindings, the word view, the touch view, text measurement, haptics and launch arguments. `src/` has the Nitro specs and the components.
- `Modules/MotionPreferences/`: Reduce Motion.

## Credits

- [NitroUI](https://github.com/margelo/nitro-ui) and [Nitro Modules](https://github.com/mrousavy/nitro) by [Margelo](https://margelo.com).
- [tgfx](https://github.com/Tencent/tgfx) by Tencent (BSD 3-Clause), prebuilt by [react-native-tgfx](https://www.npmjs.com/package/react-native-tgfx) (MIT, Margelo). See `Modules/EmberFX/tgfx/`.
- Material Icons by Google (Apache License 2.0). See `src/assets/ICONS.md`.
- The design is from a Pinterest pin by Exoplan; see the block's notes in `catalog/onboarding/ember-glow-story.md`.
