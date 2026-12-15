# Changelog

## 0.1.0 (unreleased)
- GDScript core: `HapticsPro` autoload with impact / selection / notify / transient / continuous / patterns /
  presets / AHAP, global enable + strength scale, rate limiter, capabilities, signals.
- Portable pattern format (`haptics_pro.pattern` JSON + `HapticPattern` resource) with parameter curves.
- 21 presets.
- Pure-GDScript converters: pattern -> Android waveform / composition / one-shot, pattern <-> AHAP.
- Backends: web (Vibration API), mobile fallback (`Input.vibrate_handheld`), gamepad rumble, recording (tests),
  and bridges for the native iOS (`HapticsProIOS`) and Android (`HapticsProAndroid`) plugins.
- Android plugin v2 export plugin (AAR + VIBRATE permission).
- Demo project with pattern editor; headless unit and layout tests.
