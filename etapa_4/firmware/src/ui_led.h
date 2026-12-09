/*
 * SysCare - LED de alerta da pulseira (D7, alias led-alerta)
 *
 * Indica o estado para quem usa a pulseira:
 *   - UI_LED_OFF:   apagado (repouso);
 *   - UI_LED_BLINK: pisca 100 ms a cada 2 s (alerta no ar).
 *
 * Por cima do modo, ui_led_hold() mantem o LED aceso fixo enquanto o
 * botao esta sendo segurado; ao soltar, volta ao modo atual. Trocar o
 * modo tambem encerra o aceso fixo: o LED passa a mostrar o modo novo.
 *
 * Quem escreve no pino e so o work do LED, na workqueue do sistema: as
 * funcoes abaixo guardam o pedido e agendam o work, e podem ser chamadas
 * de qualquer thread (nao de ISR).
 */

#ifndef UI_LED_H_
#define UI_LED_H_

#include <stdbool.h>

enum ui_led_mode {
    UI_LED_OFF,
    UI_LED_BLINK,
};

/**
 * Configura o pino do LED como saida, apagado.
 *
 * @return 0 ou erro negativo (sem o LED, as outras funcoes nao fazem nada).
 */
int ui_led_init(void);

/**
 * Troca o modo do LED e encerra o aceso fixo, se houver. O pisca recomeca
 * com o LED aceso, para o aviso aparecer na hora.
 */
void ui_led_set(enum ui_led_mode mode);

/**
 * Liga (true) ou desliga (false) o aceso fixo do botao segurado, ate o
 * proximo ui_led_set().
 */
void ui_led_hold(bool on);

#endif /* UI_LED_H_ */
