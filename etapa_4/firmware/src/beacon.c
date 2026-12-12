/*
 * SysCare - anuncio BLE da pulseira (beacon)
 *
 * Os bytes 10..13 do payload levam o HMAC-SHA256 truncado dos bytes 0..9,
 * com a chave gerada pela API no cadastro da pulseira (src/chave_pulseira.h).
 * Sem a assinatura, a API recusa a queda (401) e nao avisa os responsaveis.
 * Contrato: etapa_4/software/api/docs/ble_payload.md.
 */

#include "beacon.h"

#include <stdbool.h>
#include <stddef.h>
#include <string.h>

#include <zephyr/kernel.h>
#include <zephyr/sys/util.h>
#include <zephyr/logging/log.h>

#include <zephyr/bluetooth/bluetooth.h>
#include <zephyr/bluetooth/hci.h>
#include <zephyr/settings/settings.h>

#include <psa/crypto.h>

LOG_MODULE_REGISTER(beacon, LOG_LEVEL_INF);

/* =========================================================
 * Protocolo SysCare
 * ========================================================= */

#define SYSCARE_COMPANY_ID       0xFFFF
#define SYSCARE_PROTO_VER        0x01

/* =========================================================
 * Intervalos de advertising
 * ========================================================= */

/*
 * Intervalos de advertising do protocolo (ble_payload.md).
 *
 * O radio e o maior consumidor da pulseira: anunciar a cada 100 ms o
 * tempo todo gasta cerca de 20 vezes mais que a cada 2 s. Por isso o
 * intervalo curto fica so para a emergencia.
 *
 * Estruturas fixas, e nao BT_LE_ADV_PARAM(): aquela macro cria um valor
 * temporario, e o ponteiro para ele nao vale fora do bloco onde surgiu.
 *
 * 1 tick = 0,625 ms
 * 
 *  Os 2 valores presentes dentro do adv_idle, são para determinar o minimo e o máximo de tempos entre eventos.
 *  interval_min	2000 ms	Intervalo mínimo entre eventos de advertising
 *  interval_max	2050 ms	Intervalo máximo entre eventos de advertising
 */
static const struct bt_le_adv_param adv_idle = BT_LE_ADV_PARAM_INIT(
    BT_LE_ADV_OPT_USE_IDENTITY,
    BT_GAP_MS_TO_ADV_INTERVAL(2000), /* = 3200 ticks = 0x0C80 */
    BT_GAP_MS_TO_ADV_INTERVAL(2050), /* = 3280 ticks = 0x0CD0 */
    NULL);

 // da mesma forma esta estrutura muda os tempos limites de alerta. 
static const struct bt_le_adv_param adv_alert = BT_LE_ADV_PARAM_INIT(
    BT_LE_ADV_OPT_USE_IDENTITY,
    BT_GAP_MS_TO_ADV_INTERVAL(100), /* = 160 ticks = 0x00A0 */
    BT_GAP_MS_TO_ADV_INTERVAL(110), /* = 176 ticks = 0x00B0 */
    NULL);

/* O advertising esta no intervalo de emergencia (100 ms) */
static bool in_alert;

/* =========================================================
 * Identificacao da pulseira
 * ========================================================= */

/*
 * ID da pulseira: fixo por enquanto (valor de teste). Precisa bater com
 * o ID cadastrado na API junto com a chave abaixo.
 */
static const uint8_t device_ble_id[4] = {
    0x01, 0x02, 0x03, 0x04
};

/*
 * Chave do HMAC: a que o app mostra (e a API guarda) no cadastro da
 * pulseira. Fica em src/chave_pulseira.h, no formato:
 *   #define SYSCARE_CHAVE_PULSEIRA { 0x.., ... 16 bytes ... }
 * Sem o arquivo, compila com a chave de teste 00..0F, que a API recusa.
 */
#if __has_include("chave_pulseira.h")
#include "chave_pulseira.h"
#else
#warning "src/chave_pulseira.h ausente: usando a chave de teste 00..0F"
#define SYSCARE_CHAVE_PULSEIRA { \
    0x00, 0x01, 0x02, 0x03, 0x04, 0x05, 0x06, 0x07, \
    0x08, 0x09, 0x0A, 0x0B, 0x0C, 0x0D, 0x0E, 0x0F }
#endif

static const uint8_t shared_secret[16] = SYSCARE_CHAVE_PULSEIRA;

static psa_key_id_t hmac_key;

/* =========================================================
 * Numero de sequencia
 * ========================================================= */

/*
 * Pelo contrato, o seq só avança em evento (queda); o heartbeat repete o
 * valor atual. Ele fica gravado na flash: se zerasse a cada reinicio, o
 * app e a API tratariam as quedas seguintes como repeticao de um anuncio
 * antigo e nao alarmariam.
 *
 * Sem valor gravado (primeira gravacao do firmware), comeca em 1000, a
 * frente dos numeros usados nos testes anteriores.
 */
#define SEQ_INICIAL 1000

static uint16_t seq = SEQ_INICIAL;

static int seq_set(const char *name, size_t len,
                   settings_read_cb read_cb, void *cb_arg)
{
    if (settings_name_steq(name, "seq", NULL) && len == sizeof(seq)) {
        return read_cb(cb_arg, &seq, sizeof(seq)) == sizeof(seq) ? 0 : -EIO;
    }

    return -ENOENT;
}

SETTINGS_STATIC_HANDLER_DEFINE(syscare, "syscare", NULL, seq_set, NULL, NULL);

static void seq_load(void)
{
    int err = settings_subsys_init();

    if (!err) {
        err = settings_load_subtree("syscare");
    }
    if (err) {
        LOG_ERR("Falha ao ler o seq da flash (%d): usando %u",
                err, (unsigned int)seq);
        return;
    }
    LOG_INF("Seq atual: %u", (unsigned int)seq);
}

static void seq_save(void)
{
    int err = settings_save_one("syscare/seq", &seq, sizeof(seq));

    if (err) {
        LOG_ERR("Falha ao gravar o seq na flash: %d", err);
    }
}

/* =========================================================
 * Criptografia
 * ========================================================= */

static int syscare_crypto_init(void)
{
    psa_key_attributes_t attr = PSA_KEY_ATTRIBUTES_INIT;
    psa_status_t status;

    status = psa_crypto_init();

    if (status != PSA_SUCCESS) {
        LOG_ERR("Falha no psa_crypto_init: %d", status);
        return -EIO;
    }

    /* Chave HMAC de 128 bits, so para assinar */
    psa_set_key_usage_flags(&attr, PSA_KEY_USAGE_SIGN_MESSAGE);
    psa_set_key_algorithm(&attr, PSA_ALG_HMAC(PSA_ALG_SHA_256));
    psa_set_key_type(&attr, PSA_KEY_TYPE_HMAC);
    psa_set_key_bits(&attr, 8 * sizeof(shared_secret));

    status = psa_import_key(&attr, shared_secret, sizeof(shared_secret), &hmac_key);

    psa_reset_key_attributes(&attr);

    if (status != PSA_SUCCESS) {
        LOG_ERR("Falha no psa_import_key: %d", status);
        return -EIO;
    }

    return 0;
}

/* =========================================================
 * Buffers
 * ========================================================= */

/*
 * Payload SysCare: 14 bytes
 *
 * [0]       Versao
 * [1..4]    ID da pulseira
 * [5]       Evento (SYSCARE_EVT_*, em beacon.h)
 * [6..7]    Sequencia (little-endian)
 * [8]       Bateria
 * [9]       Impacto
 * [10..13]  HMAC-SHA256 dos bytes 0..9, truncado em 4 bytes
 *
 * O app e o servidor usam o ID da pulseira junto com a
 * sequencia para identificar retransmissoes do mesmo
 * evento e evitar alarmes e SMS duplicados.
 */

static uint8_t adv_payload[14];

/*
 * Manufacturer Data:
 * 2 bytes de Company ID + 14 bytes de payload = 16 bytes.
 *
 * [0..1]  Company ID (0xFFFF, little-endian)
 * [2..15] Payload SysCare
 */

static uint8_t adv_mfg_buf[16];

/*
 * Bateria simulada: o firmware ainda nao le a tensao real, so desconta
 * 1% a cada anuncio novo.
 */
static uint8_t batt = 100;

/* =========================================================
 * Montagem do payload
 * ========================================================= */

static int syscare_build_payload(uint8_t event, uint8_t impact_dg)
{
    uint8_t mac[32];
    size_t mac_len;
    psa_status_t status;

    memset(adv_payload, 0, sizeof(adv_payload));

    /* Byte 0: versao do protocolo */
    adv_payload[0] = SYSCARE_PROTO_VER;

    /* Bytes 1 a 4: identificador da pulseira */
    memcpy(&adv_payload[1], device_ble_id, sizeof(device_ble_id));

    /* Byte 5: tipo do evento */
    adv_payload[5] = event;

    /* Bytes 6 e 7: sequencia little-endian */
    adv_payload[6] = (uint8_t)(seq & 0xFF);
    adv_payload[7] = (uint8_t)((seq >> 8) & 0xFF);

    /* Byte 8: bateria */
    adv_payload[8] = batt;

    /* Byte 9: impacto */
    adv_payload[9] = impact_dg;

    /*
     * Bytes 10 a 13: os 4 primeiros bytes do HMAC-SHA256 dos
     * bytes 0..9. Sem a assinatura, o pacote nao vai ao ar.
     */
    status = psa_mac_compute(hmac_key, PSA_ALG_HMAC(PSA_ALG_SHA_256),
                             adv_payload, 10, mac, sizeof(mac), &mac_len);

    if (status != PSA_SUCCESS) {
        LOG_ERR("Falha no HMAC: %d", status);
        return -EIO;
    }

    memcpy(&adv_payload[10], mac, 4);

    return 0;
}

/* =========================================================
 * Montagem do Manufacturer Data
 * ========================================================= */

static void syscare_build_mfg_data(void)
{
    /* Company ID 0xFFFF em little-endian */
    adv_mfg_buf[0] = (uint8_t)(SYSCARE_COMPANY_ID & 0xFF);
    adv_mfg_buf[1] = (uint8_t)((SYSCARE_COMPANY_ID >> 8) & 0xFF);

    /* Depois do Company ID, os 14 bytes do payload */
    memcpy(&adv_mfg_buf[2], adv_payload, sizeof(adv_payload));
}

/* =========================================================
 * Dados anunciados via BLE
 * ========================================================= */

static const struct bt_data ad[] = {
    BT_DATA_BYTES(BT_DATA_FLAGS, BT_LE_AD_NO_BREDR),
    BT_DATA(BT_DATA_NAME_COMPLETE, "SYSCARE", sizeof("SYSCARE") - 1),
    BT_DATA(BT_DATA_MANUFACTURER_DATA, adv_mfg_buf, sizeof(adv_mfg_buf)),
};

/*
 * Monta o payload e o publica. Os dados sao trocados com
 * bt_le_adv_update_data(), sem parar a transmissao; so a troca de
 * intervalo para e reinicia o advertising (o reinicio ja publica os
 * dados novos).
 */
static int publish(uint8_t event, uint8_t impact_dg, bool alert)
{
    int err;

    if (batt > 0) {
        batt--;
    }

    err = syscare_build_payload(event, impact_dg);
    if (err) {
        return err;
    }

    syscare_build_mfg_data();

    LOG_HEXDUMP_INF(adv_payload, sizeof(adv_payload), "Payload SysCare");

    if (alert == in_alert) {
        return bt_le_adv_update_data(ad, ARRAY_SIZE(ad), NULL, 0);
    }

    err = bt_le_adv_stop();
    if (err) {
        return err;
    }

    err = bt_le_adv_start(alert ? &adv_alert : &adv_idle,
                          ad, ARRAY_SIZE(ad), NULL, 0);
    if (err) {
        return err;
    }

    in_alert = alert;

    return 0;
}

/* =========================================================
 * API publica
 * ========================================================= */

int beacon_init(void)
{
    int err;

    /* Inicializa o Bluetooth uma unica vez */
    err = bt_enable(NULL);
    if (err) {
        LOG_ERR("Falha ao inicializar o Bluetooth: %d", err);
        return err;
    }

    LOG_INF("Bluetooth inicializado");

    /* Sem a chave importada nao ha como assinar: nao anuncia */
    err = syscare_crypto_init();
    if (err) {
        return err;
    }

    /* Retoma a sequencia de onde parou antes de desligar */
    seq_load();

    /* Payload inicial: heartbeat com a bateria cheia */
    err = syscare_build_payload(SYSCARE_EVT_HEARTBEAT, 0);
    if (err) {
        LOG_ERR("Falha ao montar o payload inicial: %d", err);
        return err;
    }

    syscare_build_mfg_data();

    LOG_HEXDUMP_INF(adv_payload, sizeof(adv_payload), "Payload SysCare");

    /* Comeca em repouso (2 s) */
    err = bt_le_adv_start(&adv_idle, ad, ARRAY_SIZE(ad), NULL, 0);
    if (err) {
        LOG_ERR("Falha ao iniciar o advertising: %d", err);
        return err;
    }

    in_alert = false;

    LOG_INF("Advertising iniciado: a cada 2 s em repouso, 100 ms em emergencia");

    return 0;
}

int beacon_send_event(uint8_t event, uint8_t impact_dg)
{
    /* Novo evento: avanca a sequencia e guarda na flash */
    seq++;
    seq_save();

    return publish(event, impact_dg, true);
}

int beacon_send_heartbeat(void)
{
    /* O heartbeat repete o seq do ultimo evento */
    return publish(SYSCARE_EVT_HEARTBEAT, 0, false);
}

uint16_t beacon_seq(void)
{
    return seq;
}
