"""Configuracao central da API, lida de variaveis de ambiente ou do arquivo .env."""
from functools import lru_cache

from pydantic_settings import BaseSettings, SettingsConfigDict


class Settings(BaseSettings):
    model_config = SettingsConfigDict(
        env_file=".env", env_prefix="SYSCARE_", extra="ignore"
    )

    env: str = "dev"
    database_url: str = "sqlite:///./syscare.db"

    jwt_secret: str = "dev-secret-nao-use-em-producao"
    jwt_algorithm: str = "HS256"
    # Validade do login, em minutos. 0 = a sessao nao expira: o celular da pessoa
    # precisa repassar as quedas mesmo depois de semanas sem ninguem abrir o app.
    jwt_expire_minutes: int = 0

    # Dois celulares podem ouvir o MESMO broadcast BLE e postar o mesmo alerta.
    dedup_window_seconds: int = 180
    max_event_skew_seconds: int = 900
    # Heartbeats de varios celulares na mesma janela contam como uma amostra so.
    telemetry_bucket_seconds: int = 60

    escalation_seconds: int = 60
    escalation_max_rounds: int = 3
    require_hmac: bool = False

    fcm_credentials_file: str = ""
    fcm_project_id: str = ""

    # SMS: "none" (desligado), "dryrun" (loga sem enviar) ou "twilio" (envio real).
    sms_provider: str = "none"
    twilio_account_sid: str = ""
    twilio_auth_token: str = ""
    twilio_from_number: str = ""
    # A partir de qual rodada de escalonamento o SMS entra. 0 = junto com o push.
    # Cuidador sem token de push recebe SMS ja na rodada 0, independente disto.
    sms_from_escalation_round: int = 1


@lru_cache
def get_settings() -> Settings:
    return Settings()
