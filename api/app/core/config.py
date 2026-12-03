"""Configuração da aplicação via variáveis de ambiente (pydantic-settings).

Sprint 1: DATABASE_URL, ENV.
Sprint 2: JWT_SECRET, JWT_EXPIRATION_MINUTES.
Sprint 3: NOSTR_RELAYS (lista configurável, sem hardcode). Sem Redis (ADR-0011).
"""

from functools import lru_cache

from pydantic import Field, model_validator
from pydantic_settings import BaseSettings, SettingsConfigDict


class Settings(BaseSettings):
    model_config = SettingsConfigDict(env_file=".env", extra="ignore")

    # Sprint 1
    database_url: str
    env: str = "development"

    # Sprint 2
    jwt_secret: str = "change-me"
    jwt_expiration_minutes: int = 30
    jwt_refresh_expiration_days: int = 7
    jwt_algorithm: str = "HS256"

    @model_validator(mode="after")
    def require_non_development_jwt_secret(self) -> "Settings":
        if self.env.strip().lower() not in {"development", "testing"}:
            secret = self.jwt_secret.strip()
            if len(secret) < 32 or secret.casefold() == "change-me":
                raise ValueError(
                    "JWT_SECRET must contain at least 32 non-placeholder characters "
                    "outside development and testing."
                )
        return self

    # BE-02 — origens liberadas no CORS (Flutter web em localhost:<porta qualquer>)
    cors_origin_regex: str = r"^https?://(localhost|127\.0\.0\.1)(:\d+)?$"

    # Sprint 3 — relays NOSTR (ADR-0007); worker sem Redis (ADR-0011)
    nostr_relays: str | None = None
    # BE-08 — tempo máximo de espera por mensagem do relay e novas tentativas
    nostr_relay_timeout_seconds: float = 10.0
    nostr_relay_max_retries: int = 3
    # BE-09 — intervalo do worker de sincronização (ADR-0011)
    nostr_sync_interval_seconds: int = Field(default=300, ge=10)
    # OPS-08 — nível dos logs JSON da API e do worker
    log_level: str = Field(default="INFO", pattern=r"(?i)^(DEBUG|INFO|WARNING|ERROR)$")

    # ADR-0012 — URL pública da API: domínio do NIP-05 e base das URLs de foto
    public_base_url: str = "http://localhost:8000"
    # ADR-0012 — onde as fotos ficam em disco (no staging, um volume persistente)
    media_dir: str = "media"

    # OPS-05 — rate limiting (RNF-03): texto no formato da biblioteca `limits`
    rate_limit_enabled: bool = True
    rate_limit_auth: str = "10/minute"
    rate_limit_social: str = "120/minute"

    @property
    def nostr_relay_urls(self) -> list[str]:
        """`NOSTR_RELAYS` (separados por vírgula) → lista sem vazios nem repetidos."""
        urls: list[str] = []
        for raw in (self.nostr_relays or "").split(","):
            url = raw.strip()
            if url and url not in urls:
                urls.append(url)
        return urls


@lru_cache
def get_settings() -> Settings:
    # Required settings are loaded from environment variables by BaseSettings
    return Settings()  # type: ignore[call-arg]
