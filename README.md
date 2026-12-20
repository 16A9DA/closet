# Closet

iOS wardrobe and outfit generator. SwiftUI app. Runs fully on the iPhone.

## Overview

Add clothes from a photo, a tag, a screenshot or a link. Closet stores them by category and builds outfits from what you own. Nothing is tuned to wardrobe size.

Features:

- Anchor mode. Tap one piece, get full outfits around it.
- Builder mode. Fill slots in any order. Each slot ranks your items by match. Surprise me fills the rest.
- Lookbook. Save and favorite outfits.
- Preview on me. Flat lay, or cutouts overlaid on your body photo using pose detection. Per slot swap. Sits behind a `VirtualTryOnService` protocol for a real try on model later.
- Weather. Build tab, Dress for today's weather. One time location fix, or a typed temperature. The app reads the forecast from Open-Meteo (no key), then the scorer favors outfits whose total warmth fits the temperature and adds a rain penalty when no outerwear.
- Buy or skip. Check a piece you are considering. Closet counts the new outfits it unlocks, flags near duplicates, and ranks generic ideas worth buying.
- Smart import. Tag photo OCR on device, screenshot with garment crop, product link via public Open Graph tags, plain item photo with cutout. Sources merge and every field stays editable.

How outfits are made:

1. A pure Python scorer applies the style rules. Neutrals and accents, formality spread, shoe and bottom pairing, silhouette, warmth, variety. Pair scores are cached and beam search keeps it under 200ms for 200+ items.
2. The scorer picks candidates. If a Claude key is set in Settings, Claude Haiku (`claude-haiku-5-5`) reranks them with structured output, the app validates the picks, retries once, then falls back to scorer order. The same key lets Claude read photos, tags, screenshots and link titles.
3. Slot ranking for builder mode is deterministic. No LLM call.

## Layout

- `ios/`: SwiftUI app, iOS 17+. Runs fully on the phone. `Engine/` holds the scorer, rules and buy logic. `API/Local.swift` holds the brain: suggest, forecast, link import. `API/Claude.swift` calls Claude from the phone. `project.yml` is the XcodeGen spec.

## Run

```
cd ios
xcodegen generate
open Closet.xcodeproj
```

Pick your iPhone, press Cmd+R. Sign with your personal team once. Items, outfits and photos are stored in the app's Documents folder. Network is used for the weather forecast, link import and Claude calls. The Claude key stays on the phone.

Re run `xcodegen generate` after adding Swift files.

## Scope

Built for personal use and run locally. No hosted deploy is planned. Fork it and build it with your own signing team.
