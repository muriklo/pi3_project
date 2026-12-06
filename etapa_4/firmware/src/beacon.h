/*
 * SysCare - anuncio BLE da pulseira (beacon)
 *
 * Monta o payload SysCare assinado (HMAC-SHA256 truncado), guarda o numero
 * de sequencia na flash e controla o advertising nao conectavel:
 *   - evento (queda, panico, cancelamento): seq avanca e o anuncio vai a
 *     cada 100 ms;
 *   - heartbeat: repete o seq atual e o anuncio vai a cada 2 s.
 *
 * Contrato: etapa_4/software/api/docs/ble_payload.md.
 *
 * Todas as funcoes devem ser chamadas da mesma thread (a do main).
 */

#ifndef BEACON_H_
#define BEACON_H_

#include <stdint.h>

/* Tipos de evento do protocolo SysCare (byte 5 do payload) */
#define SYSCARE_EVT_TEST         0x00
#define SYSCARE_EVT_FALL         0x01
#define SYSCARE_EVT_PANIC        0x02
#define SYSCARE_EVT_IMMOBILITY   0x03
#define SYSCARE_EVT_LOW_BATTERY  0x04
#define SYSCARE_EVT_HEARTBEAT    0x05
#define SYSCARE_EVT_CANCEL       0x06   /* cancela o evento de seq - 1 */

/**
 * Liga o Bluetooth, importa a chave do HMAC, le o seq da flash e inicia o
 * advertising de repouso (heartbeat a cada 2 s).
 *
 * @return 0 se o advertising esta no ar, ou erro negativo.
 */
int beacon_init(void);

/**
 * Anuncia um evento: avanca o seq, grava na flash e passa a anunciar a cada
 * 100 ms (se ja estava assim, so troca os dados).
 *
 * @param event     SYSCARE_EVT_* (nao o heartbeat).
 * @param impact_dg Impacto em decimos de g (0 quando nao se aplica).
 *
 * @return 0 ou erro negativo.
 */
int beacon_send_event(uint8_t event, uint8_t impact_dg);

/**
 * Anuncia um heartbeat com o seq atual e volta a anunciar a cada 2 s (se ja
 * estava assim, so troca os dados).
 *
 * @return 0 ou erro negativo.
 */
int beacon_send_heartbeat(void);

/** Numero de sequencia do ultimo evento anunciado. */
uint16_t beacon_seq(void);

#endif /* BEACON_H_ */
