/*
 * SysCare - controlador da pulseira (maquina de estados do alerta)
 *
 * Todos os eventos da pulseira chegam aqui, por uma fila:
 *   - queda, do acelerometro (workqueue do sistema);
 *   - botao pressionado, solto e segurado (workqueue do sistema);
 *   - heartbeat e fim do anuncio, de dois k_timer (ISR).
 * As fontes so colocam o evento na fila, sem esperar. O controlador tira
 * os eventos numa unica thread e chama a acao da tabela de transicoes;
 * e o unico que mexe no beacon e no modo do LED, entao nada aqui precisa
 * de trava.
 *
 * O comportamento inteiro esta na tabela: para mudar o que a pulseira
 * faz, mude a tabela (e, se preciso, o que cada estado liga em enter()).
 */

#include "controller.h"

#include <stdbool.h>
#include <stddef.h>
#include <stdint.h>

#include <zephyr/kernel.h>
#include <zephyr/sys/util.h>
#include <zephyr/logging/log.h>

#include "beacon.h"
#include "srv_accelerometer.h"
#include "ui_button.h"
#include "ui_led.h"

LOG_MODULE_REGISTER(controller, LOG_LEVEL_INF);

/* =========================================================
 * Parametros
 * ========================================================= */

/* Em repouso, um heartbeat a cada 10 segundos */
#define HEARTBEAT_PERIOD    K_SECONDS(10)

/*
 * O anuncio de um evento (alerta ou cancelamento) fica no ar a cada
 * 100 ms por este tempo, sem ser trocado pelo heartbeat, para os
 * celulares por perto terem varias chances de ouvir. Depois a pulseira
 * volta ao repouso. E tambem a janela para cancelar um alerta.
 */
#define ANNOUNCE_DURATION   K_SECONDS(CONFIG_SYSCARE_ALERT_DURATION_S)

/*
 * O sensor nao mede a intensidade do impacto, so a duracao da queda (e
 * dela a altura). Mantem o valor fixo da simulacao (15,0 g) para o app se
 * comportar como no teste anterior.
 */
#define FALL_IMPACT_DG      150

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

/* =========================================================
 * Estados e eventos
 * ========================================================= */

enum state {
    REPOUSO,
    ALERTA,
    CANCELADO,
    ANY,        /* so na tabela: "qualquer estado" / "continua no mesmo" */
};

static const char *const state_name[] = {
    [REPOUSO] = "REPOUSO",
    [ALERTA] = "ALERTA",
    [CANCELADO] = "CANCELADO",
};

enum event {
    EVT_FALL,               /* queda detectada */
    EVT_BUTTON_PRESSED,     /* comecou a segurar o botao */
    EVT_BUTTON_RELEASED,    /* soltou antes do tempo */
    EVT_BUTTON_HELD,        /* segurou o tempo todo (gesto) */
    EVT_HEARTBEAT,          /* timer de 10 s */
    EVT_ANNOUNCE_END,       /* timer de 30 s */
};

static const char *const event_name[] = {
    [EVT_FALL] = "queda",
    [EVT_BUTTON_PRESSED] = "botao pressionado",
    [EVT_BUTTON_RELEASED] = "botao solto",
    [EVT_BUTTON_HELD] = "botao segurado",
    [EVT_HEARTBEAT] = "heartbeat",
    [EVT_ANNOUNCE_END] = "fim do anuncio",
};

struct controller_evt {
    uint8_t type;               /* enum event */
    uint16_t fall_duration_ms;  /* so na queda */
    uint16_t fall_height_cm;    /* so na queda */
};

/* =========================================================
 * Tabela de transicoes
 * ========================================================= */

typedef void (*action_t)(const struct controller_evt *evt);

static void send_heartbeat(const struct controller_evt *evt);
static void send_fall(const struct controller_evt *evt);
static void send_panic(const struct controller_evt *evt);
static void send_cancel(const struct controller_evt *evt);
static void press_start(const struct controller_evt *evt);
static void press_end(const struct controller_evt *evt);
static void gesture_ignored(const struct controller_evt *evt);

struct transition {
    enum state state;
    enum event event;
    action_t action;        /* NULL = nenhuma */
    enum state next;
};

/*
 * Para cada estado, o que cada evento faz. A linha do estado atual vale
 * antes da linha ANY do mesmo evento; evento sem linha nenhuma e
 * ignorado (ex.: queda durante o ALERTA). Ao mudar de estado, enter()
 * liga o LED e os timers do estado novo.
 */
static const struct transition table[] = {
    /* estado    evento               acao             proximo   */
    { REPOUSO,   EVT_HEARTBEAT,       send_heartbeat,  REPOUSO   },
    { REPOUSO,   EVT_FALL,            send_fall,       ALERTA    },
    { REPOUSO,   EVT_BUTTON_HELD,     send_panic,      ALERTA    },

    { ALERTA,    EVT_BUTTON_HELD,     send_cancel,     CANCELADO },
    { ALERTA,    EVT_ANNOUNCE_END,    NULL,            REPOUSO   },

    { CANCELADO, EVT_FALL,            send_fall,       ALERTA    },
    { CANCELADO, EVT_BUTTON_HELD,     send_panic,      ALERTA    },
    { CANCELADO, EVT_ANNOUNCE_END,    NULL,            REPOUSO   },

    /* Em qualquer estado: LED aceso enquanto o botao e segurado */
    { ANY,       EVT_BUTTON_PRESSED,  press_start,     ANY       },
    { ANY,       EVT_BUTTON_RELEASED, press_end,       ANY       },
    { ANY,       EVT_BUTTON_HELD,     gesture_ignored, ANY       },
};

/* =========================================================
 * Fontes de eventos (so colocam o evento na fila)
 * ========================================================= */

K_MSGQ_DEFINE(evt_q, sizeof(struct controller_evt), 10, 4);

static void post(const struct controller_evt *evt)
{
    if (k_msgq_put(&evt_q, evt, K_NO_WAIT)) {
        LOG_WRN("Fila de eventos cheia: %s perdido", event_name[evt->type]);
    }
}

static void post_type(enum event type)
{
    struct controller_evt evt = { .type = type };

    post(&evt);
}

static void on_acc_event(const acc_event_t *acc)
{
    if (acc->type != ACC_EVENT_FREEFALL) {
        return;
    }

    struct controller_evt evt = {
        .type = EVT_FALL,
        .fall_duration_ms = acc->duration_ms,
        .fall_height_cm = acc->height_cm,
    };

    post(&evt);
}

static void on_button(enum ui_button_evt button)
{
    switch (button) {
    case UI_BUTTON_PRESSED:
        post_type(EVT_BUTTON_PRESSED);
        break;
    case UI_BUTTON_RELEASED:
        post_type(EVT_BUTTON_RELEASED);
        break;
    case UI_BUTTON_HELD:
        post_type(EVT_BUTTON_HELD);
        break;
    }
}

static void heartbeat_expired(struct k_timer *timer)
{
    ARG_UNUSED(timer);
    post_type(EVT_HEARTBEAT);
}

static void announce_expired(struct k_timer *timer)
{
    ARG_UNUSED(timer);
    post_type(EVT_ANNOUNCE_END);
}

static K_TIMER_DEFINE(heartbeat_timer, heartbeat_expired, NULL);
static K_TIMER_DEFINE(announce_timer, announce_expired, NULL);

static int accelerometer_start(void)
{
    int err = srv_accelerometer_init(on_acc_event);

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
            freefall_cfg.min_height_cm, freefall_cfg.max_height_cm);

    return 0;
}

/* =========================================================
 * Acoes
 * ========================================================= */

static enum state state;

/*
 * O toque atual ainda vale? O gesto so vale no estado em que o toque
 * comecou: qualquer mudanca de estado durante o toque (caiu enquanto
 * segurava, ou o alerta acabou) o invalida, e e preciso soltar e segurar
 * de novo.
 */
static bool press_valid;

/* Anuncia um evento: seq novo, a cada 100 ms */
static void announce(uint8_t event, uint8_t impact_dg)
{
    int err = beacon_send_event(event, impact_dg);

    if (err) {
        LOG_ERR("Falha ao anunciar o evento 0x%02x: %d", event, err);
        return;
    }
    LOG_INF("Evento 0x%02x no ar, seq %u", event, (unsigned int)beacon_seq());
}

static void send_heartbeat(const struct controller_evt *evt)
{
    ARG_UNUSED(evt);

    int err = beacon_send_heartbeat();

    if (err) {
        LOG_ERR("Falha ao anunciar o heartbeat: %d", err);
        return;
    }
    LOG_INF("Heartbeat, seq %u", (unsigned int)beacon_seq());
}

static void send_fall(const struct controller_evt *evt)
{
    LOG_INF("QUEDA DETECTADA: duracao %u ms, altura estimada ~%u cm",
            (unsigned int)evt->fall_duration_ms,
            (unsigned int)evt->fall_height_cm);
    announce(SYSCARE_EVT_FALL, FALL_IMPACT_DG);
}

static void send_panic(const struct controller_evt *evt)
{
    ARG_UNUSED(evt);

    LOG_INF("PEDIDO DE SOCORRO pelo botao");
    announce(SYSCARE_EVT_PANIC, 0);
}

/*
 * Falso positivo: o cancelamento leva o seq seguinte ao do alerta, e o
 * app e a API cancelam o alerta de seq - 1.
 */
static void send_cancel(const struct controller_evt *evt)
{
    ARG_UNUSED(evt);

    LOG_INF("ALERTA CANCELADO pelo botao (alerta seq %u)",
            (unsigned int)beacon_seq());
    announce(SYSCARE_EVT_CANCEL, 0);
}

static void press_start(const struct controller_evt *evt)
{
    ARG_UNUSED(evt);

    press_valid = true;
    ui_led_hold(true);
}

static void press_end(const struct controller_evt *evt)
{
    ARG_UNUSED(evt);

    ui_led_hold(false);
}

static void gesture_ignored(const struct controller_evt *evt)
{
    LOG_INF("Gesto sem acao em %s", state_name[state]);
    press_end(evt);
}

/* =========================================================
 * Maquina de estados
 * ========================================================= */

/*
 * O que cada estado liga ao entrar. Trocar o modo do LED tambem encerra
 * o aceso fixo do botao: o LED passa a mostrar o estado novo.
 */
static void enter(enum state s)
{
    k_timer_stop(&heartbeat_timer);
    k_timer_stop(&announce_timer);

    switch (s) {
    case REPOUSO:
        ui_led_set(UI_LED_OFF);
        send_heartbeat(NULL);
        k_timer_start(&heartbeat_timer, HEARTBEAT_PERIOD, HEARTBEAT_PERIOD);
        break;
    case ALERTA:
        ui_led_set(UI_LED_BLINK);
        k_timer_start(&announce_timer, ANNOUNCE_DURATION, K_NO_WAIT);
        break;
    case CANCELADO:
        ui_led_set(UI_LED_OFF);
        k_timer_start(&announce_timer, ANNOUNCE_DURATION, K_NO_WAIT);
        break;
    default:
        break;
    }
}

/* A linha do estado atual; senao, a linha ANY do evento; senao, NULL */
static const struct transition *find(enum state s, uint8_t event)
{
    const struct transition *any = NULL;

    for (size_t i = 0; i < ARRAY_SIZE(table); i++) {
        if (table[i].event != event) {
            continue;
        }
        if (table[i].state == s) {
            return &table[i];
        }
        if (table[i].state == ANY && any == NULL) {
            any = &table[i];
        }
    }

    return any;
}

static void dispatch(const struct controller_evt *evt)
{
    /*
     * Aviso de um timer que ja foi parado ou reiniciado depois de
     * expirar (ficou na fila): so vale se expirou desde o ultimo inicio.
     */
    if (evt->type == EVT_ANNOUNCE_END &&
        k_timer_status_get(&announce_timer) == 0) {
        return;
    }

    /* Gesto comecado antes da ultima mudanca de estado nao vale */
    if (evt->type == EVT_BUTTON_HELD && !press_valid) {
        LOG_INF("Gesto ignorado: o estado mudou durante o toque");
        return;
    }

    const struct transition *t = find(state, evt->type);

    if (t == NULL) {
        LOG_INF("Evento ignorado em %s: %s", state_name[state],
                event_name[evt->type]);
        return;
    }

    if (t->action) {
        t->action(evt);
    }

    if (t->next != ANY && t->next != state) {
        LOG_INF("%s -> %s", state_name[state], state_name[t->next]);
        state = t->next;
        press_valid = false;
        enter(state);
    }
}

void controller_run(void)
{
    struct controller_evt evt;

    /*
     * Liga as fontes de eventos. Sem o acelerometro, a pulseira segue com
     * o botao e os heartbeats; sem o botao, com a deteccao de queda. Os
     * erros ficam no log.
     */
    (void)ui_button_init(on_button);
    (void)accelerometer_start();

    state = REPOUSO;
    enter(state);

    while (1) {
        k_msgq_get(&evt_q, &evt, K_FOREVER);
        dispatch(&evt);
    }
}
