/*
 * SysCare - botao de alerta da pulseira
 *
 * O driver gpio-keys (app.overlay) ja filtra os repiques e reporta o
 * botao ao subsistema de input. No modo sincrono, o callback abaixo roda
 * no proprio work do driver, na workqueue do sistema. O tempo segurando
 * e contado por um k_work_delayable na mesma workqueue: os dois nunca
 * rodam ao mesmo tempo, entao as variaveis de estado dispensam trava.
 */

#include "ui_button.h"

#include <stdbool.h>

#include <zephyr/kernel.h>
#include <zephyr/device.h>
#include <zephyr/devicetree.h>
#include <zephyr/input/input.h>
#include <zephyr/logging/log.h>

LOG_MODULE_REGISTER(ui_button, LOG_LEVEL_INF);

#define BUTTON_NODE  DT_ALIAS(botao_alerta)
#define BUTTON_CODE  DT_PROP(BUTTON_NODE, zephyr_code)

/* O no gpio-keys (pai do botao) e o dispositivo que gera os eventos */
static const struct device *const keys_dev = DEVICE_DT_GET(DT_PARENT(BUTTON_NODE));

static ui_button_handler_t handler;

/* Estado do toque atual (so a workqueue do sistema mexe) */
static bool pressed;
static bool held;

static void notify(enum ui_button_evt evt)
{
    ui_button_handler_t h = handler;

    if (h) {
        h(evt);
    }
}

/* Chegou ao tempo do gesto ainda pressionado */
static void hold_expired(struct k_work *work)
{
    ARG_UNUSED(work);

    held = true;
    LOG_INF("Botao segurado por %d ms", CONFIG_SYSCARE_BUTTON_HOLD_MS);
    notify(UI_BUTTON_HELD);
}

static K_WORK_DELAYABLE_DEFINE(hold_work, hold_expired);

static void button_input_cb(struct input_event *evt, void *user_data)
{
    ARG_UNUSED(user_data);

    if (evt->type != INPUT_EV_KEY || evt->code != BUTTON_CODE) {
        return;
    }

    if (evt->value) {
        pressed = true;
        held = false;
        k_work_reschedule(&hold_work, K_MSEC(CONFIG_SYSCARE_BUTTON_HOLD_MS));
        LOG_DBG("Botao pressionado");
        notify(UI_BUTTON_PRESSED);
        return;
    }

    /*
     * Soltura sem pressionamento: o botao ja estava apertado no boot
     * (o driver le o nivel inicial e so reporta mudancas). Ignora.
     */
    if (!pressed) {
        return;
    }

    pressed = false;
    (void)k_work_cancel_delayable(&hold_work);

    /* Depois do gesto completo, soltar nao gera evento */
    if (!held) {
        LOG_DBG("Botao solto antes do tempo");
        notify(UI_BUTTON_RELEASED);
    }
}

INPUT_CALLBACK_DEFINE(DEVICE_DT_GET(DT_PARENT(BUTTON_NODE)), button_input_cb, NULL);

int ui_button_init(ui_button_handler_t new_handler)
{
    if (!device_is_ready(keys_dev)) {
        LOG_ERR("Driver do botao indisponivel");
        return -ENODEV;
    }

    handler = new_handler;

    return 0;
}
