# Engine

- Scorer is pure Python. Rules: neutrals and accents, formality spread, shoe and bottom pairing, silhouette, warmth, variety.
- Pair scores cached. Beam search keeps 200+ items under 200ms.
- Rerank: LangGraph graph, Claude Haiku, structured output, one retry, fallback to scorer order. Result carries `ai_ranked`.
- Builder slot ranking is deterministic. No LLM.
- Weather: forecast from Open-Meteo. Scorer favors total warmth near temperature, rain penalty without outerwear.
- Buy or skip: counts new outfits unlocked, flags near duplicates, ranks generic ideas.
