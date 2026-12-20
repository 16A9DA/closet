from fastapi import APIRouter, Depends, HTTPException, Response
from sqlalchemy import func
from sqlmodel import Session, select

from app.core.db import get_session
from app.engine.graph import build_graph
from app.engine.scorer import Scorer
from app.services.llm import get_llm
from app.models import ClothingItem, Outfit, StyleProfile
from app.engine.weather import Weather
from app.schemas import (OutfitIn, OutfitOut, RankedItem, RankSlotIn, StyleProfileIn, SuggestIn, SuggestOut,
                         WeatherInfo, WeatherIn, WeatherSuggestOut)
from app.services.forecast import get_weather_fetcher
from app.services.cache import suggest_cache

router = APIRouter(tags=["outfits"])


def wardrobe_version(session: Session) -> str:
    count, latest = session.exec(select(func.count(ClothingItem.id), func.max(ClothingItem.updated_at))).one()
    return f"{count}:{latest}"


def profile_dict(session: Session) -> dict:
    p = session.get(StyleProfile, 1)
    if p is None:
        return {"preferred_fits": [], "favorite_colors": [], "occasions": []}
    return {"preferred_fits": p.preferred_fits, "favorite_colors": p.favorite_colors, "occasions": p.occasions}


def scorer_for(session: Session) -> Scorer:
    return Scorer(session.exec(select(ClothingItem)).all())


def run_suggest(session, llm, fixed_ids, occasion, count, weather=None) -> SuggestOut:
    profile = profile_dict(session)
    key = (tuple(sorted(fixed_ids)), occasion, count, wardrobe_version(session), str(profile), weather.key() if weather else None)
    cached = suggest_cache.get(key)
    if cached is not None:
        return cached
    try:
        scorer_for(session).validate_fixed(fixed_ids)
    except KeyError as e:
        raise HTTPException(404, f"item not found: {e.args[0]}")
    except ValueError as e:
        raise HTTPException(422, str(e))
    graph = build_graph(lambda: session.exec(select(ClothingItem)).all(), lambda: profile, llm, weather)
    state = graph.invoke({"fixed_ids": fixed_ids, "occasion": occasion, "count": count})
    out = SuggestOut(outfits=state["result"], ai_ranked=state["ai_ranked"])
    if out.outfits:
        suggest_cache.put(key, out)
    return out


@router.post("/outfits/suggest", response_model=SuggestOut)
def suggest(body: SuggestIn, session: Session = Depends(get_session), llm=Depends(get_llm)):
    return run_suggest(session, llm, body.fixed_item_ids, body.occasion, body.count)


@router.post("/outfits/weather", response_model=WeatherSuggestOut)
def weather_suggest(body: WeatherIn, session: Session = Depends(get_session), llm=Depends(get_llm), fetcher=Depends(get_weather_fetcher)):
    if body.temp_c is not None:
        weather = Weather(temp_c=body.temp_c, rain_chance=body.rain_chance)
    elif body.lat is not None and body.lon is not None:
        weather = fetcher(body.lat, body.lon)
    else:
        raise HTTPException(422, "need lat and lon, or temp_c")
    out = run_suggest(session, llm, body.fixed_item_ids, body.occasion, body.count, weather)
    info = WeatherInfo(temp_c=weather.temp_c, rain_chance=weather.rain_chance, summary=weather.summary, target_warmth=weather.target)
    return WeatherSuggestOut(outfits=out.outfits, ai_ranked=out.ai_ranked, weather=info)


@router.post("/outfits/rank-slot", response_model=list[RankedItem])
def rank_slot(body: RankSlotIn, session: Session = Depends(get_session)):
    try:
        ranked = scorer_for(session).rank_slot(body.slot, body.fixed_item_ids)
    except KeyError as e:
        raise HTTPException(404, f"item not found: {e.args[0]}")
    except ValueError as e:
        raise HTTPException(422, str(e))
    return [RankedItem(item_id=i.id, score=round(s, 4)) for i, s in ranked]


@router.get("/outfits", response_model=list[OutfitOut])
def list_outfits(session: Session = Depends(get_session)):
    return session.exec(select(Outfit).order_by(Outfit.created_at.desc())).all()


@router.post("/outfits", response_model=OutfitOut, status_code=201)
def save_outfit(body: OutfitIn, session: Session = Depends(get_session)):
    known = {i for i in session.exec(select(ClothingItem.id)).all()}
    missing = [i for i in body.item_ids if i not in known]
    if missing:
        raise HTTPException(404, f"item not found: {missing[0]}")
    outfit = Outfit(**body.model_dump())
    session.add(outfit)
    session.commit()
    session.refresh(outfit)
    return outfit


@router.patch("/outfits/{outfit_id}/favorite", response_model=OutfitOut)
def toggle_favorite(outfit_id: str, session: Session = Depends(get_session)):
    outfit = session.get(Outfit, outfit_id)
    if outfit is None:
        raise HTTPException(404, "outfit not found")
    outfit.is_favorite = not outfit.is_favorite
    session.add(outfit)
    session.commit()
    session.refresh(outfit)
    return outfit


@router.delete("/outfits/{outfit_id}", status_code=204)
def delete_outfit(outfit_id: str, session: Session = Depends(get_session)):
    outfit = session.get(Outfit, outfit_id)
    if outfit is None:
        raise HTTPException(404, "outfit not found")
    session.delete(outfit)
    session.commit()
    return Response(status_code=204)


@router.get("/style-profile", response_model=StyleProfileIn)
def get_profile(session: Session = Depends(get_session)):
    return profile_dict(session)


@router.put("/style-profile", response_model=StyleProfileIn)
def put_profile(body: StyleProfileIn, session: Session = Depends(get_session)):
    profile = session.get(StyleProfile, 1) or StyleProfile(id=1)
    for k, v in body.model_dump().items():
        setattr(profile, k, v)
    session.add(profile)
    session.commit()
    return profile_dict(session)
