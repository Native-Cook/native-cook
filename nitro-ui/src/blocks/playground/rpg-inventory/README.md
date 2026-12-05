# NitroUI RPG Inventory

An RPG inventory UI for iOS, built with **[NitroUI](https://nitro-ui.com)** (React Nitro), Margelo's
framework for native iOS and Android apps written in React and TypeScript. Every glow, spark and
sloshing potion is a live GPU shader drawn with [Tencent tgfx](https://github.com/Tencent/tgfx) on
Metal. Bottles fly between screens and their liquid lags behind the move. A dozen and more
animated canvases run on screen at once at 60 fps.

## Highlights

- **React on real UIKit views.** Screens are React 19 components rendered by NitroUI's renderer
  (`nitro-ui-renderer`) straight to native UIKit views.
- **Live GPU shaders in a NitroUI module.** `Modules/StageFX` is an app-local native module that
  wraps tgfx canvases as NitroUI views: potion liquid, magic bloom, auras, a glossy XP meter and
  the notched panels. Each view eases toward its targets on its own display link and pauses
  when nothing moves.
- **Simulated potion liquid.** The glass and cork are Blender renders. The liquid under them is
  simulated with a spring surface, rising bubbles, an inner glow and light cast around the
  bottle, and it sloshes when the bottle moves.
- **Shared-element bottle flights.** A potion flies from the chapter slot or the inventory grid
  into the potion modal and back, then lands with a haptic tap and a splash.
- **Layout springs, not just transforms.** `useAnimateLayout` commits a React update inside a
  UIKit spring. NitroUI lays the tree out synchronously during the commit, so the platform
  interpolates every changed frame, including the ones React computed.
- **Reduce Motion.** The custom motions read the system setting through a small native module
  (`Modules/MotionPreferences`).
- **On-screen FPS HUD.** A tgfx sparkline shows the frame rate that the main thread really
  presents, next to the JS thread's rate.

## Layout

- `src/App.tsx`: the app. It loads the bottle images, then mounts the chapter, inventory and
  potion modal.
- `src/Chapter.tsx`: the chapter screen, with the XP bar, stat chips, choices and item slots.
- `src/Inventory.tsx`: the potion grid. A re-sort moves every card at once, and each bottle's
  liquid lags its own trip.
- `src/PotionsModal.tsx`: the potion carousel, the bottle flight and equip or unequip.
- `src/motion.tsx`: `Reveal`, `useAnimateLayout`, the spring presets and the rolling `Odometer`.
- `src/rpg.tsx`, `src/ui.tsx`, `src/layout.ts`: the theme, shared controls and screen geometry.
- `src/potions.ts`, `src/bottleMeta.ts`: the potion data and the bottle geometry exported from
  Blender.
- `Modules/StageFX/`: the native tgfx views.
  - `render/TgfxCanvasView`: the base class, a transparent `CAMetalLayer` view that draws with
    tgfx on a display link.
  - `PotionCanvasView`, `MagicCanvasView`, `AuraCanvasView`, `MeterCanvasView`,
    `NotchCanvasView`, `FpsCanvasView`: the effects.
  - `ios/`: the NitroUI view bindings in Swift. `src/`: the TypeScript components and the Nitro
    specs.
- `Modules/MotionPreferences/`: Reduce Motion, for iOS and Android.
- `tools/blender/`: the scripts that render the bottles, the 3D icons and the 2D UI art.
- `patches/`: one patch to `nitro-ui-renderer`. It keeps a view's first layout from animating
  when it mounts inside a spring.

## Run it

You need a Mac with [Bun](https://bun.sh) and Xcode. The shaders are iOS only, built for iOS 16
and up.

```sh
bun install                                  # also fetches tgfx and runs `nitro-ui prepare`
bun run typecheck
bun run start                                # dev server
bun run ios --device <simulator-id> --release
```

`bun install` downloads the prebuilt tgfx library (about 180 MB) from the
[`react-native-tgfx`](https://www.npmjs.com/package/react-native-tgfx) package, checks its
integrity and puts it in `Modules/StageFX/tgfx/`. It is too large to commit. The first launch can
show a dark screen for a few seconds while Metal compiles the shaders.

The app id is `com.example.tixora`. The host retains `ios/ReactNitro.xcodeproj` and the `ReactNitro` scheme; app.json explicitly configures these original host names for NitroUI 0.3.0.

## How the shaders work

Each effect subclasses `TgfxCanvasView`. Each frame, `step:` advances the simulation and
`drawInCanvas:size:` draws it. When `step:` returns `NO`, the display link pauses until `wake`.
This keeps a dozen small canvases cheap. The potion liquid, auras and meter use tgfx runtime
shaders (`Shader::MakeRuntimeShader`). The bottle's cavity mask is passed in as a child shader,
so the liquid can find the glass walls and their normals.

From React, every effect is an ordinary component. Values passed as props are targets that the
native side springs toward, and imperative calls such as `slosh`, `burst` and `flare` go through
a ref. JavaScript does not run per frame.

## Credits

- The bottles, icons and UI art are original Blender renders made with the scripts in
  `tools/blender/`.
- [NitroUI / React Nitro](https://github.com/margelo/nitro-ui) and
  [Nitro Modules](https://github.com/mrousavy/nitro) by [Margelo](https://margelo.com).
- [tgfx](https://github.com/Tencent/tgfx) by Tencent (BSD 3-Clause), prebuilt by
  [react-native-tgfx](https://www.npmjs.com/package/react-native-tgfx) (MIT, Margelo). See
  `Modules/StageFX/tgfx/LICENSE.txt` and `NOTICE-react-native-tgfx`.
- DM Sans (SIL Open Font License 1.1) and [Lucide](https://lucide.dev) icons (ISC). Their
  licenses are in `src/assets/`.

## Author

Built by [Trần Đình Huy](https://github.com/huytdps13400) ([@TrninhHuy1](https://x.com/TrninhHuy1)).
I'm a React Native developer based in Vietnam, open to remote full-time or part-time work. My DMs
are open.

## License

MIT. See `LICENSE`. Third-party components keep their own licenses, listed above.

<!-- Keywords: NitroUI, Nitro UI, React Nitro, react-nitro, Nitro Modules, Margelo, React Native,
React Native alternative, native UI with React, iOS, UIKit, Metal, GPU shaders, tgfx, Skia
alternative, RPG UI, game UI, inventory UI, potion, liquid simulation, shared element transition,
60fps animation, mobile animation showcase, Native Cook, mobile UI blocks, UI prompts for coding agents -->

## SDK version

Migrated to NitroUI 0.3.0 (latest npm release verified 2026-12-05). The CLI, renderer, navigation, glass and nitro-mmkv versions are aligned and pinned in package.json and bun.lock for reproducible builds. This remains a block-local standalone app. The renderer patch has been rebased to 0.3.0 to retain first-layout and shadow animation behavior.
