<p align="center">
  <img src="assets/logo.png" alt="Closet logo" width="160" />
</p>

<h1 align="center">Closet</h1>

<p align="center">
  iOS wardrobe and outfit generator. Runs fully on your iPhone.
</p>

<p align="center">
  Source available. All rights reserved.
</p>

<p align="center">
  <a href="assets/demo.mp4">
    <img src="assets/demo-poster.jpg" alt="Closet launch video. Click to play." width="260" />
  </a>
  <br />
  <sub>Launch video, 22 seconds. Click the poster to play.</sub>
</p>

## Overview

Add clothes from a photo, a tag, a screenshot or a link. Closet stores them by category and builds outfits from what you own. Nothing is tuned to wardrobe size.

Platform: iOS 17+. UI: SwiftUI. Project generation: XcodeGen. No backend, no account, no hosted service.

## Features

| Feature | What it does |
| --- | --- |
| Outfits tab | Filter your pieces, tap one, see outfits built around it. Go back to pick another. |
| Lookbook | Save and favorite outfits. |
| Preview on me | Flat lay, or cutouts overlaid on your body photo using pose detection. Per slot swap. Sits behind the `VirtualTryOnService` protocol so a real try on model can replace it later. |
| Weather | Dress for today's weather. One time location fix, or a typed temperature. Forecast comes from Open-Meteo (no key). |
| Buy or skip | Check a piece you are considering. Closet counts the new outfits it unlocks and flags near duplicates. |
| Smart import | Tag photo OCR on device. Screenshot with garment crop. Product link via public Open Graph tags. Plain item photo with cutout. Sources merge and every field stays editable. |

## How outfits are made

1. The scorer applies style rules: neutrals and accents, formality spread, shoe and bottom pairing, silhouette, warmth, variety. Pair scores are cached and beam search keeps generation fast on 200+ items.
2. Weather feeds the scorer. It favors outfits whose total warmth fits the temperature and adds a rain penalty when there is no outerwear.
3. The scorer picks candidates. If a Claude key is set in Settings, Claude Haiku (`claude-haiku-5-5`) reranks them with structured output. The app validates the picks, retries once, then falls back to scorer order.
4. Slot ranking in builder mode is deterministic. No LLM call.

The scorer is deterministic and always works. The LLM is optional and only reranks.

## Project layout

```
ios/
  project.yml                 XcodeGen spec
  Sources/Closet/
    App/                      App entry, Theme
    API/Local.swift           Suggest, forecast, link import
    API/Claude.swift          Claude calls from the phone
    Engine/                   Scorer.swift, Rules.swift, Buy.swift
    Models/                   Data models
    Services/                 Store, ImageStore, Location, Vision, TryOn
    Views/                    SwiftUI screens
assets/                       Logo and launch video
```

## Install

Requirements:

- macOS with Xcode 15 or newer
- [XcodeGen](https://github.com/yonaskolb/XcodeGen) (`brew install xcodegen`)
- An iPhone on iOS 17 or newer
- An Apple ID for personal team signing

Steps:

```
cd ios
xcodegen generate
open Closet.xcodeproj
```

Pick your iPhone and press Cmd+R. Sign with your personal team once. Set your own team under `DEVELOPMENT_TEAM` in `ios/project.yml` if the build asks for it.

Re run `xcodegen generate` after adding Swift files.

## Configuration

Claude is optional. Open Settings in the app and paste an Anthropic API key to enable rerank and photo, tag, screenshot and link reading. Without a key, everything else works.

## Privacy

- Items, outfits and photos are stored in the app's Documents folder on the phone.
- The Claude key stays on the phone.
- Network use is limited to the weather forecast, link import and Claude calls.
- Nothing is sent to a server owned by this project.

## Assets

- Logo: original hanger mark drawn for this project in `assets/logo.svg`. It uses plain geometric shapes and no third party artwork or fonts. The same mark is the app icon in `ios/Sources/Closet/Assets.xcassets`.
- Launch video: built with HyperFrames. Sound effects are from [Kenney](https://kenney.nl/) (CC0). The video has no music track.
## Scope

Built for personal use and run locally. No hosted deploy is planned. Fork it and build it with your own signing team.

## Limits

- Needs a real iPhone for camera, pose detection and location.
- Forecast needs network. A typed temperature works offline.
- Link import reads public Open Graph tags only. Pages that hide them import less.
- Outfit scores are style heuristics, not fashion advice.

## Contributing

Issues and suggestions are welcome. Pull requests are not accepted unless agreed in an issue first.

## License

Copyright (c) 2026 Rayyan Ahmed. All rights reserved.

The source is public so you can read and learn from it. Reading is the only permission granted. See `LICENSE`.

## Credits

Weather data: Open-Meteo. Sound effects in the launch video: Kenney (CC0). Third party data keeps its own license.
