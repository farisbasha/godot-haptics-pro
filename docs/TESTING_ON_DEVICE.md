# Testing Haptics Pro on a real phone

The Android plugin and the iOS GDExtension are built and unit-tested, but nobody has run them on real hardware yet.
**A short report from your phone is the most useful contribution right now.** No code needed, about 20 minutes once
you can export a Godot project to your phone. Tracking issues:
[#4 Android](https://github.com/farisbasha/godot-haptics-pro/issues/4) and
[#5 iOS](https://github.com/farisbasha/godot-haptics-pro/issues/5). One report per phone model is welcome, and
several people can take each issue.

You need: Godot 4.3 or newer (the standard build; no .NET needed), this repository, and a phone with a USB cable.

## 0. Get the demo project

```sh
git clone https://github.com/farisbasha/godot-haptics-pro
cd godot-haptics-pro
tools/link_addon.sh --copy      # demo/addons and demo/tests become real copies (works everywhere)
```

Open the `demo/` folder in Godot (Project Manager > Import > `demo/project.godot`). The main scene is the demo, so
the normal Run / Export uses it. It has four areas, top to bottom: **Global** (on/off, strength), **Effects**
(impact styles, selection, success/warning/error, transient, continuous), **Presets** (21 buttons) and **Pattern
editor**, then **Device capabilities** at the bottom.

## 1a. Android

1. **Project > Install Android Build Template**, then **Project > Export > Add > Android** and turn on **Use Gradle
   Build**. Set up the Android SDK / debug keystore in **Editor Settings > Export > Android** if Godot asks. The
   addon adds the `VIBRATE` permission itself.
2. Enable USB debugging on the phone, plug it in, and press the **one-click deploy** (Android icon, top right) or
   export an APK and install it with `adb install`.
3. Make sure **Settings > Sound & vibration > Vibration / Touch feedback** is on and the phone is not in silent or
   battery-saver mode (these can switch vibration off).

Interesting phones: Android 11+ with composition primitives (most recent Pixel, Galaxy, Xiaomi), Android 8+ with
amplitude control but older hardware, and cheap phones without amplitude control (on/off vibration only).

## 1b. iPhone

1. **Project > Export > Add > iOS**. Set a bundle identifier, your Apple team ID, and **Min iOS Version = 13.0** (the
   Godot 4.3 default of 12.0 is too low). Export to an Xcode project.
2. Open it in Xcode, pick your phone, let Xcode sign it with your own (free) team and run it. If the app does not
   open, trust the developer profile in **Settings > General > VPN & Device Management**.
3. Make sure **Settings > Sounds & Haptics > System Haptics** is on and Low Power Mode is off.

Interesting devices: iPhone 8 or newer (Core Haptics). An older iPhone or an iPad (UIKit fallback, no Core Haptics)
is also useful: on those, many effects are expected to feel simpler or do nothing, and that is what we want to know.

## 2. What to tap

Keep the phone in your hand; haptics are hard to judge on a table. Go through these and note what you feel:

1. **Device capabilities** (bottom of the page): tap **Refresh** and keep the list for the report (see below).
2. **Effects > Impact**: Light, Medium, Heavy, Soft, Rigid. Do they feel clearly different and in that order of
   strength? Move the intensity slider and tap Medium again.
3. **Selection**, **Success**, **Warning**, **Error**: should feel like a light tick, a rising double tap, an even
   double tap and a sharp triple.
4. **Transient** with sharpness low and high, **Continuous** with a longer duration, then **Stop all** while it runs.
5. **Presets**: tap all 21 once. Name the ones that felt weak, wrong, too long or did nothing (see
   [PRESETS.md](PRESETS.md) for what each one should feel like). `heartbeat`, `explosion`, `rumble` and `charge` are
   the most telling.
6. **Pattern editor**: load a preset into the editor if the timeline is empty, tap **Play**, then add a transient and a continuous event and play again.
7. **Global**: turn **Haptics enabled** off (everything should stop), on again; set strength to about half and tap
   Heavy (should feel clearly weaker).

## 3. What to report

Comment on the issue ([#4](https://github.com/farisbasha/godot-haptics-pro/issues/4) for Android,
[#5](https://github.com/farisbasha/godot-haptics-pro/issues/5) for iOS) or open a
[Device report](https://github.com/farisbasha/godot-haptics-pro/issues/new?template=device_report.md). Please include:

- **Phone model** and **OS version** (for example Pixel 8, Android 15; iPhone 13, iOS 18.2).
- **Godot version** you exported with.
- **Capabilities output:** the whole list from the **Device capabilities** card (a screenshot is fine, or retype
  it). If you run your own game, `print(HapticsPro.capabilities())` gives the same data. The keys that matter most:
  `platform`, `backend`, `has_vibrator`, `amplitude_control`, `composition`, `core_haptics`, `native_patterns`.
  `backend` should be `android_native` or `ios_native`; if it says `handheld` or `none`, the native plugin did not
  load, which is the most important thing to tell us.
- **What felt right**, **what felt weak or wrong** and **what did nothing**, by button or preset name.
- Anything the app printed or showed that looks like an error (Android: `adb logcat -s godot`; iOS: the Xcode
  console). Lines mentioning `HapticsPro`, `haptics_error` or `native_error` are useful.

You do not need to be sure about the "right" feel: "Heavy and Rigid feel the same" is exactly the kind of note that
helps. Thank you!
