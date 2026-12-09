"""Testes do fluxo critico: um broadcast de queda vira alerta e notificacao.

Cobre os tres riscos do BLE broadcast: duplicacao, falsificacao e replay.
Execute com:  pytest -q
"""
from __future__ import annotations

import hashlib
import hmac
import os
import tempfile
from datetime import datetime, timedelta, timezone

import pytest
from fastapi.testclient import TestClient

# Precisa vir antes de importar o app: a config e lida na importacao.
_DB_FD, _DB_PATH = tempfile.mkstemp(suffix=".db")
os.environ["SYSCARE_DATABASE_URL"] = f"sqlite:///{_DB_PATH}"
os.environ["SYSCARE_JWT_SECRET"] = "secret-de-teste"
os.environ["SYSCARE_REQUIRE_HMAC"] = "true"
os.environ["SYSCARE_FCM_CREDENTIALS_FILE"] = ""

from sqlalchemy import func, select  # noqa: E402

from app.ble import EVENT_CODES, decode_payload  # noqa: E402
from app.database import Base, SessionLocal, engine  # noqa: E402
from app.main import app  # noqa: E402
from app.models import Alert, AlertDelivery, Caregiver, Telemetry  # noqa: E402
from app.notifications import dispatcher  # noqa: E402
from app.notifications.base import DeliveryResult, NotificationChannel  # noqa: E402

BLE_ID = "a1b2c3d4"


@pytest.fixture(scope="module")
def client():
    Base.metadata.create_all(bind=engine)
    with TestClient(app) as c:
        yield c
    Base.metadata.drop_all(bind=engine)
    os.close(_DB_FD)


@pytest.fixture(scope="module")
def setup(client):
    """Conta + pulseira + cuidador com token de push, prontos para receber alerta."""
    r = client.post(
        "/v1/auth/register",
        json={"email": "maria@exemplo.com", "name": "Maria", "password": "senha-forte-1"},
    )
    assert r.status_code == 201, r.text
    token = r.json()["access_token"]
    user_id = r.json()["user"]["id"]
    headers = {"Authorization": f"Bearer {token}"}

    r = client.post(
        "/v1/devices",
        json={"ble_id": BLE_ID, "name": "Pulseira 01", "wearer_name": "Sr. Joao"},
        headers=headers,
    )
    assert r.status_code == 201, r.text
    device = r.json()
    secret = device["shared_secret"]

    client.post(
        "/v1/auth/push-tokens",
        json={"token": "token-fcm-fake-do-celular-da-maria", "platform": "android"},
        headers=headers,
    )
    r = client.post(
        f"/v1/devices/{device['id']}/caregivers",
        json={"name": "Maria", "user_id": user_id, "priority": 1},
        headers=headers,
    )
    assert r.status_code == 201, r.text

    return {"headers": headers, "device": device, "secret": secret, "user_id": user_id}


def build_raw_payload(
    secret_hex: str,
    seq: int,
    event: str = "fall",
    battery: int = 87,
    impact_dg: int = 32,
    ble_id: str = BLE_ID,
) -> str:
    """Reproduz em Python o que o firmware do nRF monta e assina."""
    signed = bytes(
        [
            1,
            *bytes.fromhex(ble_id),
            EVENT_CODES[event],
            seq & 0xFF,
            (seq >> 8) & 0xFF,
            battery,
            impact_dg,
        ]
    )
    signature = hmac.new(bytes.fromhex(secret_hex), signed, hashlib.sha256).digest()[:4]
    return (signed + signature).hex()


def test_queda_assinada_gera_alerta_e_notifica(client, setup):
    payload = build_raw_payload(setup["secret"], seq=10)
    r = client.post(
        "/v1/alerts",
        json={"ble_id": BLE_ID, "raw_payload": payload, "gateway_label": "Moto G"},
        headers=setup["headers"],
    )
    assert r.status_code == 201, r.text
    body = r.json()
    assert body["duplicate"] is False
    assert body["notified"] == 1  # canal console, mas o fan-out rodou
    assert body["alert"]["event_type"] == "fall"
    assert body["alert"]["impact_g"] == pytest.approx(3.2)
    assert body["alert"]["battery_pct"] == 87
    assert body["alert"]["status"] == "open"


def test_segundo_celular_nao_duplica_o_alerta(client, setup):
    """Dois aparelhos ouvem o mesmo anuncio: um unico alerta, uma unica notificacao."""
    payload = build_raw_payload(setup["secret"], seq=20)
    first = client.post(
        "/v1/alerts",
        json={"ble_id": BLE_ID, "raw_payload": payload},
        headers=setup["headers"],
    ).json()

    second = client.post(
        "/v1/alerts",
        json={
            "ble_id": BLE_ID,
            "raw_payload": payload,
            "latitude": -23.5505,
            "longitude": -46.6333,
        },
        headers=setup["headers"],
    ).json()

    assert second["duplicate"] is True
    assert second["notified"] == 0
    assert second["alert"]["id"] == first["alert"]["id"]
    # O duplicado ainda contribui com a localizacao que o primeiro nao tinha.
    assert second["alert"]["latitude"] == pytest.approx(-23.5505)


def test_assinatura_invalida_e_rejeitada(client, setup):
    """Um radio qualquer anunciando 'queda' sem a chave nao entra no sistema."""
    forjado = build_raw_payload("00" * 16, seq=30)
    r = client.post(
        "/v1/alerts",
        json={"ble_id": BLE_ID, "raw_payload": forjado},
        headers=setup["headers"],
    )
    assert r.status_code == 401


def test_replay_de_anuncio_antigo_e_rejeitado(client, setup):
    """Payload legitimo, mas com contador ja usado: gravacao retransmitida."""
    client.post(
        "/v1/alerts",
        json={"ble_id": BLE_ID, "raw_payload": build_raw_payload(setup["secret"], 100)},
        headers=setup["headers"],
    )
    # seq menor, fora da janela de deduplicacao por ser um evento diferente
    r = client.post(
        "/v1/alerts",
        json={"ble_id": BLE_ID, "raw_payload": build_raw_payload(setup["secret"], 50)},
        headers=setup["headers"],
    )
    assert r.status_code == 409


def test_ack_e_resolucao(client, setup):
    payload = build_raw_payload(setup["secret"], seq=200, event="panic")
    alert_id = client.post(
        "/v1/alerts",
        json={"ble_id": BLE_ID, "raw_payload": payload},
        headers=setup["headers"],
    ).json()["alert"]["id"]

    r = client.post(f"/v1/alerts/{alert_id}/ack", headers=setup["headers"])
    assert r.status_code == 200
    assert r.json()["status"] == "acked"
    assert r.json()["acked_at"] is not None

    r = client.post(
        f"/v1/alerts/{alert_id}/resolve",
        json={"status": "false_positive", "notes": "Bateu o braco na mesa."},
        headers=setup["headers"],
    )
    assert r.status_code == 200
    assert r.json()["status"] == "false_positive"


def test_alerta_sem_autenticacao_e_recusado(client):
    r = client.post("/v1/alerts", json={"ble_id": BLE_ID, "event_type": "fall", "seq": 1})
    assert r.status_code == 401


# --------------------------------------------------------------------------- #
# Heartbeat (event_type 0x05) e telemetria
# --------------------------------------------------------------------------- #
def _minuto_cheio() -> datetime:
    agora = datetime.now(timezone.utc)
    return agora.replace(second=0, microsecond=0)


def test_heartbeat_e_decodificado_como_heartbeat(setup):
    raw = build_raw_payload(setup["secret"], seq=200, event="heartbeat", impact_dg=0)
    assert decode_payload(bytes.fromhex(raw))["event_type"] == "heartbeat"


def test_heartbeat_nao_vira_alerta(client, setup):
    """O heartbeat repete o seq do ultimo evento: se virasse alerta, seria falso."""
    raw = build_raw_payload(setup["secret"], seq=200, event="heartbeat", impact_dg=0)
    r = client.post(
        "/v1/alerts",
        json={"ble_id": BLE_ID, "raw_payload": raw},
        headers=setup["headers"],
    )
    assert r.status_code == 422
    assert "telemetry" in r.json()["detail"]


def test_telemetria_deduplica_por_janela_e_nao_por_seq(client, setup):
    """Dois celulares ouvem o mesmo heartbeat; minutos depois o seq e o mesmo."""
    base = _minuto_cheio()

    def envia(recorded_at: datetime, battery: int) -> dict:
        r = client.post(
            "/v1/telemetry",
            json={
                "ble_id": BLE_ID,
                "samples": [
                    {
                        "seq": 200,
                        "recorded_at": recorded_at.isoformat(),
                        "battery_pct": battery,
                        "rssi": -70,
                    }
                ],
            },
            headers=setup["headers"],
        )
        assert r.status_code == 202, r.text
        return r.json()

    # Mesma janela de 60 s, celulares diferentes: uma amostra so.
    assert envia(base + timedelta(seconds=5), 81) == {"accepted": 1, "duplicates": 0}
    assert envia(base + timedelta(seconds=7), 81) == {"accepted": 0, "duplicates": 1}
    # Janela seguinte, MESMO seq (nenhum evento novo): precisa ser aceito.
    assert envia(base + timedelta(seconds=65), 80) == {"accepted": 1, "duplicates": 0}

    device = client.get(
        f"/v1/devices/{setup['device']['id']}", headers=setup["headers"]
    ).json()
    assert device["battery_pct"] == 80


# --------------------------------------------------------------------------- #
# Responsavel que nao e o dono da pulseira
# --------------------------------------------------------------------------- #
def _conta(client, email: str, nome: str) -> dict:
    r = client.post(
        "/v1/auth/register",
        json={"email": email, "name": nome, "password": "senha-forte-1"},
    )
    assert r.status_code == 201, r.text
    return {
        "id": r.json()["user"]["id"],
        "headers": {"Authorization": f"Bearer {r.json()['access_token']}"},
    }


@pytest.fixture(scope="module")
def cuidador(client, setup):
    """Joao recebe o push da pulseira da Maria, mas nao e o dono dela."""
    joao = _conta(client, "joao@exemplo.com", "Joao")
    r = client.post(
        f"/v1/devices/{setup['device']['id']}/caregivers",
        json={"name": "Joao", "user_id": joao["id"], "priority": 2},
        headers=setup["headers"],
    )
    assert r.status_code == 201, r.text
    joao["caregiver_id"] = r.json()["id"]
    return joao


def _novo_alerta(client, setup, seq: int) -> str:
    r = client.post(
        "/v1/alerts",
        json={"ble_id": BLE_ID, "raw_payload": build_raw_payload(setup["secret"], seq)},
        headers=setup["headers"],
    )
    assert r.status_code == 201, r.text
    return r.json()["alert"]["id"]


def test_responsavel_ve_a_pulseira_e_o_historico(client, setup, cuidador):
    device_id = setup["device"]["id"]
    alert_id = _novo_alerta(client, setup, 300)

    pulseiras = client.get("/v1/devices", headers=cuidador["headers"]).json()
    assert [d["id"] for d in pulseiras] == [device_id]
    # O app usa owner_id para saber se mostra as acoes de edicao.
    assert pulseiras[0]["owner_id"] != cuidador["id"]
    r = client.get(f"/v1/devices/{device_id}", headers=cuidador["headers"])
    assert r.status_code == 200
    historico = client.get("/v1/alerts", headers=cuidador["headers"]).json()
    assert alert_id in [a["id"] for a in historico]
    r = client.get(f"/v1/alerts/{alert_id}", headers=cuidador["headers"])
    assert r.status_code == 200


def test_responsavel_confirma_e_encerra_o_alerta(client, setup, cuidador):
    """O "Estou indo" de qualquer responsavel interrompe o reenvio (Etapa 1)."""
    alert_id = _novo_alerta(client, setup, 301)

    r = client.post(f"/v1/alerts/{alert_id}/ack", headers=cuidador["headers"])
    assert r.status_code == 200, r.text
    assert r.json()["status"] == "acked"
    assert r.json()["acked_by_user_id"] == cuidador["id"]

    r = client.post(
        f"/v1/alerts/{alert_id}/resolve",
        json={"status": "resolved"},
        headers=cuidador["headers"],
    )
    assert r.status_code == 200
    assert r.json()["status"] == "resolved"


def test_responsavel_nao_edita_a_pulseira(client, setup, cuidador):
    """Editar e ver a lista de responsaveis (com telefones) continua so do dono."""
    device_id = setup["device"]["id"]
    r = client.patch(
        f"/v1/devices/{device_id}", json={"name": "Outra"}, headers=cuidador["headers"]
    )
    assert r.status_code == 404
    r = client.get(f"/v1/devices/{device_id}/caregivers", headers=cuidador["headers"])
    assert r.status_code == 404


def test_estranho_nao_ve_nem_confirma(client, setup):
    estranho = _conta(client, "estranho@exemplo.com", "Estranho")
    alert_id = _novo_alerta(client, setup, 302)

    assert client.get("/v1/devices", headers=estranho["headers"]).json() == []
    assert client.get("/v1/alerts", headers=estranho["headers"]).json() == []
    r = client.post(f"/v1/alerts/{alert_id}/ack", headers=estranho["headers"])
    assert r.status_code == 404


def test_responsavel_desativado_perde_o_acesso(client, setup, cuidador):
    alert_id = _novo_alerta(client, setup, 303)
    r = client.patch(
        f"/v1/devices/{setup['device']['id']}/caregivers/{cuidador['caregiver_id']}",
        json={"active": False},
        headers=setup["headers"],
    )
    assert r.status_code == 200, r.text

    r = client.get(f"/v1/alerts/{alert_id}", headers=cuidador["headers"])
    assert r.status_code == 404
    assert client.get("/v1/devices", headers=cuidador["headers"]).json() == []


# --------------------------------------------------------------------------- #
# Exclusao da pulseira
# --------------------------------------------------------------------------- #
def test_dono_exclui_a_pulseira_com_historico(client, setup):
    """Apaga pulseira, responsaveis, alertas e telemetria; o ble_id fica livre."""
    ble_id = "c0ffee99"
    r = client.post(
        "/v1/devices", json={"ble_id": ble_id, "name": "Para excluir"}, headers=setup["headers"]
    )
    assert r.status_code == 201, r.text
    device_id, secret = r.json()["id"], r.json()["shared_secret"]
    ana = _conta(client, "ana@exemplo.com", "Ana")
    client.post(
        "/v1/auth/push-tokens",
        json={"token": "token-fcm-fake-do-celular-da-ana", "platform": "android"},
        headers=ana["headers"],
    )
    r = client.post(
        f"/v1/devices/{device_id}/caregivers",
        json={"name": "Ana", "user_id": ana["id"], "priority": 1},
        headers=setup["headers"],
    )
    assert r.status_code == 201, r.text
    r = client.post(
        "/v1/alerts",
        json={"ble_id": ble_id, "raw_payload": build_raw_payload(secret, 1001, ble_id=ble_id)},
        headers=setup["headers"],
    )
    assert r.status_code == 201, r.text
    alert_id = r.json()["alert"]["id"]
    assert r.json()["alert"]["deliveries"], "o alerta precisa ter entregas registradas"
    r = client.post(
        "/v1/telemetry",
        json={
            "ble_id": ble_id,
            "samples": [{"seq": 1001, "recorded_at": _minuto_cheio().isoformat(), "battery_pct": 90}],
        },
        headers=setup["headers"],
    )
    assert r.status_code == 202, r.text

    # So o dono exclui: para o responsavel a pulseira "nao existe".
    r = client.delete(f"/v1/devices/{device_id}", headers=ana["headers"])
    assert r.status_code == 404
    r = client.delete(f"/v1/devices/{device_id}", headers=setup["headers"])
    assert r.status_code == 204, r.text

    assert client.get(f"/v1/devices/{device_id}", headers=setup["headers"]).status_code == 404
    assert client.get(f"/v1/alerts/{alert_id}", headers=setup["headers"]).status_code == 404
    # O 404 acima viria so por a pulseira sumir; confere que nada ficou no banco.
    with SessionLocal() as db:
        for modelo in (Alert, Caregiver, Telemetry):
            assert db.scalar(
                select(func.count()).select_from(modelo).where(modelo.device_id == device_id)
            ) == 0, modelo.__name__
        assert db.scalar(
            select(func.count()).select_from(AlertDelivery).where(AlertDelivery.alert_id == alert_id)
        ) == 0
    assert client.get("/v1/devices", headers=ana["headers"]).json() == []
    assert device_id not in [d["id"] for d in client.get("/v1/devices", headers=setup["headers"]).json()]

    # O mesmo identificador pode ser cadastrado de novo, com outra chave.
    r = client.post(
        "/v1/devices", json={"ble_id": ble_id, "name": "De volta"}, headers=setup["headers"]
    )
    assert r.status_code == 201, r.text
    assert r.json()["shared_secret"] != secret


# --------------------------------------------------------------------------- #
# Cancelamento pela pulseira (evento 0x06)
# --------------------------------------------------------------------------- #
class _PushGravado(NotificationChannel):
    """Canal de push que so guarda as mensagens, para conferir o texto."""

    name = "push"

    def __init__(self) -> None:
        self.mensagens = []

    async def send(self, target, message):
        self.mensagens.append(message)
        return DeliveryResult(ok=True, provider_message_id="teste")


@pytest.fixture
def push(monkeypatch):
    canal = _PushGravado()
    monkeypatch.setattr(dispatcher, "_push_channel", lambda: canal)
    return canal


def _pulseira(client, setup, ble_id: str) -> str:
    """Pulseira nova da Maria, com ela de responsavel: seq e historico proprios."""
    r = client.post(
        "/v1/devices",
        json={"ble_id": ble_id, "name": f"Pulseira {ble_id}", "wearer_name": "Sr. Joao"},
        headers=setup["headers"],
    )
    assert r.status_code == 201, r.text
    device = r.json()
    r = client.post(
        f"/v1/devices/{device['id']}/caregivers",
        json={"name": "Maria", "user_id": setup["user_id"], "priority": 1},
        headers=setup["headers"],
    )
    assert r.status_code == 201, r.text
    return device["shared_secret"]


def _anunciar(client, setup, ble_id, secret, seq, event="fall"):
    raw = build_raw_payload(
        secret, seq, event=event, impact_dg=0 if event == "cancel" else 32, ble_id=ble_id
    )
    return client.post(
        "/v1/alerts", json={"ble_id": ble_id, "raw_payload": raw}, headers=setup["headers"]
    )


def test_vetores_do_cancelamento_conferem():
    """Os vetores do plano do cancelamento (chave 00..0f, ble_id a1b2c3d4)."""
    chave = bytes(range(16))
    for hexa, evento, seq in [
        ("01a1b2c3d406ea0357003b4a17e5", "cancel", 1002),
        ("01a1b2c3d40600005700f4f604d4", "cancel", 0),
    ]:
        raw = bytes.fromhex(hexa)
        decodificado = decode_payload(raw)
        assert (decodificado["event_type"], decodificado["seq"]) == (evento, seq)
        assert hmac.new(chave, raw[:10], hashlib.sha256).digest()[:4] == raw[10:]


def test_cancelamento_encerra_o_alerta_como_falso_alarme(client, setup, push):
    secret = _pulseira(client, setup, "cafe0001")
    alerta = _anunciar(client, setup, "cafe0001", secret, 1001).json()["alert"]
    push.mensagens.clear()

    r = _anunciar(client, setup, "cafe0001", secret, 1002, event="cancel")
    assert r.status_code == 200, r.text
    corpo = r.json()
    assert corpo["duplicate"] is False
    assert corpo["notified"] == 1
    assert corpo["alert"]["id"] == alerta["id"]
    assert corpo["alert"]["status"] == "false_positive"
    assert corpo["alert"]["resolved_at"] is not None
    assert corpo["alert"]["notes"] == "Cancelado na pulseira (seq 1002)."
    # O historico de entregas continua sendo o do alerta.
    assert len(corpo["alert"]["deliveries"]) == len(alerta["deliveries"])

    [aviso] = push.mensagens
    assert aviso.title == "ALERTA CANCELADO PELA PULSEIRA"
    assert aviso.body == "Sr. Joao - falso alarme, cancelado na pulseira"
    assert aviso.data["event_type"] == "cancel"
    assert aviso.data["status"] == "false_positive"
    assert aviso.data["alert_id"] == alerta["id"]
    assert (aviso.data["ble_id"], aviso.data["seq"]) == ("cafe0001", "1001")

    # Depois do cancelamento a pulseira volta a aceitar emergencia.
    r = _anunciar(client, setup, "cafe0001", secret, 1003, event="panic")
    assert r.status_code == 201, r.text
    assert r.json()["alert"]["status"] == "open"


def test_cancelamento_repetido_por_outro_celular(client, setup, push):
    secret = _pulseira(client, setup, "cafe0002")
    alert_id = _anunciar(client, setup, "cafe0002", secret, 10).json()["alert"]["id"]
    assert _anunciar(client, setup, "cafe0002", secret, 11, event="cancel").status_code == 200
    push.mensagens.clear()

    r = _anunciar(client, setup, "cafe0002", secret, 11, event="cancel")
    assert r.status_code == 200, r.text
    assert r.json()["duplicate"] is True
    assert r.json()["notified"] == 0
    assert r.json()["alert"]["id"] == alert_id
    assert push.mensagens == []


def test_cancelamento_sem_alerta(client, setup):
    secret = _pulseira(client, setup, "cafe0003")
    r = _anunciar(client, setup, "cafe0003", secret, 51, event="cancel")
    assert r.status_code == 404
    assert r.json()["detail"] == "Nenhum alerta com seq 50 para cancelar."
    # O cancelamento e autentico: o alerta que chegar depois dele nao vale mais.
    assert _anunciar(client, setup, "cafe0003", secret, 50).status_code == 409


def test_alerta_encerrado_por_responsavel_nao_muda(client, setup, push):
    secret = _pulseira(client, setup, "cafe0004")
    alert_id = _anunciar(client, setup, "cafe0004", secret, 20).json()["alert"]["id"]
    r = client.post(
        f"/v1/alerts/{alert_id}/resolve", json={"status": "resolved"}, headers=setup["headers"]
    )
    assert r.status_code == 200, r.text
    push.mensagens.clear()

    r = _anunciar(client, setup, "cafe0004", secret, 21, event="cancel")
    assert r.status_code == 200, r.text
    assert r.json()["alert"]["status"] == "resolved"
    assert r.json()["notified"] == 0
    assert push.mensagens == []


def test_cancelamento_forjado_nao_cancela(client, setup):
    """Um radio qualquer nao silencia uma queda de verdade."""
    secret = _pulseira(client, setup, "cafe0005")
    alert_id = _anunciar(client, setup, "cafe0005", secret, 30).json()["alert"]["id"]
    r = _anunciar(client, setup, "cafe0005", "00" * 16, 31, event="cancel")
    assert r.status_code == 401
    r = client.get(f"/v1/alerts/{alert_id}", headers=setup["headers"])
    assert r.json()["status"] == "open"


def test_seq_0_cancela_o_65535(client, setup):
    secret = _pulseira(client, setup, "cafe0006")
    r = _anunciar(client, setup, "cafe0006", secret, 65535, event="panic")
    assert r.status_code == 201, r.text
    r = _anunciar(client, setup, "cafe0006", secret, 0, event="cancel")
    assert r.status_code == 200, r.text
    assert r.json()["alert"]["seq"] == 65535
    assert r.json()["alert"]["status"] == "false_positive"


def test_cancelamento_sem_payload_assinado_e_recusado(client, setup):
    """Os campos soltos nao aceitam `cancel`: sem assinatura, nada e cancelado."""
    r = client.post(
        "/v1/alerts",
        json={"ble_id": BLE_ID, "event_type": "cancel", "seq": 5000},
        headers=setup["headers"],
    )
    assert r.status_code == 422
