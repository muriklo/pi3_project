/*
 * SysCare - botao de alerta da pulseira (D5, alias botao-alerta)
 *
 * O botao tem um so gesto: segurar por CONFIG_SYSCARE_BUTTON_HOLD_MS
 * (3 s). O modulo entrega tres eventos ao handler:
 *   - UI_BUTTON_PRESSED:  comecou a segurar;
 *   - UI_BUTTON_RELEASED: soltou antes do tempo (gesto abandonado);
 *   - UI_BUTTON_HELD:     segurou o tempo todo. Sai uma vez por toque:
 *                         continuar segurando ou soltar depois nao gera
 *                         mais nada.
 *
 * O handler roda na workqueue do sistema: deve ser curto e nao bloquear.
 */

#ifndef UI_BUTTON_H_
#define UI_BUTTON_H_

enum ui_button_evt {
    UI_BUTTON_PRESSED,
    UI_BUTTON_RELEASED,
    UI_BUTTON_HELD,
};

typedef void (*ui_button_handler_t)(enum ui_button_evt evt);

/**
 * Confere o driver do botao e registra o handler dos eventos.
 *
 * @return 0 ou erro negativo (sem o botao, nenhum evento chega).
 */
int ui_button_init(ui_button_handler_t handler);

#endif /* UI_BUTTON_H_ */
