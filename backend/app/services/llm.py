from functools import lru_cache

from fastapi import Depends
from langchain_anthropic import ChatAnthropic

from app.core.config import Settings, get_settings


@lru_cache
def _build(model: str, key: str, timeout: float) -> ChatAnthropic:
    return ChatAnthropic(model=model, api_key=key, timeout=timeout, max_retries=0, max_tokens=2048)


def get_llm(settings: Settings = Depends(get_settings)):
    if not settings.anthropic_api_key:
        return None
    return _build(settings.llm_model, settings.anthropic_api_key, settings.llm_timeout)
