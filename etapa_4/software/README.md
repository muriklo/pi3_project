# Software

Na Etapa 4, o *software* da Pulseira SysCare foi ajustado a partir dos testes com a pulseira e com celulares reais. O aplicativo ganhou uma interface nova, com o papel de cada celular escolhido pelo usuário, o aviso falado no celular da pessoa e o cancelamento do alerta pelo botão da pulseira. A API ganhou o cancelamento, a exclusão de pulseiras e a sessão sem prazo de validade. As telas e a tabela de correções estão na [Seção 5 do README da Etapa 4](../README.md#5-testes-e-correções-do-aplicativo).

> 📁 **Código e documentação técnica:** [Aplicativo](./app/README.md) · [API](./api/README.md) · **Protocolo BLE:** [ble_payload.md](./api/docs/ble_payload.md) · **Instaladores:** [APK 1.3.1](./app/apk/README.md)

## O que mudou

| Parte | Mudança | Por quê |
|---|---|---|
| Aplicativo | Papel do celular escolhido depois de entrar: **fica com quem usa a pulseira** ou **é de um responsável** | O celular de quem caiu tocava a sirene feita para chamar o responsável |
| Aplicativo | Barra inferior (Início, Histórico, Ajustes), pulseira em uma página só, alerta com os botões primeiro e **Verificar este celular** no lugar de Saúde do sistema | Menos toques e menos termos técnicos para a pessoa idosa e para o responsável |
| Aplicativo | Aviso falado no celular da pessoa, um canal de notificação por tipo de evento [1] | A pessoa não sabia se o pedido de ajuda tinha saído |
| Aplicativo e API | Cancelamento pelo botão da pulseira (evento `0x06`): a API encerra o alerta como falso alarme e avisa os responsáveis por *push*; o celular cala o aviso e manda o SMS de cancelamento só depois que a API aceita; no aplicativo do responsável, o alerta aparece como **Cancelado na pulseira** | Evitar que um falso positivo mobilize os responsáveis, sem deixar que um anúncio forjado cale uma queda real |
| Aplicativo e API | **Excluir pulseira** (`DELETE /v1/devices/{id}`), só para o dono | O identificador BLE é único, e uma pulseira regravada não podia ser cadastrada de novo |
| API | Sessão sem prazo de validade (`SYSCARE_JWT_EXPIRE_MINUTES=0`), aceitando também os *tokens* antigos | O celular da pessoa parava de repassar alertas depois de 7 dias (pendência P2 do aplicativo) |
| Aplicativo | Ícone próprio e APK também para celulares de 32 bits | O APK de 64 bits não instalava no celular de 32 bits usado nos testes |

O cancelamento segue a mesma regra de segurança do resto do sistema: quem confere a assinatura da pulseira é a API, e não o celular. Por isso o celular só age depois da resposta da API, e, sem internet, o alerta continua valendo. O formato do evento está na seção Cancelamento do [protocolo BLE](./api/docs/ble_payload.md).

## Servidor local

O tutorial [Servidor local](./servidor_local/README.md) mostra como rodar a API no próprio computador e testar o sistema com ela, com a pulseira ou sem ela.

## Testes

| Conjunto | Testes | O que cobre |
|---|:---:|---|
| Protocolo BLE (`app/packages/syscare_protocol`) | 45 | Decodificação e decisão de cada anúncio, com os vetores de bytes gerados pela API, inclusive os de cancelamento |
| Aplicativo (`app/test`) | 61 | Telas, fila de envio, SMS e *push*, o cancelamento de ponta a ponta com rádio, fila e API simulados e o aviso de cancelamento na tela do responsável |
| API (`api/tests`) | 40 | Rotas, assinatura, escalonamento e os 8 casos do cancelamento |

## Referências (links/datasheets/livros)

- [1] [ANDROID DEVELOPERS. Create and manage notification channels](https://developer.android.com/develop/ui/views/notifications/channels)

- [nRF Connect SDK](https://developer.nordicsemi.com/nRF_Connect_SDK/doc/2.4.2/nrf/getting_started/modifying.html#configure-application>)
