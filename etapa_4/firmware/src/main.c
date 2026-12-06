
/*
 * SysCare - firmware integrado: acelerometro + botao + advertising BLE
 * XIAO nRF52840 / Zephyr / NCS 3.4.0
 *
 * O main so prepara o hardware e entrega o controle ao controlador
 * (src/controller.c), que liga o acelerometro e o botao e decide o que
 * a pulseira faz a cada evento:
 *   - beacon (src/beacon.c): payload SysCare assinado e advertising;
 *   - LED de alerta (src/ui_led.c) e botao (src/ui_button.c);
 *   - acelerometro, do modulo lib/ (servico srv_accelerometer).
 *
 * Em repouso a pulseira anuncia um heartbeat a cada 2 s; numa queda ou
 * no pedido de socorro (botao segurado 3 s), anuncia o evento a cada
 * 100 ms por 30 s, com o LED piscando.
 *
 * Para medir a autonomia, compile com o baixo_consumo.conf, que desliga
 * USB, console e logs (as chamadas LOG_* somem do binario).
 */

#include <zephyr/kernel.h>
#include <zephyr/devicetree.h>
#include <zephyr/pm/device.h>
#include <zephyr/logging/log.h>

#include "beacon.h"
#include "controller.h"
#include "ui_led.h"

/*
 * Mensagens pelo subsistema de log do Zephyr, e nao por printk: cada linha
 * sai com o tempo, o nivel e o modulo, e da para filtrar pelo nivel. As
 * mensagens repetidas a cada ciclo ficam em DBG; para ve-las, troque o
 * nivel abaixo por LOG_LEVEL_DBG.
 */
LOG_MODULE_REGISTER(syscare, LOG_LEVEL_INF);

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

int main(void)
{
    LOG_INF("SysCare Firmware");

    /* A flash externa nao e usada: dorme ja no boot */
    external_flash_sleep();

    /* Sem o LED a pulseira ainda anuncia: o erro so fica no log */
    (void)ui_led_init();

    /* Sem o anuncio no ar a pulseira nao serve para nada: para aqui */
    if (beacon_init()) {
        return 0;
    }

    /* Daqui em diante, tudo e tratado pelo controlador */
    controller_run();

    return 0;
}
