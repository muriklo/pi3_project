/*
 * SysCare - LED de alerta da pulseira
 *
 * Um unico k_work_delayable decide o estado do pino a partir do pedido
 * atual (aceso fixo do botao, ou o modo) e, no pisca, se reagenda para a
 * proxima troca. Como so ele escreve no pino, dois pedidos seguidos nunca
 * disputam o LED.
 */

#include "ui_led.h"

#include <zephyr/kernel.h>
#include <zephyr/sys/atomic.h>
#include <zephyr/drivers/gpio.h>
#include <zephyr/logging/log.h>

LOG_MODULE_REGISTER(ui_led, LOG_LEVEL_INF);

/* Pisca de alerta: 100 ms aceso a cada 2 s */
#define BLINK_ON_MS      100
#define BLINK_PERIOD_MS  2000

static const struct gpio_dt_spec led = GPIO_DT_SPEC_GET(DT_ALIAS(led_alerta), gpios);

static bool led_ready;

/* Pedidos (escritos por quem chama a API, lidos pelo work) */
static atomic_t mode = ATOMIC_INIT(UI_LED_OFF);
static atomic_t hold;
static atomic_t blink_restart;

/* Estado do pisca: so o work mexe */
static bool lit;

static struct k_work_delayable led_work;

static void led_update(struct k_work *work)
{
    k_timeout_t next = K_FOREVER;
    bool on;

    ARG_UNUSED(work);

    if (atomic_get(&hold)) {
        on = true;
    } else if (atomic_get(&mode) == UI_LED_BLINK) {
        /* Um pedido novo recomeca o pisca aceso; senao, alterna */
        on = atomic_clear(&blink_restart) ? true : !lit;
        next = K_MSEC(on ? BLINK_ON_MS : BLINK_PERIOD_MS - BLINK_ON_MS);
    } else {
        on = false;
    }

    lit = on;
    (void)gpio_pin_set_dt(&led, on);

    if (!K_TIMEOUT_EQ(next, K_FOREVER)) {
        k_work_reschedule(&led_work, next);
    }
}

/* Aplica um pedido novo ja, cancelando a espera do pisca */
static void led_request(void)
{
    if (!led_ready) {
        return;
    }

    atomic_set(&blink_restart, 1);
    k_work_reschedule(&led_work, K_NO_WAIT);
}

int ui_led_init(void)
{
    int err;

    if (!gpio_is_ready_dt(&led)) {
        LOG_ERR("GPIO do LED indisponivel");
        return -ENODEV;
    }

    err = gpio_pin_configure_dt(&led, GPIO_OUTPUT_INACTIVE);
    if (err) {
        LOG_ERR("Falha ao configurar o LED: %d", err);
        return err;
    }

    k_work_init_delayable(&led_work, led_update);
    led_ready = true;

    return 0;
}

void ui_led_set(enum ui_led_mode new_mode)
{
    atomic_set(&mode, new_mode);
    atomic_clear(&hold);    /* o modo novo encerra o aceso fixo */
    led_request();
}

void ui_led_hold(bool on)
{
    /* So age se mudou: soltar depois de uma troca de modo nao mexe no pisca */
    if (atomic_set(&hold, on) != on) {
        led_request();
    }
}
