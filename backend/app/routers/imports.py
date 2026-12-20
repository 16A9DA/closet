from fastapi import APIRouter, Depends, File, Form, HTTPException, UploadFile

from app.services import analyze
from app.services.analyze import LinkError, LinkRequest, SuggestedFields
from app.services.llm import get_llm

router = APIRouter(tags=["import"])


def need_llm(llm):
    if llm is None:
        raise HTTPException(503, "llm not configured")
    return llm


def run(fn, *args):
    try:
        return fn(*args)
    except HTTPException:
        raise
    except Exception as e:
        raise HTTPException(502, f"analysis failed: {type(e).__name__}")


@router.post("/items/analyze", response_model=SuggestedFields)
def analyze_items(
    images: list[UploadFile] = File(default=[]),
    ocr_text: str = Form(""),
    llm=Depends(get_llm),
):
    need_llm(llm)
    if not images and not ocr_text.strip():
        raise HTTPException(422, "need images or ocr_text")
    blobs = [i.file.read() for i in images]
    return run(analyze.extract, llm, blobs, ocr_text, "Item photo and or clothing tag.")


@router.post("/import/screenshot", response_model=SuggestedFields)
def import_screenshot(image: UploadFile = File(...), llm=Depends(get_llm)):
    need_llm(llm)
    hint = "Screenshot of a product page, store app, or order confirmation. Include price if visible and the garment bbox."
    return run(analyze.extract, llm, [image.file.read()], "", hint)


@router.post("/import/link", response_model=SuggestedFields)
def import_link(body: LinkRequest, llm=Depends(get_llm)):
    try:
        tags = analyze.fetch_og(body.url)
    except LinkError:
        raise HTTPException(422, {"code": "need_screenshot", "message": "page blocked or has no public tags, share a screenshot instead"})
    title = tags.get("og:title", "")
    fields = SuggestedFields()
    if llm is not None and title:
        fields = run(analyze.extract_from_text, llm, f"Product title: {title}\nDescription: {tags.get('og:description', '')}")
    if not fields.name:
        fields.name = title
    fields.image_url = tags.get("og:image", "")
    return fields
