
/*
 * SysCare - firmware integrado: acelerometro + advertising BLE
 * XIAO nRF52840 / Zephyr / NCS 3.4.0
 *
 * A cada evento:
 *   1. Queda livre detectada pelo acelerometro (IIM-42351), ou
 *      heartbeat depois de 10 segundos sem queda
 *   2. O beacon (src/beacon.c) monta o payload SysCare assinado
 *   3. Atualiza os dados do advertising BLE, sem parar a transmissao
 *
 * O advertising anuncia a cada 2 s em repouso e a cada 100 ms nos 30 s
 * depois de uma queda; so a troca de intervalo o reinicia. Nesses 30 s o
 * LED de alerta (src/ui_led.c) pisca 100 ms a cada 2 s. O acelerometro
 * vem do modulo lib/ (servico srv_accelerometer); se ele falhar, o
 * firmware segue so com os heartbeats.
 *
 * Para medir a autonomia, compile com o baixo_consumo.conf, que desliga
 * USB, console e logs (as chamadas LOG_* somem do binario).
 */

#include <stdint.h>

#include <zephyr/kernel.h>
#include <zephyr/devicetree.h>
#include <zephyr/pm/device.h>
#include <zephyr/sys/util.h>
#include <zephyr/logging/log.h>

#include "beacon.h"
#include "srv_accelerometer.h"
#include "ui_button.h"
#include "ui_led.h"

/*
 * Mensagens pelo subsistema de log do Zephyr, e nao por printk: cada linha
 * sai com o tempo, o nivel e o modulo, e da para filtrar pelo nivel. As
 * mensagens repetidas a cada ciclo ficam em DBG; para ve-las, troque o
 * nivel abaixo por LOG_LEVEL_DBG.
 */
LOG_MODULE_REGISTER(syscare, LOG_LEVEL_INF);

/* =========================================================
 * Parametros
 * ========================================================= */

/* Sem queda, um heartbeat a cada 10 segundos */
#define HEARTBEAT_PERIOD         K_SECONDS(10)

/*
 * Depois de uma queda, o anuncio da queda fica no ar a cada 100 ms por
 * este tempo (sem ser trocado pelo heartbeat), para os celulares por
 * perto terem varias chances de ouvir. Depois volta ao repouso.
 */
#define EMERGENCY_DURATION_MS    (30 * MSEC_PER_SEC)

/*
 * O sensor nao mede a intensidade do impacto, so a duracao da queda (e
 * dela a altura). Mantem o valor fixo da simulacao (15,0 g) para o app se
 * comportar como no teste anterior.
 */
#define FALL_IMPACT_DG           150

/* =========================================================
 * Acelerometro
 * ========================================================= */

/*
 * Deteccao de queda livre, com os parametros validados no acc_validation:
 * inicio abaixo de 500 mg, impacto acima de 3 g, quedas de 13 cm a ~2 m
 * e 1 s de debounce depois do impacto.
 */

static acc_freefall_config_t freefall_cfg = {
    .lowg_mg = 500,
    .highg_mg = 3000,
    .min_height_cm = 13,
    .max_height_cm = 201,
    .debounce_ms = 1000,
};

/* Eventos do acelerometro: o callback roda na workqueue do sistema */
K_MSGQ_DEFINE(acc_event_q, sizeof(acc_event_t), 8, 4);

static void on_acc_event(const acc_event_t *evt)
{
    (void)k_msgq_put(&acc_event_q, evt, K_NO_WAIT);
}

static int accelerometer_start(void)
{
    int err;

    err = srv_accelerometer_init(on_acc_event);

    if (err) {
        LOG_ERR("Falha ao inicializar o acelerometro: %d", err);
        return err;
    }

    err = srv_accelerometer_freefall_enable(&freefall_cfg);

    if (err) {
        LOG_ERR("Falha ao ligar a deteccao de queda: %d", err);
        return err;
    }

    LOG_INF("Deteccao de queda ligada (%u a %u cm)",
            freefall_cfg.min_height_cm,
            freefall_cfg.max_height_cm);

    return 0;
}

/* =========================================================
 * Botao
 * ========================================================= */

/*
 * Retorno visual do gesto: o LED fica aceso enquanto o botao e segurado
 * e volta ao modo atual ao soltar ou ao completar o tempo. A acao do
 * gesto (pedido de socorro ou cancelamento) entra com a maquina de
 * estados. Roda na workqueue do sistema.
 */
static void on_button(enum ui_button_evt evt)
{
    switch (evt) {
    case UI_BUTTON_PRESSED:
        ui_led_hold(true);
        break;
    case UI_BUTTON_RELEASED:
    case UI_BUTTON_HELD:
        ui_led_hold(false);
        break;
    }
}

/* =========================================================
 * Consumo
 * ========================================================= */

/*
 * A XIAO nRF52840 tem uma flash externa (P25Q16H, 2 MB) que o firmware
 * nao usa: o seq fica na flash interna. Acordada, ela fica em standby e
 * consome continuamente; em deep power-down, quase nada. O driver acorda
 * o chip no boot para identifica-lo, entao e preciso mandar dormir.
 */
static void external_flash_sleep(void)
{
#if DT_NODE_HAS_STATUS_OKAY(DT_NODELABEL(p25q16h))
    const struct device *flash = DEVICE_DT_GET(DT_NODELABEL(p25q16h));
    int err;

    if (!device_is_ready(flash)) {
        LOG_WRN("Flash externa indisponivel");
        return;
    }

    err = pm_device_action_run(flash, PM_DEVICE_ACTION_SUSPEND);

    if (err && err != -EALREADY) {
        LOG_ERR("Falha ao adormecer a flash externa: %d", err);
    }
#endif
}

/* =========================================================
 * Main
 * ========================================================= */

int main(void)
{
    int err;

    LOG_INF("SysCare Firmware");

    /* A flash externa nao e usada: dorme ja no boot */
    external_flash_sleep();

    /* Sem o LED a pulseira ainda anuncia: o erro so fica no log */
    (void)ui_led_init();

    /* Idem para o botao: sem ele, a queda continua sendo detectada */
    (void)ui_button_init(on_button);

    /* Sem o anuncio no ar a pulseira nao serve para nada: para aqui */
    err = beacon_init();
    if (err) {
        return 0;
    }

    /*
     * Liga o acelerometro depois do advertising: se ele
     * falhar, a pulseira continua mandando heartbeats.
     */
    (void)accelerometer_start();

    /* Fim da janela de emergencia (k_uptime), ou 0 em repouso */
    int64_t emergency_end = 0;

    while (1) {

        acc_event_t acc_evt;

        /*
         * Em repouso, aguarda uma queda por ate 10 segundos; sem queda,
         * o evento e um heartbeat. Na emergencia, aguarda ate o fim da
         * janela, para o anuncio da queda nao ser trocado pelo heartbeat.
         */
        k_timeout_t wait = HEARTBEAT_PERIOD;

        if (emergency_end) {
            int64_t left = emergency_end - k_uptime_get();

            wait = K_MSEC(MAX(left, 0));
        }

        LOG_DBG("Aguardando o proximo evento");

        if (k_msgq_get(&acc_event_q, &acc_evt, wait) == 0) {

            /* So a queda vira mensagem; outros eventos sao ignorados */
            if (acc_evt.type != ACC_EVENT_FREEFALL) {
                continue;
            }

            /* Anuncia a cada 100 ms ate o fim da janela de emergencia */
            emergency_end = k_uptime_get() + EMERGENCY_DURATION_MS;

            /* Avisa quem usa a pulseira: pisca enquanto o alerta esta no ar */
            ui_led_set(UI_LED_BLINK);

            err = beacon_send_event(SYSCARE_EVT_FALL, FALL_IMPACT_DG);

            LOG_INF("QUEDA DETECTADA: duracao %u ms, altura estimada ~%u cm, seq %u",
                    (unsigned int)acc_evt.duration_ms,
                    (unsigned int)acc_evt.height_cm,
                    (unsigned int)beacon_seq());

        } else {

            /* Fim da emergencia: LED apaga e o heartbeat volta a 2 s */
            if (emergency_end) {
                ui_led_set(UI_LED_OFF);
                emergency_end = 0;
            }

            err = beacon_send_heartbeat();

            LOG_INF("Heartbeat, seq %u", (unsigned int)beacon_seq());
        }

        if (err) {
            LOG_ERR("Falha ao atualizar o advertising: %d", err);
        }
    }

    return 0;
}
