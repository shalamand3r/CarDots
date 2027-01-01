# CarDots 🚗
### Native Vehicle Motion Cues for iOS 15, 16 and 17!

CarDots brings iOS 18's **Vehicle Motion Cues** to older versions of iOS: dots on your screen that move with the car, to help with motion sickness.

---

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="CarDotsIconDark.webp">
    <img src="CarDotsIconLight.webp" width="280" alt="CarDots icon" style="border-radius: 18px;">
  </picture>
</p>

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="Screenshots/dots-dark.webp">
    <img src="Screenshots/dots-light.webp" width="30%" alt="Dots on the Home Screen">
  </picture>
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="Screenshots/settings-dark.webp">
    <img src="Screenshots/settings-light.webp" width="30%" alt="Show Vehicle Motion Cues in Settings">
  </picture>
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="Screenshots/welcome-dark.webp">
    <img src="Screenshots/welcome-light.webp" width="30%" alt="Vehicle Motion Cues welcome page">
  </picture>
</p>

---

## Compatibility

Supports **rootless jailbreaks** on iOS 15.0 and later (`arm64` / `arm64e`). Tested on **iOS 17.0 with Dopamine** and the iOS 15.5 / 16.4 / 17.0 simulators.

Download from **[Releases](https://github.com/shalamand3r/CarDots/releases)** or **[Add my Sileo Repo](https://shalamand3r.github.io)**

---

## What it does

- **Exact port from iOS 18:** same motion model, filters, limits, timing, and dot sizing as iOS 18.6.2, not a guess.
- **Shows up on anything:** dots invert what is behind them, across every app, in landscape, and on the Lock Screen.
- **Automatic drive detection:** uses iOS's driving detection. (iOS 15, 16 and 17 lack the exact signal iOS 18 uses, so start and stop timing can differ slightly.)
- **iOS 18 banner:** shows in the Dynamic Island, or as the system pill on iPhones without one, with an ✕ button to turn it off for the current drive.
- **Your language:** uses iOS 18's own words in all of its languages.
- **Stays out of the way:** touches pass straight through the dots, and they don't appear in screenshots.

---

## Settings

Lives in the same place as iOS 18: **Settings → Accessibility → Motion → Show Vehicle Motion Cues**.

- **On:** dots stay on until you turn them off
- **Automatic** (default): dots show while you're in a vehicle
- **Off**

The first time you turn it on, iOS 18's welcome pages explain how it works. Tap **Learn more…** to view them again.

---

## Build

Needs [Theos](https://theos.dev) and an iOS 16.5 SDK.

```sh
gmake package
```

To run the motion model tests:

```sh
clang -Wall -o /tmp/ModelTest Tests/ModelTest.c CarDotsModel.c && /tmp/ModelTest
```

---

<p align="center">
  <a href="https://github.com/shalamand3r/CarDots/releases"><img src="https://img.shields.io/github/downloads/shalamand3r/CarDots/total?style=plastic&logo=github&label=Downloads&color=c174ff"></a>
  <a href="https://ko-fi.com/shalamand3r"><img src="https://img.shields.io/badge/Support%20me-ff5e5b?style=plastic&logo=kofi&labelColor=555" alt="Support me on Ko-fi"></a>
</p>
