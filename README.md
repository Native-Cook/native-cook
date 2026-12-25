# Native Cook: animated mobile UI blocks for React Native, SwiftUI and Jetpack Compose

Source code for the free blocks on **[nativecook.dev](https://nativecook.dev)**: onboarding screens, tab bars, bottom sheets, pickers, buttons, charts and more. Watch the recording, open the folder for your stack and copy the code. MIT licensed.

[Browse the blocks](https://nativecook.dev/blocks/) · [Spring Playground](https://nativecook.dev/tools/spring/)

<table>
  <tr>
    <td align="center" width="25%"><a href="https://nativecook.dev/blocks/liquid-swipe-pages/"><img src="media/liquid-swipe-pages.gif" width="200" alt="Liquid Swipe Pages, recorded on an iPhone"><br>Liquid Swipe Pages</a></td>
    <td align="center" width="25%"><a href="https://nativecook.dev/blocks/shape-shift-welcome/"><img src="media/shape-shift-welcome.gif" width="200" alt="Shape Shift Welcome, recorded on an iPhone"><br>Shape Shift Welcome</a></td>
    <td align="center" width="25%"><a href="https://nativecook.dev/blocks/ember-glow-story/"><img src="media/ember-glow-story.gif" width="200" alt="Ember Glow Story, recorded on an iPhone"><br>Ember Glow Story</a></td>
    <td align="center" width="25%"><a href="https://nativecook.dev/blocks/action-grid-tab-bar/"><img src="media/action-grid-tab-bar.gif" width="200" alt="Action Grid Tab Bar, recorded on an iPhone"><br>Action Grid Tab Bar</a></td>
  </tr>
  <tr>
    <td align="center" width="25%"><a href="https://nativecook.dev/blocks/hopping-dot-tab-bar/"><img src="media/hopping-dot-tab-bar.gif" width="200" alt="Hopping Dot Tab Bar, recorded on an iPhone"><br>Hopping Dot Tab Bar</a></td>
    <td align="center" width="25%"><a href="https://nativecook.dev/blocks/liquid-action-pill/"><img src="media/liquid-action-pill.gif" width="200" alt="Liquid Action Pill, recorded on an iPhone"><br>Liquid Action Pill</a></td>
    <td align="center" width="25%"><a href="https://nativecook.dev/blocks/submit-confetti-button/"><img src="media/submit-confetti-button.gif" width="200" alt="Submit Confetti Button, recorded on an iPhone"><br>Submit Confetti Button</a></td>
    <td align="center" width="25%"><a href="https://nativecook.dev/blocks/timer-border-progress/"><img src="media/timer-border-progress.gif" width="200" alt="Timer Border Progress, recorded on an iPhone"><br>Timer Border Progress</a></td>
  </tr>
</table>

## Start with a collection

| Building | Free examples, sorted by job |
| --- | --- |
| Onboarding in React Native | [React Native onboarding screens](https://nativecook.dev/react-native/onboarding/) |
| Onboarding in SwiftUI | [SwiftUI onboarding examples](https://nativecook.dev/swiftui/onboarding/) |
| Navigation in React Native | [React Native tab bar animations](https://nativecook.dev/react-native/tab-bars/) |
| Motion in Jetpack Compose | [Jetpack Compose animation examples](https://nativecook.dev/jetpack-compose/animations/) |

## What is in this repository

Each block is built up to three times, once per stack. Each stack has one demo app that lists the blocks by category and opens one at a time on the whole screen.

| Folder | Stack |
| --- | --- |
| `react-native/` | Expo SDK 57, React Native 0.86, Expo Router, Reanimated 4, Skia, WebGPU |
| `swift/` | SwiftUI, iOS 17+ |
| `kotlin/` | Jetpack Compose, Android 8+ |
| `flutter/` | Flutter and Dart on iOS and Android: earlier ports of some Free blocks, kept as reference code |

Every block page on nativecook.dev links to its folder here, and its prompts link to the files your coding agent should read. Those pages and prompts offer the stacks actually ported for each block, including the published Free Flutter ports. The general new-port tier policy is managed in the source repository; RPG Inventory includes an owner-authorized Free Flutter port.

## Where a block lives

A block has a category and a slug, for example `buttons` and `hold-to-confirm`. The same two names place it in every app:

```
react-native/src/blocks/buttons/hold-to-confirm/index.tsx
swift/NativeCook/Blocks/Buttons/HoldToConfirm/HoldToConfirmDemo.swift
kotlin/app/src/main/java/com/ngocdevv/nativecook/blocks/buttons/holdtoconfirm/HoldToConfirmDemo.kt
flutter/lib/blocks/buttons/hold_to_confirm/demo.dart      # only for a block with an earlier Flutter port
```

The file named above is the block's demo: what the gallery opens. Everything else the block needs sits next to it, in the same folder. Helpers shared by several blocks are in `react-native/src/shared`, `swift/NativeCook/Shared` and the Kotlin app's `shared` package.

## Run the apps

**React Native**

```bash
cd react-native
npm install
npx expo start     # then press i or a to open it in Expo Go
```

`npm install` also applies the patches in `react-native/patches` (patch-package). Five blocks need a development build (`npm run ios` or `npm run android`) and do not open in Expo Go: Ember Charge Widget, Aura Wallet Widget, Horizon Upload and Glowknob Console use `expo-content-transition`, and Choose Your Ball draws with `react-native-filament`. `npm run typecheck` and `npm run lint` check the code.

**Swift**: open `swift/NativeCook.xcodeproj` in Xcode and run the `NativeCook` scheme.

**Kotlin**

```bash
cd kotlin
./gradlew :app:installDebug
```

or open the `kotlin` folder in Android Studio. `local.properties` must point at the Android SDK (`sdk.dir=…`), or `ANDROID_HOME` must be set. A block that draws with Filament wants an emulator with a real GPU (`-gpu host`).

**Flutter** (earlier ports only)

```bash
cd flutter
flutter pub get
flutter run
```

Open a Flutter block directly with `flutter run --dart-define=NATIVE_COOK_BLOCK=<slug>`.

Leave an open block with the system's back gesture or button; in the Swift app, swipe in from the left edge. To start an app on one block, without the gallery, pass its slug at launch:

```bash
xcrun simctl launch booted com.ngocdevv.nativecook.free.swift -block hold-to-confirm
adb shell am start -n com.ngocdevv.nativecook.free.kotlin/com.ngocdevv.nativecook.MainActivity --es block hold-to-confirm
xcrun simctl openurl booted exp://127.0.0.1:8081/--/hold-to-confirm   # React Native in Expo Go, with `npx expo start` running
```

| Tooling | Version |
| --- | --- |
| Node | 20.19 or newer |
| Xcode | 16 or newer |
| Gradle / Android Gradle Plugin | 9.8.1 (wrapper) / 9.3.3 |
| Kotlin / Compose BOM | 2.4.21 / 2026.09.00 |
| compileSdk / minSdk | 37 / 26 |

## License

Released under the [MIT License](LICENSE).

## About this repository

It is updated automatically each time blocks are added or changed, so pull requests here are not merged. To report a problem with a block, write to [support@nativecook.dev](mailto:support@nativecook.dev). If one of the blocks is based on your design and you want the credit corrected or the block removed, see [nativecook.dev/credits](https://nativecook.dev/credits/).

## RPG Inventory — optional Nitro UI app

The Free RPG Inventory block also includes a standalone NitroUI 0.3.0 implementation in `nitro-ui/src/blocks/playground/rpg-inventory/`. Its packages and native StageFX modules are local to that block and do not change the React Native gallery or any other block. Run its Bun commands from that directory; see its README. The live tgfx views require iOS16+ and Metal. React Native, SwiftUI and Compose ports remain in their usual gallery folders. The original 42 images, masks, fonts and licenses travel unchanged with every port.
