# SysCare - Firmware da Pulseira

> Documento trazido da [Etapa 3](../../etapa_3/firmware/README.md) junto com o código, que segue evoluindo nesta pasta. As implementações da Etapa 4 estão resumidas na seção 1.1. As figuras dos testes da Etapa 3 continuam na pasta dela.

## 1. Visão geral

O firmware da pulseira SysCare é desenvolvido para a placa **Seeed Studio XIAO nRF52840**, utilizando o nRF Connect SDK (NCS) 3.4 e o sistema operacional Zephyr RTOS [1].

O desenvolvimento foi dividido em três aplicações, que compartilham um módulo comum:

- **ble_advertising**: testes da comunicação Bluetooth Low Energy (BLE), com o advertising e o protocolo de dados, usando quedas simuladas.
- **acc_validation**: testes da comunicação com o acelerômetro IIM-42351 [2] e dos seus recursos de detecção de queda.
- **firmware integrado** (raiz da pasta): reúne a comunicação BLE, o acelerômetro, o botão e o LED em uma única aplicação, que é a gravada na pulseira.

A estratégia foi validar cada componente individualmente antes da integração, facilitando a depuração e a identificação de problemas.

### 1.1. O que mudou na Etapa 4

- **Botão e LED (seção 3.3):** dois módulos novos, para o botão de alerta e o LED da pulseira.
- **Evento de cancelamento (seção 3.1):** novo código `0x06` no protocolo BLE.
- **Código em módulos (seção 4.1):** a aplicação, que ficava inteira em `main.c`, foi separada por função.
- **Máquina de estados do alerta (seção 4.3):** pedido de socorro e cancelamento pelo botão, LED durante o alerta e novas quedas ignoradas enquanto o alerta está no ar.
- **Consumo (seção 4.5):** intervalo de anúncio variável, flash externa em baixo consumo e um build próprio para medir a autonomia.
- **Logs (seção 4.5):** o `printk` deu lugar ao subsistema de log do Zephyr nas três aplicações.

## 2. Estrutura do repositório

A organização da pasta `etapa_4/firmware` está resumida na Tabela 1.

<div align="center">

| Pasta ou arquivo | Conteúdo |
|---|---|
| raiz (`src/`, `prj.conf`, `app.overlay`) | Firmware integrado: acelerômetro, botão, LED e advertising BLE assinado |
| `Kconfig` | Opções da aplicação: tempo do gesto do botão e duração do alerta |
| `baixo_consumo.conf` | Configuração somada ao build para medir a autonomia (seção 4.5) |
| `ble_advertising/` | Teste do advertising BLE com quedas simuladas |
| `acc_validation/` | Validação do acelerômetro, em cinco fases |
| `lib/` | Módulo compartilhado: driver do IIM-42351, acesso ao SPI e ao GPIO, serviço do acelerômetro e a ligação dos pinos no devicetree |

<p>Tabela 1 - Organização da pasta do firmware</p>
</div>

## 3. Testes individuais

### 3.1. Testes do Bluetooth Low Energy

Esta etapa teve como objetivo validar a inicialização do Bluetooth, a transmissão de dados por advertising e o protocolo de comunicação SysCare, antes da integração com o acelerômetro.

#### Protocolo SysCare BLE

O payload possui 14 bytes, organizados conforme a Tabela 2. Os campos de 16 bits são transmitidos em little-endian.

<div align="center">

| Bytes | Campo | Descrição |
|---|---|---|
| `[0]` | Versão | Versão do protocolo (`0x01`) |
| `[1..4]` | ID da pulseira | Identificador de 32 bits do dispositivo |
| `[5]` | Evento | Tipo de evento transmitido (Tabela 3) |
| `[6..7]` | Sequência | Número do último evento: avança na queda, no pedido de socorro e no cancelamento, e o heartbeat repete o valor |
| `[8]` | Bateria | Nível de bateria, em % |
| `[9]` | Impacto | Intensidade do impacto, em décimos de g |
| `[10..13]` | Assinatura | HMAC-SHA256 dos bytes 0 a 9, truncado em 4 bytes [3] |

<p>Tabela 2 - Payload do protocolo SysCare BLE</p>
</div>

<div align="center">

| Código | Evento |
|---|---|
| `0x00` | Teste |
| `0x01` | Queda |
| `0x02` | Botão de pânico |
| `0x03` | Imobilidade |
| `0x04` | Bateria baixa |
| `0x05` | Heartbeat |
| `0x06` | Cancelamento |

<p>Tabela 3 - Tipos de evento</p>
</div>

O cancelamento foi acrescentado na Etapa 4. Ele leva o número de sequência seguinte ao do alerta, e é por essa diferença que a API sabe qual alerta cancelar. Os códigos de teste, imobilidade e bateria baixa fazem parte do protocolo, mas o firmware ainda não envia esses eventos. O contrato completo entre o firmware, o aplicativo e a API está em [ble_payload.md](../software/api/docs/ble_payload.md).

#### Funcionamento do advertising

No teste da pasta `ble_advertising`, o advertising é iniciado uma única vez; depois disso, os dados são atualizados a cada evento, sem interromper a transmissão. As quedas eram simuladas e os quatro bytes finais ainda não levavam a assinatura.

Com esse código, foi feito um teste em conjunto com o aplicativo, em 22/10/2026 (Figura 1). O celular identificou a queda transmitida por BLE, tocou o alarme e enviou o SMS ao responsável. O servidor, porém, recusou o alerta, porque o anúncio não estava assinado.

<div align="center">
  <img src="../img/teste_ble_e_aplicativo.png" alt="Teste do advertising BLE com o aplicativo" width="55%">
  <p>Figura 1 - Teste do advertising BLE com o aplicativo: alarme no celular e SMS recebido pelo responsável</p>
</div>

### 3.2. Testes do acelerômetro

Esta etapa foi dedicada à comunicação com o acelerômetro **TDK IIM-42351** [2], ligado à placa pelo barramento SPI. A validação foi feita de forma incremental, em cinco fases, antes da integração com o BLE:

1. **Identificação (WHO_AM_I):** leitura do registrador de identificação, para confirmar que a comunicação SPI está funcionando.
2. **Leitura em mg:** leitura das acelerações nos três eixos, convertidas para mg, conferindo os valores com a placa em repouso (módulo próximo de 1000 mg).
3. **Leitura em FIFO:** leitura das amostras pela FIFO do sensor, em vez de leitura direta dos registradores, reduzindo o trabalho do microcontrolador.
4. **Interrupções:** configuração do pino de interrupção do sensor, para que o nRF52840 seja avisado de um evento sem precisar ler o sensor continuamente.
5. **Queda livre (APEX):** uso do detector de queda livre do próprio sensor para identificar quedas e medir a sua duração.

#### Detecção de queda livre

A detecção é feita pelo recurso APEX do IIM-42351. Durante uma queda livre, a aceleração medida cai para perto de zero; ao final, o impacto causa um pico de aceleração. O sensor usa dois limiares para reconhecer essas duas fases e, ao concluir a detecção, sinaliza o evento por interrupção. Os parâmetros aplicados estão na Tabela 4.

<div align="center">

| Parâmetro | Valor | Função |
|---|---|---|
| Início (low-g) | 500 mg | A queda livre começa quando a aceleração cai abaixo desse valor |
| Impacto (high-g) | 3000 mg | A queda termina com uma aceleração acima desse valor |
| Altura | 13 a 201 cm | Quedas fora dessa faixa são descartadas |
| Debounce | 1000 ms | Após uma detecção, novos eventos são ignorados nesse intervalo |

<p>Tabela 4 - Parâmetros da detecção de queda livre</p>
</div>

A saída é a **duração** da queda livre e a **altura estimada** por ela, pela relação da queda livre sem resistência do ar:

<div align="center">
h = (g · t²) / 2
</div>

#### Resultados

Com a placa em repouso, as leituras dos três eixos resultaram em módulo próximo de 1000 mg, como esperado para a aceleração da gravidade. O teste de queda consistiu em soltar a placa sobre uma almofada, para proteger o hardware, e observar o resultado no terminal serial. A Figura 2 mostra os dois registros: foram detectadas 5 quedas livres, com o contador atualizado a cada evento (Tabela 5). As alturas estimadas ficaram dentro da faixa configurada, e o módulo mostrou-se capaz de detectar a queda e medir a sua duração.

<div align="center">

| Queda | Duração (ms) | Altura estimada (cm) |
|---|---|---|
| 1 | 256 | ~32 |
| 2 | 274 | ~37 |
| 3 | 330 | ~53 |
| 4 | 162 | ~13 |
| 5 | 192 | ~18 |

<p>Tabela 5 - Quedas livres registradas</p>
</div>

<div align="center">
  <img src="../../etapa_3/img/registro_quedas_terminal.png" alt="Quedas livres registradas no terminal" width="70%">
  <img src="../../etapa_3/img/teste_terminal_acelerometro_dados.png" alt="Leituras dos três eixos do acelerômetro com a placa em repouso" width="70%">
  <p>Figura 2 - Testes de detecção de queda livre e leitura dos dados do acelerômetro</p>
</div>

### 3.3. Testes do botão e do LED

O botão de alerta e o LED, previstos no esquemático desde a Etapa 2, passaram a ser usados pelo firmware na Etapa 4. Cada um ganhou um módulo próprio, testado na placa antes da integração:

- **Botão (`ui_button`, pino D5):** ativo em nível baixo, com o pull-up e o filtro RC na própria placa. O driver `gpio-keys` do Zephyr ainda filtra os repiques por software (30 ms). O módulo reconhece um único gesto, **segurar o botão por 3 s**: soltar antes não aciona nada, e continuar segurando não repete o gesto.
- **LED (`ui_led`, pino D7):** fica apagado em repouso e pisca durante um alerta (100 ms aceso a cada 2 s). Enquanto o botão é segurado, fica aceso fixo, para a pessoa saber que o toque foi reconhecido.

A Figura 3 mostra o LED aceso depois de uma queda. Na Figura 4, o driver informa o botão pressionado (`value=1`) e solto (`value=0`), e o módulo avisa quando o toque completa 3000 ms. Os dois registros são anteriores à máquina de estados (seção 4.3), quando o gesto só acionava o LED; por isso o log não traz o pedido de socorro nem o cancelamento.

<div align="center">
  <img src="../img/captura_led_queda.png" alt="LED da pulseira aceso depois de uma queda" width="45%">
  <p>Figura 3 - LED aceso depois da detecção de uma queda</p>
</div>

<div align="center">
  <img src="../img/log_acionamento_do_botao.png" alt="Log do gesto de segurar o botão por 3 segundos" width="70%">
  <p>Figura 4 - Registro do gesto de segurar o botão por 3 s</p>
</div>

## 4. Firmware integrado

A aplicação da raiz da pasta reúne os módulos validados: a comunicação BLE (seção 3.1), a detecção de queda pelo acelerômetro (seção 3.2) e o botão e o LED (seção 3.3). Com a integração, os eventos de queda passaram a ser gerados pela detecção real do sensor.

### 4.1. Módulos

Na Etapa 4, a aplicação, que ficava inteira em `main.c`, foi dividida em módulos com uma função cada (Tabela 6), o que facilita testar e alterar cada parte separadamente.

<div align="center">

| Módulo | Função |
|---|---|
| `main` | Coloca a flash externa em baixo consumo, inicia o LED e o anúncio BLE e entrega o controle ao `controller` |
| `controller` | Máquina de estados do alerta: recebe os eventos e decide o que a pulseira faz |
| `beacon` | Monta e assina o payload, guarda o número de sequência na flash e controla o advertising |
| `ui_button` | Reconhece o gesto de segurar o botão por 3 s |
| `ui_led` | Controla o LED de alerta |

<p>Tabela 6 - Módulos do firmware integrado (pasta <code>src/</code>)</p>
</div>

Os eventos do acelerômetro, do botão e dos temporizadores entram em uma única fila, e o `controller` os trata um por vez, na ordem em que chegaram. Se o acelerômetro ou o botão falhar na inicialização, a pulseira segue funcionando com o outro, e o erro fica no log.

### 4.2. Funcionamento

A integração é baseada em interrupção, o que dispensa a leitura contínua do sensor e reduz o consumo, requisito importante para um dispositivo vestível:

1. O IIM-42351 detecta a queda livre pelo recurso APEX, com os parâmetros da Tabela 4, e sinaliza o evento no pino INT1, ligado ao pino D2 da XIAO.
2. O nRF52840 recebe a interrupção e apenas agenda um trabalho na fila de trabalhos do sistema (work queue), mantendo a rotina de interrupção curta.
3. Fora da interrupção, o firmware lê o status do sensor, confirma a queda, obtém a duração e a altura estimada e coloca o evento na fila do `controller`.
4. O `controller` passa a pulseira para o estado de alerta (seção 4.3), e o `beacon` avança o número de sequência, grava-o na memória flash, monta o payload com o evento **Queda (`0x01`)** e calcula a assinatura com a chave gerada no cadastro da pulseira. O campo de impacto ainda leva um valor fixo de 15,0 g, porque o sensor mede a duração da queda, e não a intensidade do impacto.
5. Em repouso, a pulseira atualiza o heartbeat a cada 10 s e anuncia a cada 2 s. Depois de uma queda, anuncia a cada 100 ms por 30 s, mantendo no ar o anúncio da queda, e então volta ao repouso. O advertising só é reiniciado na troca de intervalo; nos outros casos, os dados são atualizados sem interromper a transmissão.

O número de sequência identifica cada ocorrência: o aplicativo e o servidor reconhecem as retransmissões da mesma queda e alarmam uma única vez. Como fica gravado na flash, ele continua válido depois de um reinício da pulseira. A assinatura impede que outro rádio imite a pulseira e dispare um alerta falso.

### 4.3. Máquina de estados do alerta

O comportamento da pulseira é definido por três estados (Tabela 7). O mesmo gesto, segurar o botão por 3 s, pede socorro quando não há alerta e cancela quando há um.

<div align="center">

| Estado | Anúncio no ar | LED | Queda detectada | Botão segurado por 3 s | Fim dos 30 s |
|---|---|---|---|---|---|
| **REPOUSO** | Heartbeat, a cada 2 s | Apagado | Anuncia `0x01` e vai para ALERTA | Anuncia `0x02` e vai para ALERTA | - |
| **ALERTA** | Queda ou pedido de socorro, a cada 100 ms | Pisca | Ignorada | Anuncia `0x06` e vai para CANCELADO | Volta para REPOUSO |
| **CANCELADO** | Cancelamento, a cada 100 ms | Apagado | Anuncia `0x01` e vai para ALERTA | Anuncia `0x02` e vai para ALERTA | Volta para REPOUSO |

<p>Tabela 7 - Estados da pulseira e resposta a cada evento</p>
</div>

Algumas regras completam a tabela:

- **Queda durante um alerta é ignorada**, para que os quiques da pulseira no chão não gerem alertas repetidos da mesma queda. Os limiares do sensor (Tabela 4) não foram alterados.
- **O alerta não espera o cancelamento.** A queda é anunciada na hora, e a pessoa tem os 30 s do alerta para cancelar; o cancelamento é um novo evento, que a API usa para encerrar o alerta como falso alarme e avisar os responsáveis.
- **O gesto só vale no estado em que o toque começou.** Se a pessoa cair enquanto segura o botão, é preciso soltar e segurar de novo, o que evita cancelar sem querer uma queda que acabou de acontecer.

As transições ficam em uma tabela no arquivo `controller.c`, e mudar o comportamento da pulseira é mudar essa tabela. Os dois tempos são opções do `Kconfig`: `SYSCARE_BUTTON_HOLD_MS` (3000 ms) e `SYSCARE_ALERT_DURATION_S` (30 s).

### 4.4. Resultados

Em 04/11/2026, a queda detectada pelo acelerômetro foi transmitida já assinada, aceita pelo servidor na nuvem e entregue por *push* aos responsáveis; um deles, em outra rede, confirmou o atendimento em menos de 30 s (Figura 5).

<div align="center">
  <img src="../../etapa_3/img/teste_pulseira_push.jpg" alt="Alerta da queda detectada pela pulseira" width="35%">
  <p>Figura 5 - Alerta da queda detectada pelo acelerômetro, recebido no celular (<a href="../../etapa_3/img/teste_pulseira_push.mp4">vídeo</a>)</p>
</div>

Em 05/11/2026, com o protótipo da pulseira montado, o teste foi repetido: a queda foi detectada, transmitida por BLE e recebida pelo aplicativo, e o responsável foi avisado por SMS (Gif 1).

<div align="center">
  <img src="../../etapa_3/img/teste_queda.gif" alt="Teste de funcionamento do protótipo completo" width="80%">
  <p>Gif 1 - Teste de funcionamento do protótipo completo</p>
</div>

Na Etapa 4, a detecção foi testada de novo com a nova PCI (Figura 6). Foram registradas quedas de 158 ms (~12 cm, junto do limite mínimo configurado) e de 266 ms (~35 cm). Cada uma avançou o número de sequência e foi anunciada com o evento `0x01`, e os heartbeats seguintes repetiram o número da última queda, como previsto.

<div align="center">
  <img src="../img/log_deteccao_queda.png" alt="Log com duas quedas detectadas e os heartbeats entre elas" width="70%">
  <p>Figura 6 - Registro de duas quedas detectadas com a nova PCI</p>
</div>

<!-- EQUIPE: incluir aqui o log da versão final, com "PEDIDO DE SOCORRO pelo botao" (0x02),
     "ALERTA CANCELADO pelo botao" (0x06) e uma queda ignorada durante o ALERTA. -->

### 4.5. Consumo

Para estimar a autonomia real da pulseira, o firmware foi revisado para manter ligados apenas os consumidores necessários à sua função, conforme a Tabela 8.

<div align="center">

| Consumidor | Situação |
|---|---|
| Rádio (advertising) | A cada 2 s em repouso e a cada 100 ms só nos 30 s de um alerta ou de um cancelamento; antes, anunciava a cada 100 ms o tempo todo |
| Flash externa da XIAO (P25Q16H) | Posta em modo de baixo consumo (*deep power-down*) no início, pois não é usada: o número de sequência fica na flash interna |
| UART | Já desligada no devicetree, porque o seu pino alimenta o acelerômetro |
| LED | Apagado em repouso; em um alerta, aceso só 100 ms a cada 2 s |
| Botão | Detectado pelo nível do pino (*SENSE*), que gasta menos que um canal de interrupção dedicado; o ganho só aparece quando a interrupção do acelerômetro também deixar de usar um canal |
| USB, console e logs | Desligados no build de baixo consumo e mantidos no de desenvolvimento, para depuração |
| Regulador e relógio | A placa já usa o conversor DC/DC e o cristal de 32 kHz, as opções de menor consumo |
| Acelerômetro | Mantido, pois é o detector de queda. A queda livre roda a 500 Hz, com o processador interno do sensor sem economia de energia, como pede a seção 8.5 do datasheet [2]; é o principal ponto a avaliar nas medições |

<p>Tabela 8 - Consumidores revisados no firmware</p>
</div>

O mesmo código gera dois builds. O de desenvolvimento mantém o console pela USB e os logs: as mensagens do firmware usam o subsistema de log do Zephyr, e não o `printk`, então cada linha sai com o tempo, o nível (informação, aviso ou erro) e o módulo de origem. O de baixo consumo soma o arquivo `baixo_consumo.conf` à configuração (no nRF Connect for VS Code, em *Extra Kconfig fragments*) e retira a pilha USB, o console, os logs e as mensagens de inicialização. A gravação continua pelo bootloader UF2. Para medir, a pulseira deve ser alimentada pela bateria, com a USB desconectada, e a corrente deve ser medida em série com a bateria, por exemplo com o Power Profiler Kit II; com a USB ligada, o carregador e o regulador da placa entram na medida.

### 4.6. Limitações e próximos passos

- **Autonomia:** a corrente ainda não foi medida. Falta medi-la com o build de baixo consumo e avaliar um modo de menor consumo para a detecção de queda no acelerômetro, revalidando as quedas.
- **Nível da bateria:** o valor enviado é simulado. Começa em 100% e perde 1% a cada atualização do anúncio, chegando a 0% em cerca de 17 minutos de repouso. Falta ler a tensão real.
- **Intensidade do impacto:** toda queda leva o valor fixo de 15,0 g. Falta medir o pico de aceleração.
- **Imobilidade e bateria baixa:** têm código no protocolo, mas ainda não são detectadas.
- **Alerta prolongado:** o protocolo prevê mais 5 minutos de anúncio a cada 500 ms depois dos 30 s iniciais; hoje a pulseira volta direto ao repouso.
- **Identificação da pulseira:** o ID e a chave são definidos no código, então cada pulseira precisa de uma compilação própria.

## Referências (links/datasheets/livros)

- [1] [NORDIC SEMICONDUCTOR. nRF Connect SDK - Documentation](https://docs.nordicsemi.com/bundle/ncs-latest/page/nrf/index.html)

- [2] [TDK INVENSENSE. High-performance 3-Axis SmartIndustrial™ Accelerometer MEMS Device for Industrial Applications (IIM-42351)](https://product.tdk.com/system/files/dam/doc/product/sensor/mortion-inertial/accelero/data_sheet/ds-000441-iim-42351-typ-v1.2.pdf)

- [3] [KRAWCZYK, H.; BELLARE, M.; CANETTI, R. RFC 2104 - HMAC: Keyed-Hashing for Message Authentication](https://datatracker.ietf.org/doc/html/rfc2104)
