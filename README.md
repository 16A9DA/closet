# Closet

iOS wardrobe and outfit generator. SwiftUI app with a Python backend.

## Overview

Add clothes from a photo, a tag, a screenshot or a link. Closet stores them by category and builds outfits from what you own. Nothing is tuned to wardrobe size.

Features:

- Anchor mode. Tap one piece, get full outfits around it.
- Builder mode. Fill slots in any order. Each slot ranks your items by match. Surprise me fills the rest.
- Lookbook. Save and favorite outfits.
- Preview on me. Flat lay, or cutouts overlaid on your body photo using pose detection. Per slot swap. Sits behind a `VirtualTryOnService` protocol for a real try on model later.
- Weather. Build tab, Dress for today's weather. One time location fix, or a typed temperature. Backend reads the forecast from Open-Meteo (no key), then the scorer favors outfits whose total warmth fits the temperature and adds a rain penalty when no outerwear.
- Buy or skip. Check a piece you are considering. Closet counts the new outfits it unlocks, flags near duplicates, and ranks generic ideas worth buying.
- Smart import. Tag photo OCR on device, screenshot with garment crop, product link via public Open Graph tags, plain item photo with cutout. Sources merge and every field stays editable.

How outfits are made:

1. A pure Python scorer applies the style rules. Neutrals and accents, formality spread, shoe and bottom pairing, silhouette, warmth, variety. Pair scores are cached and beam search keeps it under 200ms for 200+ items.
2. A LangGraph graph reranks the top candidates with Claude Haiku (`claude-haiku-5-5`) using structured output. It validates the picks, retries once, then falls back to scorer order. Results carry `ai_ranked` so the app knows.
3. Slot ranking for builder mode is deterministic. No LLM call.

## Layout

- `backend/`: FastAPI, SQLModel, LangGraph. Tests in `backend/tests`.
- `ios/`: SwiftUI app, iOS 17+. `project.yml` is the XcodeGen spec. `ios/seed` holds sample cutouts.

## Backend

```
cd backend
cp .env.example .env
uv run uvicorn app.main:app --reload --reload-dir app --host 0.0.0.0 --port 8000
uv run pytest
```

Settings in `backend/.env`:

- `ANTHROPIC_API_KEY`. Stays on the backend only. Without it, outfit endpoints use scorer ranking, and analyze and import return 503.
- `API_TOKEN`. Optional. Empty means no auth, fine for local dev. If set, every route except `/health` needs `Authorization: Bearer <API_TOKEN>`.
- `DATABASE_URL`. SQLite by default. Any SQLAlchemy URL works.
- `STORAGE_DIR`. Local image folder. Storage sits behind an interface, so S3 or Azure Blob can replace it.

## iOS

```
cd ios
xcodegen generate
open Closet.xcodeproj
```

Run on an iOS 17+ simulator. Open Settings, set the backend URL, tap Save and test connection, then Load sample wardrobe. The simulator reaches the backend at `http://localhost:8000`. On a real iPhone use your Mac's LAN IP as the base URL. The Share Extension needs a signing team to use its app group.

Re run `xcodegen generate` after adding Swift files.

## API

- Items: `POST /items`, `GET /items?category=`, `GET /items/{id}`, `PATCH /items/{id}`, `DELETE /items/{id}`, `GET /items/{id}/image`. Deleting an item also deletes saved outfits that use it.
- Import: `POST /items/analyze`, `POST /import/screenshot`, `POST /import/link`
- Outfits: `POST /outfits/suggest`, `POST /outfits/rank-slot`
- Lookbook: `GET /outfits`, `POST /outfits`, `PATCH /outfits/{id}/favorite`, `DELETE /outfits/{id}`
- Profile: `GET /style-profile`, `PUT /style-profile`
- Weather: `POST /outfits/weather`
- Buy or skip: `POST /buy/evaluate`, `GET /buy/ideas`
- Health: `GET /health`

## Scope

Built for personal use and run locally. No hosted deploy is planned. Fork it and run the backend on your own machine with your own `ANTHROPIC_API_KEY`.
