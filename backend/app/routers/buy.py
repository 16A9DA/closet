from fastapi import APIRouter, Depends
from sqlmodel import Session, select

from app.core.db import get_session
from app.engine import buy
from app.models import ClothingItem
from app.schemas import BuyIdeas, BuyResult, ItemCreate

router = APIRouter(prefix="/buy", tags=["buy"])


@router.post("/evaluate", response_model=BuyResult)
def evaluate(body: ItemCreate, session: Session = Depends(get_session)):
    items = session.exec(select(ClothingItem)).all()
    cand = ClothingItem(id="candidate", **body.model_dump())
    return buy.evaluate(items, cand)


@router.get("/ideas", response_model=BuyIdeas)
def ideas(session: Session = Depends(get_session)):
    return buy.ideas(session.exec(select(ClothingItem)).all())
