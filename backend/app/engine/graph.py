import json
from typing import Any, Callable, TypedDict

from langgraph.graph import END, StateGraph
from pydantic import BaseModel, Field

from app.engine import rules
from app.engine.scorer import REQUIRED, Scorer
from app.models import Mode
from app.schemas import SuggestedOutfit


class LLMPick(BaseModel):
    item_ids: list[str]
    title: str
    occasion: str
    reason: str = Field(description="at most 15 words")


class Rerank(BaseModel):
    picks: list[LLMPick]


class State(TypedDict, total=False):
    fixed_ids: list[str]
    occasion: str | None
    count: int
    items: list
    profile: dict
    candidates: list
    picks: list[LLMPick]
    ai_ranked: bool
    retried: bool
    valid: bool
    result: list[SuggestedOutfit]


SYSTEM = (
    "You are a menswear stylist. Choose the best outfits from the numbered candidates. "
    "Each pick must use only item ids from the wardrobe list, include every pinned id, and keep one item per slot. "
    "Give a short title, an occasion label, and a reason of at most 15 words. Respect the style profile. If weather is given, favor outfits that suit it."
)


def compact(item) -> dict:
    return {"id": item.id, "n": item.name, "c": item.category.value, "col": item.primary_color,
            "fit": item.fit.value, "f": item.formality, "w": item.warmth}


def default_occasion(items) -> str:
    avg = sum(i.formality for i in items) / len(items)
    return "evening" if avg >= 4 else "smart casual" if avg >= 3 else "casual"


def build_graph(load_items: Callable[[], list], load_profile: Callable[[], dict], llm: Any, weather=None):
    def load_wardrobe(state: State):
        return {"items": load_items(), "profile": load_profile()}

    def generate_candidates(state: State):
        scorer = Scorer(state["items"], weather)
        return {"candidates": scorer.generate(state["fixed_ids"], 15)}

    def llm_rerank(state: State):
        if llm is None or not state["candidates"]:
            return {"ai_ranked": False, "picks": []}
        used = {i.id: i for c in state["candidates"] for i in c.items}
        payload = {
            "pinned": state["fixed_ids"],
            "occasion": state.get("occasion"),
            "weather": weather.summary if weather else None,
            "style_profile": state["profile"],
            "want": state["count"],
            "wardrobe": [compact(i) for i in used.values()],
            "candidates": [c.ids for c in state["candidates"]],
        }
        try:
            chain = llm.with_structured_output(Rerank)
            out = chain.invoke([("system", SYSTEM), ("human", json.dumps(payload))])
        except Exception:
            return {"ai_ranked": False, "picks": [], "retried": True}
        return {"picks": out.picks[: state["count"]], "ai_ranked": True}

    def validate(state: State):
        picks = state.get("picks", [])
        if not state.get("ai_ranked"):
            return {"valid": False}
        by_id = {i.id: i for i in state["items"]}
        ok = bool(picks)
        for p in picks:
            items = [by_id.get(i) for i in p.item_ids]
            if any(i is None for i in items) or len({i.id for i in items}) != len(items):
                ok = False
                break
            cats = [i.category for i in items]
            if len(set(cats)) != len(cats) or not all(r in cats for r in REQUIRED):
                ok = False
                break
            if not set(state["fixed_ids"]) <= {i.id for i in items}:
                ok = False
                break
        return {"valid": ok}

    def route_after_rerank(state: State):
        return "validate" if state.get("ai_ranked") else "respond"

    def route_after_validate(state: State):
        if state["valid"]:
            return "respond"
        if not state.get("retried"):
            return "retry"
        return "respond"

    def mark_retry(state: State):
        return {"retried": True}

    def respond(state: State):
        scorer = Scorer(state["items"], weather)
        mode = Mode.anchor if state["fixed_ids"] else Mode.surprise
        if state.get("valid"):
            by_id = {i.id: i for i in state["items"]}
            out = []
            for p in state["picks"]:
                items = [by_id[i] for i in p.item_ids]
                out.append(SuggestedOutfit(item_ids=p.item_ids, mode=mode, title=p.title, occasion=p.occasion,
                                           reason=p.reason, score=round(scorer.score(items), 4)))
            return {"result": out, "ai_ranked": True}
        out = []
        for c in state.get("candidates", [])[: state["count"]]:
            anchor = c.items[0].name if state["fixed_ids"] else "Look"
            out.append(SuggestedOutfit(item_ids=c.ids, mode=mode, title=f"{anchor} look",
                                       occasion=state.get("occasion") or default_occasion(c.items),
                                       reason="Colors, formality and silhouette line up.", score=round(c.score, 4)))
        return {"result": out, "ai_ranked": False}

    g = StateGraph(State)
    g.add_node("load_wardrobe", load_wardrobe)
    g.add_node("generate_candidates", generate_candidates)
    g.add_node("llm_rerank", llm_rerank)
    g.add_node("validate", validate)
    g.add_node("mark_retry", mark_retry)
    g.add_node("respond", respond)
    g.set_entry_point("load_wardrobe")
    g.add_edge("load_wardrobe", "generate_candidates")
    g.add_edge("generate_candidates", "llm_rerank")
    g.add_conditional_edges("llm_rerank", route_after_rerank, {"validate": "validate", "respond": "respond"})
    g.add_conditional_edges("validate", route_after_validate, {"respond": "respond", "retry": "mark_retry"})
    g.add_edge("mark_retry", "llm_rerank")
    g.add_edge("respond", END)
    return g.compile()
