# NitroUI Pickle Flavour Wipe

The Pickle Flavour Wipe block as a standalone **[NitroUI](https://nitro-ui.com)** 0.3.0 app for iOS. A pantry shop browses the flavours of an invented pickle brand, jarful. Each flavour is a page in its own colour, with a jar and its ingredients floating around it. A diagonal slash wipes the next flavour in, the jar springs up from below, the ingredients pop out from behind it, and the big title slides in with a smear. The last page lines up the three jars.

It is a port of the React Native version (`react-native/src/blocks/carousels/pickle-flavour-wipe`), value for value:

- `src/wipeMotion.ts` is the React Native `wipeMotion.ts` unchanged (without the `'worklet'` lines): the loop, the touch state and the wipe curves.
- Everything React Native draws with Skia (`wipeArt.ts`) is drawn with [Tencent tgfx](https://github.com/Tencent/tgfx) on Metal in `Modules/PickleFX/render/PickleWipeCanvasView.mm`: the pages, the pattern, the jars with their labels, the ingredients, the titles, the bar and the dots, in the same order and with the same numbers. The jars and ingredients are the same WebP files. NitroUI decodes them, and tgfx opens them as PNG files.
- One `requestAnimationFrame` loop keeps the clock, as the React Native frame callback does, and sends tgfx one scene a frame (`setScene`). React does not re-render while the loop plays.
- Touches come from `NativeTouchView`, which reports each touch with its position. NitroUI's gesture recognizers give no position. The swipe logic is the React Native `Gesture.Manual` handler. VoiceOver sees one adjustable element: swipe up for the next flavour, down for the previous one.

## Run it

You need a Mac with [Bun](https://bun.sh) and Xcode. The app targets iOS 16 and up.

```sh
bun install                 # also fetches tgfx (about 180 MB) and runs `nitro-ui prepare`
bun run typecheck
bun run ios --device <simulator-id> --release
```

The demo loops every 10 seconds, as in the gallery. Swipe left or right to wipe to the next or previous flavour. The loop comes back after 2 seconds without a touch.

To hold the clock still at a moment, for comparing frames with the other versions, launch with `-pickleAt <seconds>`:

```sh
xcrun simctl launch <simulator-id> dev.nativecook.nitro.pickleflavourwipe -pickleAt 6.0
```

## Layout

- `src/App.tsx`: the screen size, safe area, Reduce Motion and the launch argument.
- `src/PickleFlavourWipe.tsx`: the clock, the touches and the frame loop.
- `src/wipeMotion.ts`: the timing, shared with the React Native version.
- `src/images.ts`: decodes the jars and ingredients once for tgfx.
- `Modules/PickleFX/`: the native views. `render/` is the tgfx drawing (on `TgfxCanvasView`, the base class of the RPG Inventory app). `ios/` has the NitroUI bindings, the touch view, haptics and launch arguments. `src/` has the Nitro specs and the components.
- `Modules/MotionPreferences/`: Reduce Motion.

## Credits

- [NitroUI](https://github.com/margelo/nitro-ui) and [Nitro Modules](https://github.com/mrousavy/nitro) by [Margelo](https://margelo.com).
- [tgfx](https://github.com/Tencent/tgfx) by Tencent (BSD 3-Clause), prebuilt by [react-native-tgfx](https://www.npmjs.com/package/react-native-tgfx) (MIT, Margelo). See `Modules/PickleFX/tgfx/`.
- The jar and ingredient pictures are the React Native version's. `src/assets/PROMPTS.md` says how they were made.
- The design credit is in the block's notes, `catalog/carousels/pickle-flavour-wipe.md`.
