# Closet

iOS wardrobe and outfit generator. SwiftUI app with a Python backend.

## Overview

Add clothes from a photo, a tag, a screenshot or a link. Closet stores them by category and builds outfits from what you own. Two modes: anchor (pick one piece, get full outfits) and builder (fill slots in any order, each slot ranked by match). A deterministic scorer does the matching. LangGraph and Claude Haiku rerank and explain the results.

## Layout

- `backend/`: FastAPI, SQLModel, LangGraph. Tests in `backend/tests`.
- `ios/`: SwiftUI app. `project.yml` is the XcodeGen spec. `ios/seed` holds the sample cutouts.

## Backend

```
cd backend
cp .env.example .env
uv run uvicorn app.main:app --reload --reload-dir app --host 0.0.0.0 --port 8000
uv run pytest
```

Set `ANTHROPIC_API_KEY` and `API_TOKEN` in `backend/.env`. Without a key the outfit endpoints fall back to scorer ranking, and analyze and import return 503.

## iOS

```
cd ios
xcodegen generate
open Closet.xcodeproj
```

Run on an iOS 17+ simulator. Open Settings, set the backend URL and token, tap Save and test connection, then Load sample wardrobe. On a real iPhone use your Mac's LAN IP as the base URL.

## API

All routes need `Authorization: Bearer <API_TOKEN>` except `/health`.

- `POST /items`, `GET /items?category=`, `GET /items/{id}`, `PATCH /items/{id}`, `DELETE /items/{id}`, `GET /items/{id}/image`
- `POST /items/analyze`, `POST /import/screenshot`, `POST /import/link`
- `POST /outfits/suggest`, `POST /outfits/rank-slot`
- `GET /outfits`, `POST /outfits`, `PATCH /outfits/{id}/favorite`, `DELETE /outfits/{id}`
- `GET /style-profile`, `PUT /style-profile`
