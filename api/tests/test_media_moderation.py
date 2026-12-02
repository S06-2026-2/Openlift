"""IA-01 — a foto passa pelo agente de moderação antes de ganhar URL pública.

`block` → 422 `inappropriate_content` com o motivo e nada salvo; `review`
salva e registra; o agente recebe a versão recodificada (sem EXIF/GPS) e a
legenda."""

import io
from collections.abc import Generator
from pathlib import Path

import pytest
from fastapi.testclient import TestClient
from moderation_helpers import FakeModerator, use_moderator
from PIL import Image
from sqlalchemy import select
from sqlalchemy.orm import Session

from app.api.v1.media import get_media_dir
from app.core.config import get_settings
from app.domain.models.media import Media
from app.domain.models.moderation_log import ModerationLog
from app.main import app

UPLOAD = "/api/v1/media"
GPS_IFD = 0x8825


@pytest.fixture()
def media_dir(tmp_path: Path) -> Generator[Path, None, None]:
    app.dependency_overrides[get_media_dir] = lambda: tmp_path
    yield tmp_path
    app.dependency_overrides.pop(get_media_dir, None)


@pytest.fixture()
def fake() -> Generator[FakeModerator, None, None]:
    moderator = FakeModerator()
    with use_moderator(moderator):
        yield moderator


def _jpeg_with_gps() -> bytes:
    exif = Image.Exif()
    exif[GPS_IFD] = {1: "S", 2: (22.0, 54.0, 30.0)}
    output = io.BytesIO()
    Image.new("RGB", (64, 48), (255, 106, 43)).save(output, format="JPEG", exif=exif.tobytes())
    return output.getvalue()


def _upload(client: TestClient, headers: dict, caption: str | None = None):
    data = {"caption": caption} if caption is not None else None
    return client.post(
        UPLOAD,
        files={"file": ("foto.jpg", _jpeg_with_gps(), "image/jpeg")},
        data=data,
        headers=headers,
    )


def test_foto_impropria_e_recusada_e_nada_e_salvo(
    client: TestClient,
    auth_headers: dict,
    media_dir: Path,
    fake: FakeModerator,
    db_session: Session,
) -> None:
    fake.decision, fake.categories, fake.reason = "block", ["nudity"], "A foto mostra nudez."

    response = _upload(client, auth_headers)

    assert response.status_code == 422
    assert response.json() == {"detail": "A foto mostra nudez.", "code": "inappropriate_content"}
    assert list(media_dir.iterdir()) == []
    assert db_session.scalars(select(Media)).all() == []
    log = db_session.scalars(select(ModerationLog)).one()
    assert (log.content_type, log.decision, log.categories) == ("image", "block", "nudity")
    assert log.media_id is None


def test_foto_aprovada_e_salva_e_registrada(
    client: TestClient,
    auth_headers: dict,
    media_dir: Path,
    fake: FakeModerator,
    db_session: Session,
) -> None:
    response = _upload(client, auth_headers, caption="Treino de peito pago")

    assert response.status_code == 201
    media = db_session.scalars(select(Media)).one()
    log = db_session.scalars(select(ModerationLog)).one()
    assert (log.decision, log.media_id, log.source) == ("approve", media.id, "fake-model")


def test_review_publica_e_fica_registrado_para_revisao(
    client: TestClient,
    auth_headers: dict,
    media_dir: Path,
    fake: FakeModerator,
    db_session: Session,
) -> None:
    fake.decision, fake.categories, fake.reason = "review", ["sexual"], "Caso limítrofe."

    response = _upload(client, auth_headers)

    assert response.status_code == 201
    log = db_session.scalars(select(ModerationLog)).one()
    assert log.decision == "review"
    assert log.media_id == db_session.scalars(select(Media)).one().id


def test_agente_recebe_a_foto_recodificada_sem_gps_e_a_legenda(
    client: TestClient, auth_headers: dict, media_dir: Path, fake: FakeModerator
) -> None:
    _upload(client, auth_headers, caption="Antes e depois")

    call = fake.calls[0]
    assert call.text == "Antes e depois"
    assert call.image_mime == "image/webp"
    assert call.context.content_type == "image"
    assert call.image is not None
    with Image.open(io.BytesIO(call.image)) as sent:
        assert sent.format == "WEBP"
        assert GPS_IFD not in sent.getexif()


def test_arquivo_invalido_nem_chega_no_agente(
    client: TestClient, auth_headers: dict, media_dir: Path, fake: FakeModerator
) -> None:
    response = client.post(
        UPLOAD, files={"file": ("x.jpg", b"nao e foto", "image/jpeg")}, headers=auth_headers
    )

    assert response.status_code == 415
    assert fake.calls == []


def test_agente_quebrado_nao_impede_o_upload(
    client: TestClient,
    auth_headers: dict,
    media_dir: Path,
    fake: FakeModerator,
    db_session: Session,
) -> None:
    fake.error = TimeoutError("provedor travou")

    response = _upload(client, auth_headers)

    assert response.status_code == 201
    log = db_session.scalars(select(ModerationLog)).one()
    assert (log.decision, log.source) == ("review", "fallback")


def test_legenda_longa_demais_e_recusada(
    client: TestClient, auth_headers: dict, media_dir: Path, fake: FakeModerator
) -> None:
    response = _upload(client, auth_headers, caption="x" * 2001)

    assert response.status_code == 422
    assert fake.calls == []


def test_limite_de_fotos_por_usuario(
    client: TestClient, auth_headers: dict, media_dir: Path, fake: FakeModerator
) -> None:
    settings = get_settings()
    original = settings.rate_limit_moderation
    settings.rate_limit_moderation = "1/minute"
    try:
        assert _upload(client, auth_headers).status_code == 201
        response = _upload(client, auth_headers)
    finally:
        settings.rate_limit_moderation = original

    assert response.status_code == 429
    assert len(fake.calls) == 1
