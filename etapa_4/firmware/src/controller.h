/*
 * SysCare - controlador da pulseira (maquina de estados do alerta)
 *
 *   REPOUSO: heartbeat a cada 10 s (anuncio a cada 2 s), LED apagado.
 *     - queda               -> anuncia 0x01 (queda) e vai para ALERTA
 *     - segurar o botao 3 s -> anuncia 0x02 (panico) e vai para ALERTA
 *
 *   ALERTA: o anuncio do evento fica no ar a cada 100 ms, LED pisca
 *   100 ms a cada 2 s.
 *     - nova queda          -> ignorada (o alerta ja esta no ar)
 *     - segurar o botao 3 s -> anuncia 0x06 (cancelamento, falso
 *                              positivo) e vai para CANCELADO
 *     - fim dos 30 s        -> REPOUSO
 *
 *   CANCELADO: o cancelamento fica no ar a cada 100 ms, LED apagado.
 *     - queda               -> anuncia 0x01 e vai para ALERTA
 *     - segurar o botao 3 s -> anuncia 0x02 e vai para ALERTA
 *     - fim dos 30 s        -> REPOUSO
 *
 * Em qualquer estado, o LED fica aceso fixo enquanto o botao e segurado.
 * O gesto so vale no estado em que o toque comecou: se o estado mudou
 * durante o toque, e preciso soltar e segurar de novo.
 *
 * O controlador liga as fontes de eventos (acelerometro e botao) e trata
 * todos os eventos numa fila, na thread que chamou controller_run(), na
 * ordem em que chegaram. As regras acima estao na tabela de transicoes
 * do controller.c.
 */

#ifndef CONTROLLER_H_
#define CONTROLLER_H_

/**
 * Liga o acelerometro e o botao, entra em REPOUSO e trata os eventos
 * para sempre. Chamar da thread do main, depois de beacon_init() e
 * ui_led_init().
 */
void controller_run(void);

#endif /* CONTROLLER_H_ */
