# Etapa 4

A Etapa 4 corresponde à fase de testes, validação e aprimoramento do protótipo da Pulseira SysCare. O objetivo principal é avaliar o funcionamento dos componentes de hardware e software desenvolvidos nas etapas anteriores, identificando possíveis falhas e realizando as correções necessárias para melhorar a confiabilidade do produto. Nesta etapa, serão realizados testes de consumo energético, alcance da comunicação Bluetooth Low Energy (BLE) e funcionamento do acelerômetro. Também serão avaliados e corrigidos possíveis bugs identificados durante a integração dos componentes, além de melhorias na estrutura mecânica da pulseira. Por fim, serão realizados testes específicos do algoritmo de detecção de quedas e do aplicativo, buscando garantir o funcionamento adequado de todo o sistema.

## Desenvolvimento

### 1. Testes e validação do hardware

Nesta etapa, foram realizados testes para avaliar o funcionamento dos principais componentes eletrônicos da Pulseira SysCare. A validação foi dividida em três aspectos principais: consumo energético, alcance de comunicação BLE e funcionamento do acelerômetro.

#### 1.1 Modificações na placa de circuito impresso

Durante o desenvolvimento da nova versão do hardware, foram realizadas modificações na placa de circuito impresso, incluindo a fabricação de uma PCI de dupla face (Figura 1) e a adição de um conector dedicado à conexão das baterias (Figura 2).

<div align="center">
  <img src="./img/PCI_nova.png" alt="" width="47%">
  <img src="./img/PCI_nova1.png" alt="" width="45%">
  <p>Figura 1 - Nova fabricação da PCI com face dupla.</p>
</div>

<div align="center">
  <img src="./img/conector_bateria_pci.png" alt="Conector das baterias na placa" height="420">
  <img src="./img/baterias_novas.png" alt="Baterias novas, já com o conector" height="420">
  <p>Figura 2 - Adição do conector para conexão das baterias: na placa (à esquerda) e nas baterias novas (à direita).</p>
</div>


#### 1.2 Consumo energético

Medição da corrente consumida pelo circuito em diferentes condições de operação, incluindo repouso, comunicação BLE e processamento dos eventos do acelerômetro. O objetivo é avaliar o consumo energético do hardware e estimar a autonomia da bateria.

#### 1.3 Alcance de comunicação BLE

Avaliação da distância máxima de comunicação entre a pulseira e o dispositivo móvel, considerando diferentes condições de utilização e possíveis obstáculos. O objetivo é verificar a estabilidade da conexão e identificar limitações no alcance da comunicação sem fio.


<div align="center">
  <img src="./img/" alt="" width="70%">
  <p>Figura 3 - Aquisição do consumo energético do SysCare</p>
</div>


### 2. Otimização da estrutura mecânica

Com as modificações realizadas no hardware e o desenvolvimento de uma nova placa de circuito impresso (PCI), tornou-se necessária a adequação da estrutura mecânica da pulseira, de modo a garantir o correto acondicionamento dos componentes eletrônicos e a compatibilidade com as novas dimensões do conjunto.

Inicialmente, foi realizada uma modificação na estrutura inferior da carcaça (Figura 4), com o objetivo de melhorar o suporte e a fixação do parafuso responsável pelo fechamento do conjunto, proporcionando um encaixe mais adequado entre as partes da estrutura.

<div align="center">
  <img src="./img/parte_inferior_freecad.png" alt="" width="70%">
  <p>Figura 4 - Estrutura inferior do SysCare</p>
</div>

Outra alteração significativa ocorreu na estrutura mecânica central (Figura 5), cuja espessura foi aumentada de 13 mm para 17 mm. Essa modificação foi necessária devido às características de montagem da nova PCI, fabricada por meio de usinagem CNC. Embora tenha sido priorizada a utilização de componentes SMD, as limitações do processo de fabricação e as restrições de espaçamento entre os componentes impossibilitaram a implementação integral dessa tecnologia sem comprometer o isolamento elétrico e ocasionar possíveis curtos-circuitos. Dessa forma, tornou-se necessária a utilização de componentes com encapsulamento PTH (Pin Through Hole) em parte do circuito, exigindo maior espaço interno para sua acomodação.

Além disso, houve alterações no modelo de bateria utilizado (Figura 2, à direita), o que também demandou a ampliação do espaço interno disponível para garantir seu correto posicionamento e acomodação, sem interferir nos demais componentes.

<div align="center">
  <img src="./img/parte_central_freecad.png" alt="" width="70%">
  <p>Figura 5 - Estrutura central do SysCare</p>
</div>

Por fim, foi desenvolvida uma nova estrutura superior (tampa) para a pulseira (Figura 6), incorporando aberturas que permitem a visualização do LED de indicação e o acesso ao botão físico de acionamento. Essa alteração possibilitou integrar os elementos de interação com o usuário diretamente à carcaça, mantendo-os acessíveis durante a utilização do dispositivo.

<div align="center">
  <img src="./img/parte_superior_freecad.png" alt="" width="70%">
  <p>Figura 6 - Estrutura superior do SysCare</p>
</div>

As modificações realizadas resultaram em uma estrutura mecânica adaptada à nova configuração eletrônica, contemplando as necessidades de montagem, fixação e acesso aos elementos de interação do protótipo.

<div align="center">
  <img src="./img/peças3d.png" alt="" width="50%">
  <p>Figura 7 - Estruturas manufaturadas em 3D</p>
</div>

<div align="center">
  <img src="./img/pulseira.gif" alt="" width="80%">
  <p>GIF 1 - Montagem da pulseira</p>
</div>

<div align="center">
  <img src="./img/syscare_sem_tampa.png" alt="" width="80%">
  <img src="./img/syscare_com_tampa.png" alt="" width="80%">
  <p>Figura 8 - Montagem da pulseira</p>
</div>

### 3. Correção de bugs

Com a integração dos componentes de hardware e software, foram identificadas e corrigidas falhas que comprometiam o funcionamento e a estabilidade do sistema. Esta atividade envolveu ajustes no firmware, na comunicação BLE, na aquisição de dados do acelerômetro e na integração entre os diferentes componentes da pulseira.

As principais melhorias implementadas foram:

- **Correção das reinicializações inesperadas da placa:** atualização e ajustes no firmware para solucionar problemas que ocasionavam resets inesperados durante a execução do sistema.
- **Reestruturação do firmware:** a aplicação, antes concentrada em um único arquivo, foi dividida em módulos para o anúncio BLE, o controle do alerta, o botão e o LED, facilitando a manutenção, a compreensão e a evolução do código.
- **Otimização do consumo energético:** a pulseira passou a anunciar a cada 2 s em repouso, e a cada 100 ms apenas durante um alerta ou cancelamento; antes, anunciava a cada 100 ms o tempo todo. A memória flash externa, que não é usada, fica em modo de baixo consumo. As chamadas de `printk` foram substituídas pelo sistema de *log* do Zephyr, que é desligado, junto com a USB, na versão de baixo consumo do firmware.

> 📁 **Documentação do *Firmware*:** módulos, máquina de estados, consumo e limitações atuais em [Firmware](./firmware/README.md)

### 4. Testes e correções do algoritmo de detecção de queda

Foram realizados testes para avaliar o comportamento do algoritmo de detecção de quedas em diferentes condições de movimentação, considerando as leituras fornecidas pelo acelerômetro e os parâmetros utilizados para identificar possíveis eventos de queda.

Os limiares de detecção validados na Etapa 3 foram mantidos, e a correção foi feita no tratamento do evento. Nos testes anteriores, os quiques da pulseira no chão geravam mais de um alerta para a mesma queda; agora, novas quedas são ignoradas durante os 30 segundos em que o alerta está no ar.

A seguir, são apresentados os registros dos testes realizados, demonstrando a identificação de um evento de queda pelo algoritmo e sua respectiva saída de depuração (*log*).

<div align="center">   <img src="./img/deteccao_queda.gif" alt="" width="80%">   <p>GIF 2 - Demonstração do funcionamento do algoritmo de detecção de queda.</p> </div>

<div align="center">   <img src="./img/log_deteccao_queda.png" alt="" width="60%">   <p>Figura 9 - Registro em log da identificação de eventos de queda pelo sistema.</p> </div>

Além da detecção automática, foram implementadas e verificadas melhorias na interação com o usuário por meio do botão físico e da sinalização visual por LED. As funcionalidades contemplam:

- **Cancelamento de alertas:** durante os 30 segundos do alerta, segurar o botão físico por 3 segundos o cancela. O alerta é enviado assim que a queda é detectada; o cancelamento avisa os responsáveis de que foi um falso alarme (Seção 5.2).
- **Acionamento manual de emergência:** fora de um alerta, o mesmo gesto solicita ajuda manualmente, mesmo quando não ocorre a identificação automática de uma queda.
- **Sinalização visual:** o LED pisca enquanto o alerta está no ar e fica aceso enquanto o botão é segurado, fornecendo um retorno visual ao usuário.

A seguir, são apresentados os testes do botão e do LED: o gesto de segurar o botão por 3 segundos, o LED após uma queda e o registro de execução. Eles foram gravados antes da integração do gesto ao cancelamento e ao pedido de ajuda, que por isso não aparecem no *log*.

<div align="center">
  <img src="./img/cancelamento_via_botao.gif" alt="" width="80%">
  <p>GIF 3 - Demonstração do gesto de segurar o botão físico por 3 segundos.</p>
</div>

<div align="center">
  <img src="./img/captura_led_queda.png" alt="" width="50%">
  <p>Figura 10 - Sinalização visual por LED após a identificação de uma queda.</p>
</div>

<div align="center">
  <img src="./img/log_acionamento_do_botao.png" alt="" width="70%">
  <p>Figura 11 - Registro em log dos eventos associados ao acionamento do botão físico.</p>
</div>


### 5. Testes e correções do aplicativo

Os testes do aplicativo com a pulseira e com celulares reais mostraram problemas de uso e de funcionamento, que foram corrigidos nesta etapa. As mudanças estão na versão **1.3.1** do aplicativo, cujos instaladores ficam em [`software/app/apk`](./software/app/apk/README.md), e na API publicada na nuvem.

#### 5.1 Interface nova

A principal mudança foi separar os dois papéis do celular. Antes, o mesmo celular podia escutar a pulseira e receber os alertas, e o celular de quem caiu tocava a mesma sirene feita para chamar o responsável. Agora, logo depois de entrar, o usuário escolhe como aquele celular vai ser usado:

- **Fica com quem usa a pulseira**: escuta a pulseira por Bluetooth, envia o alerta à API e o SMS aos responsáveis e avisa em voz alta que o alerta foi enviado. Não recebe alertas.
- **É de um responsável**: recebe os alertas por *push* e toca a sirene, mesmo de longe. Não escuta a pulseira.

O papel aparece no topo de cada tela e pode ser trocado em Ajustes. Além disso:

- a navegação passou a ser uma barra inferior com **Início**, **Histórico** e **Ajustes**;
- a página da pulseira reúne, sem abas, a bateria, o último sinal, quem é avisado e os últimos alertas;
- a tela do alerta mostra primeiro os botões **Estou indo** e **Ver no mapa**, e depois o que já aconteceu;
- a antiga tela "Saúde do sistema" virou **Verificar este celular**, com só os itens do papel escolhido;
- o aplicativo ganhou um ícone próprio, um escudo com a linha de batimento, usado no inicializador, na barra de notificações e na tela de entrada.

As capturas abaixo foram feitas em um emulador Android, com a API rodando no computador e dados de exemplo (nomes e telefones fictícios). Por isso o servidor aparece como `http://10.0.2.2:8000`, o endereço do computador visto de dentro do emulador.

<div align="center">
  <img src="./img/app/entrar.png" alt="Tela de entrada" width="23%">
  <img src="./img/app/papel.png" alt="Escolha do papel do celular" width="23%">
  <img src="./img/app/inicio_pessoa.png" alt="Início no celular da pessoa" width="23%">
  <img src="./img/app/inicio_responsavel.png" alt="Início no celular do responsável" width="23%">
  <p>Figura 12 - Entrada com o ícone novo, escolha do papel do celular, Início no celular da pessoa e Início no celular do responsável, com um alerta aberto</p>
</div>

<div align="center">
  <img src="./img/app/pulseira.png" alt="Página da pulseira" width="23%">
  <img src="./img/app/alerta.png" alt="Alerta aberto no celular do responsável" width="23%">
  <img src="./img/app/historico.png" alt="Histórico de alertas" width="23%">
  <img src="./img/app/ajustes.png" alt="Ajustes" width="23%">
  <p>Figura 13 - Página da pulseira, alerta aberto, histórico (com uma queda cancelada na pulseira) e Ajustes</p>
</div>

#### 5.2 Aviso falado e cancelamento pela pulseira

Com os papéis separados, o celular da pessoa passou a enviar o alerta em silêncio, e nos testes a pessoa não tinha como saber se o pedido de ajuda tinha saído. Agora ele toca dois tons curtos e uma voz, por exemplo: *"Queda detectada. Enviando alerta aos seus contatos de emergência. Para cancelar, segure o botão da pulseira por três segundos."* O botão de emergência e a falta de movimento têm frases próprias. O aviso toca uma única vez; a sirene insistente continua só no celular do responsável. Os áudios são gerados pelo script `software/app/sons/gerar_sons.py`.

O cancelamento feito no botão da pulseira (Seção 4) chega ao celular como um evento próprio, `0x06`, e percorre o sistema assim:

1. O celular da pessoa repassa o cancelamento à API, que confere a assinatura da pulseira e encerra o alerta como **falso alarme**.
2. Só depois que a API aceita, o celular cala o aviso e manda aos responsáveis o SMS "ALERTA CANCELADO NA PULSEIRA". Se o SMS da queda ainda não tinha saído, ele nem é enviado. O celular não tem a chave da pulseira, e esperar a API impede que um `0x06` forjado cale uma queda de verdade; sem internet, o alerta continua valendo.
3. Os responsáveis recebem o *push* "ALERTA CANCELADO PELA PULSEIRA", que para a sirene deles. No aplicativo, o alerta passa a aparecer como **Cancelado na pulseira**, no histórico, na página da pulseira e na tela do alerta, que explica que a própria pessoa segurou o botão e avisou que foi um falso alarme (Figura 14). Assim o responsável distingue esse caso de um falso alarme encerrado por outro responsável.

<div align="center">
  <img src="./img/app/verificar.png" alt="Verificar este celular" width="23%">
  <img src="./img/app/queda_pessoa.png" alt="Queda simulada no celular da pessoa" width="23%">
  <img src="./img/app/alerta_cancelado.png" alt="Alerta cancelado na pulseira, no celular do responsável" width="23%">
  <br>
  <img src="./img/app/aviso_falado.png" alt="Notificação do aviso falado" width="48%">
  <p>Figura 14 - Verificar este celular, queda simulada no celular da pessoa e, no celular do responsável, o alerta cancelado na pulseira; abaixo, a notificação que acompanha o aviso falado</p>
</div>

#### 5.3 Correções

| Problema encontrado | Efeito | Correção |
|---|---|---|
| A sessão do aplicativo expirava em 7 dias | O celular da pessoa, que fica parado perto dela, deixava de repassar os alertas depois de uma semana | A sessão não expira mais, inclusive a dos celulares que já tinham entrado; ela termina só quando o usuário sai da conta |
| Não havia como excluir uma pulseira, e o identificador BLE só pode ser cadastrado uma vez | Uma pulseira regravada ou passada para outra conta não podia ser cadastrada de novo | **Excluir pulseira**, na edição da pulseira, só para o dono; apaga o histórico e libera o identificador para um novo cadastro |
| Depois de excluir a pulseira, o celular guardava o último número de sequência dela | Recadastrada, com a contagem reiniciada, a pulseira teria as quedas ignoradas como repetições | O celular esquece a sequência e os telefones da pulseira excluída |
| A atualização dos contatos regravava a pulseira que acabara de ser excluída | A pulseira excluída voltava a aparecer no celular | A atualização passa a seguir a lista de pulseiras mais recente |
| O celular de quem caiu tocava a sirene do responsável, e depois ficou em silêncio | A pessoa não sabia se o pedido de ajuda tinha saído | Papéis separados e aviso falado (Seções 5.1 e 5.2) |
| O alerta cancelado na pulseira aparecia para o responsável só como "Falso alarme", igual a um encerrado por outro responsável | O responsável não sabia que a própria pessoa tinha avisado que estava bem | O histórico, a página da pulseira e a tela do alerta mostram **Cancelado na pulseira**, a partir da nota que a API grava no cancelamento |
| O APK tinha só a versão de 64 bits | Não instalava no Samsung A01 Core usado nos testes, de 32 bits | Dois instaladores: `SysCare.apk` (64 bits) e `SysCare-celular-antigo.apk` (32 bits) |

#### 5.4 Testes realizados

- **Testes automatizados**, sem celular nem pulseira: 45 do protocolo BLE, que leem os mesmos vetores de bytes gerados pela API; 61 do aplicativo, entre eles o cancelamento de ponta a ponta com rádio, fila e API simulados e o aviso de cancelamento na tela do responsável, lido de uma resposta real da API; e 40 da API, 8 deles do cancelamento (vetores de bytes, alerta aberto, alerta já encerrado, cancelamento repetido por outro celular, cancelamento sem alerta correspondente, assinatura forjada, virada da sequência e pedido sem o anúncio assinado).
- **Telas no emulador**, contra a API local, para conferir cada tela das Figuras 12 a 14 nos dois papéis.


