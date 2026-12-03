"""Sessao do app: com `jwt_expire_minutes = 0` o login nao expira.

O celular da pessoa repassa as quedas sem ninguem mexer nele; se a sessao
vencesse, os alertas ficariam presos na fila ate um novo login.
"""
from __future__ import annotations

from datetime import datetime, timedelta, timezone

import jwt
import pytest

from app import security


@pytest.fixture
def validade(monkeypatch):
    def definir(minutos: int) -> None:
        monkeypatch.setattr(security.settings, "jwt_expire_minutes", minutos)

    return definir


def _token_antigo(dias_atras: int, secret: str | None = None) -> str:
    """Token emitido com a regra antiga (7 dias), ja vencido."""
    emitido = datetime.now(timezone.utc) - timedelta(days=dias_atras)
    return jwt.encode(
        {"sub": "u1", "iat": emitido, "exp": emitido + timedelta(days=7)},
        secret or security.settings.jwt_secret,
        algorithm=security.settings.jwt_algorithm,
    )


def test_sessao_permanente_nao_grava_validade(validade):
    validade(0)
    token = security.create_access_token("u1")
    payload = jwt.decode(token, options={"verify_signature": False})
    assert "exp" not in payload
    assert security.decode_access_token(token) == "u1"


def test_sessao_permanente_aceita_token_antigo_vencido(validade):
    validade(0)
    assert security.decode_access_token(_token_antigo(dias_atras=30)) == "u1"


def test_assinatura_continua_conferida(validade):
    validade(0)
    forjado = _token_antigo(dias_atras=1, secret="outra-chave")
    assert security.decode_access_token(forjado) is None


def test_com_validade_o_token_vencido_e_recusado(validade):
    validade(60 * 24 * 7)
    token = security.create_access_token("u1")
    assert "exp" in jwt.decode(token, options={"verify_signature": False})
    assert security.decode_access_token(token) == "u1"
    assert security.decode_access_token(_token_antigo(dias_atras=30)) is None
