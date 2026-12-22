# Preset gallery

The 21 built-in presets, as defined in `addons/haptics_pro/presets.gd`. Play one by name through the preset API (see section 3 of [API.md](API.md)).

Intensity and sharpness run from 0 to 1. A transient is a short tap at one moment; a continuous event lasts for the stated duration. Nine presets also carry a semantic hint: where a backend has a native call for that hint (for example `notify:0` maps to the iOS success notification feedback), the native call is used instead of the pattern.

| Preset | What it feels like | Events | Intensity | Sharpness | Hint |
| --- | --- | --- | --- | --- | --- |
| `tick` | A light, crisp tick, like a picker detent | 1 transient | 0.45 | 0.9 | `selection` |
| `tap` | A plain medium tap | 1 transient | 0.7 | 0.6 | `impact:0` |
| `pop` | A strong pop | 1 transient | 1.0 | 0.75 | `impact:1` |
| `click` | A strong, maximally sharp click | 1 transient | 0.9 | 1.0 | `impact:4` |
| `thud` | A deep thud with a short rumble under it | 1 transient + 0.08 s continuous | 1.0, then 0.6 | 0.1 | `impact:2` |
| `soft` | A gentle, dull tap | 1 transient | 0.6 | 0.15 | `impact:3` |
| `double` | Two equal taps | 2 transients, 0.09 s apart | 0.9 | 0.7 | — |
| `triple` | Three equal taps | 3 transients at 0, 0.08 and 0.16 s | 0.85 | 0.7 | — |
| `purr` | A soft pulsing purr | 0.6 s continuous with an intensity curve pulsing between 0.7 and 1.0 | 0.45 base | 0.1 | — |
| `rumble` | A deep rumble that fades out | 0.5 s continuous, intensity curve 1.0 → 0.2 | 1.0 | 0.05 | — |
| `buzz` | A short, sharp buzz | 0.25 s continuous | 0.8 | 0.8 | — |
| `heartbeat` | Two heartbeats, each a strong thump and a softer one | 2 beats 0.8 s apart, each 2 transients 0.16 s apart | 1.0, then 0.7 | 0.3, then 0.2 | — |
| `success` | Two taps rising to full strength | 2 transients, 0.1 s apart | 0.6 → 1.0 | 0.6 → 0.8 | `notify:0` |
| `warning` | Two equal warning taps | 2 transients, 0.15 s apart | 0.9 | 0.5 | `notify:1` |
| `error` | Three strong, dull error taps | 3 transients at 0, 0.08 and 0.16 s | 1.0 | 0.2 | `notify:2` |
| `ramp_up` | A swell from nothing to full strength | 0.4 s continuous, intensity curve 0.0 → 1.0 | up to 1.0 | 0.5 | — |
| `ramp_down` | A swell that dies away to nothing | 0.4 s continuous, intensity curve 1.0 → 0.0 | from 1.0 | 0.5 | — |
| `explosion` | A blast followed by a long decaying rumble | 1 transient + 0.7 s continuous with a decaying intensity curve | 1.0 | 0.4, then 0.1 | — |
| `coin` | A bright two-note coin pickup | 2 transients, 0.06 s apart | 0.6 → 1.0 | 1.0 | — |
| `land` | A landing thump with a short settle | 1 transient + 0.05 s continuous | 0.9, then 0.5 | 0.2, then 0.1 | — |
| `charge` | A charge-up that grows stronger and sharper, ending in a snap | 0.8 s continuous with rising intensity and sharpness curves + 1 transient at 0.8 s | 0.1 → 1.0 | 0.0 → 0.6, then 1.0 | — |
