import json
from datetime import datetime, timezone

from fastapi import APIRouter, Depends, File, Form, HTTPException, Response, UploadFile
from sqlmodel import Session, select

from app.core.db import get_session
from app.models import Category, ClothingItem, Outfit
from app.schemas import ItemCreate, ItemOut, ItemPatch
from app.core.storage import Storage, get_storage

router = APIRouter(prefix="/items", tags=["items"])


def load(session: Session, item_id: str) -> ClothingItem:
    item = session.get(ClothingItem, item_id)
    if item is None:
        raise HTTPException(404, "item not found")
    return item


@router.post("", response_model=ItemOut, status_code=201)
def create_item(
    data: str = Form(...),
    image: UploadFile | None = File(None),
    session: Session = Depends(get_session),
    storage: Storage = Depends(get_storage),
):
    try:
        body = ItemCreate.model_validate(json.loads(data))
    except ValueError as e:
        raise HTTPException(422, str(e))
    item = ClothingItem(**body.model_dump())
    if image is not None:
        item.image_path = storage.save(image.file.read())
    session.add(item)
    session.commit()
    session.refresh(item)
    return item


@router.get("", response_model=list[ItemOut])
def list_items(category: Category | None = None, session: Session = Depends(get_session)):
    query = select(ClothingItem).order_by(ClothingItem.created_at)
    if category:
        query = query.where(ClothingItem.category == category)
    return session.exec(query).all()


@router.get("/{item_id}", response_model=ItemOut)
def get_item(item_id: str, session: Session = Depends(get_session)):
    return load(session, item_id)


@router.patch("/{item_id}", response_model=ItemOut)
def patch_item(item_id: str, body: ItemPatch, session: Session = Depends(get_session)):
    item = load(session, item_id)
    for key, value in body.model_dump(exclude_unset=True).items():
        setattr(item, key, value)
    item.updated_at = datetime.now(timezone.utc)
    session.add(item)
    session.commit()
    session.refresh(item)
    return item


@router.put("/{item_id}/image", response_model=ItemOut)
def replace_image(
    item_id: str,
    image: UploadFile = File(...),
    session: Session = Depends(get_session),
    storage: Storage = Depends(get_storage),
):
    item = load(session, item_id)
    if item.image_path:
        storage.delete(item.image_path)
    item.image_path = storage.save(image.file.read())
    item.updated_at = datetime.now(timezone.utc)
    session.add(item)
    session.commit()
    session.refresh(item)
    return item


@router.get("/{item_id}/image")
def get_image(item_id: str, session: Session = Depends(get_session), storage: Storage = Depends(get_storage)):
    item = load(session, item_id)
    if not item.image_path:
        raise HTTPException(404, "no image")
    return Response(storage.read(item.image_path), media_type="image/png")


@router.delete("/{item_id}", status_code=204)
def delete_item(item_id: str, session: Session = Depends(get_session), storage: Storage = Depends(get_storage)):
    item = load(session, item_id)
    if item.image_path:
        storage.delete(item.image_path)
    for outfit in session.exec(select(Outfit)).all():
        if item_id in outfit.item_ids:
            session.delete(outfit)
    session.delete(item)
    session.commit()
    return Response(status_code=204)
