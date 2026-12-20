# Closet

iOS wardrobe and outfit generator. SwiftUI app, FastAPI backend.

## Where things live

| Path | Job |
| --- | --- |
| `backend/app/engine/` | Scorer, rules, colors, weather, buy logic, LangGraph rerank (`graph.py`). |
| `backend/app/routers/` | HTTP routes: items, outfits, buy, imports. |
| `backend/tests/` | pytest. Run `cd backend && uv run pytest`. |
| `ios/Sources/Closet/` | SwiftUI app: API, App, Models, Services, Views. |
| `ios/project.yml` | XcodeGen spec. Re run `xcodegen generate` after adding Swift files. |
| `docs/reference/` | Stable facts. Read before changing engine behavior. |
| `docs/work/` | Plans and drafts. Gitignored. |

## Route by task

- Change outfit scoring: `backend/app/engine/scorer.py`, `rules.py`, then `docs/reference/engine.md`.
- Add endpoint: `backend/app/routers/`, schema in `backend/app/schemas.py`, test in `backend/tests/`.
- Add screen: `ios/Sources/Closet/Views/`, call API through `API/APIClient.swift`.
- Setup and run commands: `README.md`.

## Rules

- Scorer is deterministic. LLM only reranks top candidates, never required.
- Secrets stay in `backend/.env`. Never commit.
