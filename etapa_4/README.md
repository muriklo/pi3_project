# Etapa 4

A Etapa 4 corresponde à fase de testes, validação e aprimoramento do protótipo da Pulseira SysCare. O objetivo principal é avaliar o funcionamento dos componentes de hardware e software desenvolvidos nas etapas anteriores, identificando possíveis falhas e realizando as correções necessárias para melhorar a confiabilidade do produto. Nesta etapa, serão realizados testes de consumo energético, alcance da comunicação Bluetooth Low Energy (BLE) e funcionamento do acelerômetro. Também serão avaliados e corrigidos possíveis bugs identificados durante a integração dos componentes, além de melhorias na estrutura mecânica da pulseira. Por fim, serão realizados testes específicos do algoritmo de detecção de quedas e do aplicativo, buscando garantir o funcionamento adequado de todo o sistema.

## Desenvolvimento

### 1. Testes e validação do hardware

Nesta etapa, foram realizados testes para avaliar o funcionamento dos principais componentes eletrônicos da Pulseira SysCare. A validação foi dividida em três aspectos principais: consumo energético, alcance de comunicação BLE e funcionamento do acelerômetro.

#### 1.1.1. Modificações na placa de circuito impresso

Durante o desenvolvimento da nova versão do hardware, foram realizadas modificações na placa de circuito impresso, incluindo a fabricação de uma PCI de dupla face (Figura 1) e a adição de um conector dedicado à conexão das baterias (Figura 2).

<div align="center">
  <img src="./img/PCI_nova.png" alt="" width="47%">
  <img src="./img/PCI_nova1.png" alt="" width="45%">
  <p>Figura 1 - Nova fabricação da PCI com face dupla.</p>
</div>

<div align="center">
  <img src="./img/conector_bateria_pci.png" alt="" width="47%">
  <p>Figura 2 - Adição do conector para conexão das baterias.</p>
</div>


#### 1.1.2. Consumo energético

Medição da corrente consumida pelo circuito em diferentes condições de operação, incluindo repouso, comunicação BLE e processamento dos eventos do acelerômetro. O objetivo é avaliar o consumo energético do hardware e estimar a autonomia da bateria.

#### 1.1.3. Alcance de comunicação BLE

Avaliação da distância máxima de comunicação entre a pulseira e o dispositivo móvel, considerando diferentes condições de utilização e possíveis obstáculos. O objetivo é verificar a estabilidade da conexão e identificar limitações no alcance da comunicação sem fio.


<div align="center">
  <img src="./img/" alt="" width="70%">
  <p>Figura 3 - Aquisição do consumo energético do Syscare</p>
</div>


### 2. Otimização da estrutura mecânica

Com as modificações realizadas no hardware e o desenvolvimento de uma nova placa de circuito impresso (PCI), tornou-se necessária a adequação da estrutura mecânica da pulseira, de modo a garantir o correto acondicionamento dos componentes eletrônicos e a compatibilidade com as novas dimensões do conjunto.

Inicialmente, foi realizada uma modificação na estrutura inferior da carcaça (Figura 4), com o objetivo de melhorar o suporte e a fixação do parafuso responsável pelo fechamento do conjunto, proporcionando um encaixe mais adequado entre as partes da estrutura.

<div align="center">
  <img src="./img/parte_inferior_freecad.png" alt="" width="70%">
  <p>Figura 4 - Estrutura inferior do Syscare</p>
</div>

Outra alteração significativa ocorreu na estrutura mecânica central (Figura 5), cuja espessura foi aumentada de 13 mm para 17 mm. Essa modificação foi necessária devido às características de montagem da nova PCI, fabricada por meio de usinagem CNC. Embora tenha sido priorizada a utilização de componentes SMD, as limitações do processo de fabricação e as restrições de espaçamento entre os componentes impossibilitaram a implementação integral dessa tecnologia sem comprometer o isolamento elétrico e ocasionar possíveis curtos-circuitos. Dessa forma, tornou-se necessária a utilização de componentes com encapsulamento PTH (Pin Through Hole) em parte do circuito, exigindo maior espaço interno para sua acomodação.

Além disso, houve alterações no modelo de bateria utilizado, o que também demandou a ampliação do espaço interno disponível para garantir seu correto posicionamento e acomodação, sem interferir nos demais componentes.

<div align="center">
  <img src="./img/parte_central_freecad.png" alt="" width="70%">
  <p>Figura 5 - Estrutura central do Syscare</p>
</div>

Por fim, foi desenvolvida uma nova estrutura superior (tampa) para a pulseira (Figura 6), incorporando aberturas que permitem a visualização do LED de indicação e o acesso ao botão físico de acionamento. Essa alteração possibilitou integrar os elementos de interação com o usuário diretamente à carcaça, mantendo-os acessíveis durante a utilização do dispositivo.

<div align="center">
  <img src="./img/parte_superior_freecad.png" alt="" width="70%">
  <p>Figura 6 - Estrutura superior do Syscare</p>
</div>

As modificações realizadas resultaram em uma estrutura mecânica adaptada à nova configuração eletrônica, contemplando as necessidades de montagem, fixação e acesso aos elementos de interação do protótipo.

<div align="center">
  <img src="./img/peças3d.png" alt="" width="50%">
  <p>Figura 7 - Estruturas manufaturadas em 3D</p>
</div>

<div align="center">
  <img src="./img/pulseira.gif" alt="" width="80%">
  <p>Figura 7 - Montagem da pulseira</p>
</div>

### 3. Correção de bugs

Com a integração dos componentes de hardware e software, foram identificadas e corrigidas falhas que comprometiam o funcionamento e a estabilidade do sistema. Esta atividade envolveu ajustes no firmware, na comunicação BLE, na aquisição de dados do acelerômetro e na integração entre os diferentes componentes da pulseira.

As principais melhorias implementadas foram:

- **Correção dos reinicializações inesperadas da placa:** atualização e ajustes no firmware para solucionar problemas que ocasionavam resets inesperados durante a execução do sistema.
- **Reestruturação do firmware:** reorganização e melhor segmentação dos arquivos e módulos do código, visando facilitar a manutenção, a compreensão e a evolução do software.
- **Otimização do consumo energético:** remoção da biblioteca e das chamadas de funções `printk`, utilizadas para exibição de mensagens de depuração e registros de execução (*logs*), reduzindo o processamento adicional e contribuindo para a diminuição do consumo energético do sistema.



### 4. Testes e correções do algoritmo de detecção de queda

Foram realizados testes para avaliar o comportamento do algoritmo de detecção de quedas em diferentes condições de movimentação, considerando as leituras fornecidas pelo acelerômetro e os parâmetros utilizados para identificar possíveis eventos de queda.

Com base nos resultados obtidos, foram realizados ajustes nos critérios de detecção, buscando aprimorar a confiabilidade do sistema, reduzir a ocorrência de falsos positivos e evitar que situações reais de queda deixem de ser identificadas.

A seguir, são apresentados os registros dos testes realizados, demonstrando a identificação de um evento de queda pelo algoritmo e sua respectiva saída de depuração (*log*).

<div align="center">   <img src="./img/deteccao_queda.gif" alt="" width="80%">   <p>GIF 1 - Demonstração do funcionamento do algoritmo de detecção de queda.</p> </div>

<div align="center">   <img src="./img/log_deteccao_queda.png" alt="" width="60%">   <p>Figura 8 - Registro em log da identificação de eventos de queda pelo sistema.</p> </div>

Além da detecção automática, foram implementadas e verificadas melhorias na interação com o usuário por meio do botão físico e da sinalização visual por LED. As funcionalidades contemplam:

- **Cancelamento de alertas:** permite cancelar um alerta de queda por meio do acionamento contínuo do botão físico durante 3 segundos, evitando o envio desnecessário de notificações em situações de falsos positivos.
- **Acionamento manual de emergência:** permite que o usuário solicite ajuda manualmente por meio do botão físico, mesmo quando não ocorre a identificação automática de uma queda.
- **Sinalização visual:** utilização do LED para indicar a identificação de um evento de queda, fornecendo um retorno visual ao usuário.

Os testes dessas funcionalidades são apresentados a seguir, incluindo a demonstração do cancelamento pelo botão físico, o acionamento do LED e os respectivos registros de execução.

<div align="center">
&#x20; <img src="./img/cancelamento_via_botao.gif" alt="" width="80%">
&#x20; <p>GIF 2 - Demonstração do cancelamento do alerta de queda por meio do botão físico.</p>
</div>

<div align="center">
&#x20; <img src="./img/captura_led_queda.png" alt="" width="50%">
&#x20; <p>Figura 9 - Sinalização visual por LED após a identificação de uma queda.</p>
</div>

<div align="center">
&#x20; <img src="./img/log_acionamento_do_botao.png" alt="" width="70%">
&#x20; <p>Figura 10 - Registro em log dos eventos associados ao acionamento do botão físico.</p>
</div>


### 5. Testes e correções do aplicativo

Serão realizados testes de funcionamento do aplicativo responsável pela comunicação com a pulseira e pelo recebimento dos eventos identificados pelo firmware. Serão avaliados o estabelecimento da comunicação BLE, o recebimento e a interpretação dos dados transmitidos, a identificação dos eventos e o encaminhamento das notificações.

Também serão verificadas possíveis falhas de interface e comunicação, implementando as correções necessárias para melhorar a estabilidade e a experiência de utilização.

**(Adicionar capturas de tela do aplicativo, descrição dos testes realizados e correções implementadas.)**


