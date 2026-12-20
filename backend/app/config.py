from functools import lru_cache
from pydantic_settings import BaseSettings, SettingsConfigDict


class Settings(BaseSettings):
    model_config = SettingsConfigDict(env_file=".env", extra="ignore")

    api_token: str = "dev-token"
    anthropic_api_key: str = ""
    database_url: str = "sqlite:///./closet.db"
    storage_dir: str = "./data/images"
    llm_model: str = "claude-haiku-5-5"
    llm_timeout: float = 5.0


@lru_cache
def get_settings() -> Settings:
    return Settings()
