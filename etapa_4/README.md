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

#### 1.1.4. Funcionamento do acelerômetro

Validação das leituras do acelerômetro, verificando seu funcionamento e sua capacidade de identificar as condições necessárias para a detecção de quedas. Também serão avaliadas as respostas do sensor diante de diferentes movimentos e situações de movimentação da pulseira.

<div align="center">
  <img src="./img/Log SysCare com Detecção de Quedas.png" alt="" width="70%">
  <p>Figura 3 - Dados do acelerometro e suas validações</p>
</div>

### 2. Correção de bugs

Com a integração dos componentes de hardware e software, serão identificadas possíveis falhas de funcionamento. Esta atividade contempla a análise e correção de problemas encontrados no firmware, na comunicação BLE, na aquisição dos dados do acelerômetro e na integração com os demais componentes do sistema.

### 3. Otimização da estrutura mecânica

Com as modificações realizadas no hardware e o desenvolvimento de uma nova placa de circuito impresso (PCI), tornou-se necessária a adequação da estrutura mecânica da pulseira, de modo a garantir o correto acondicionamento dos componentes eletrônicos e a compatibilidade com as novas dimensões do conjunto.

Inicialmente, foi realizada uma modificação na estrutura inferior da carcaça (Figura 3), com o objetivo de melhorar o suporte e a fixação do parafuso responsável pelo fechamento do conjunto, proporcionando um encaixe mais adequado entre as partes da estrutura.

<div align="center">
  <img src="./img/parte_inferior_freecad.png" alt="" width="70%">
  <p>Figura 4 - Estrutura inferior do Syscare</p>
</div>

Outra alteração significativa ocorreu na estrutura mecânica central (Figura 4), cuja espessura foi aumentada de 13 mm para 17 mm. Essa modificação foi necessária devido às características de montagem da nova PCI, fabricada por meio de usinagem CNC. Embora tenha sido priorizada a utilização de componentes SMD, as limitações do processo de fabricação e as restrições de espaçamento entre os componentes impossibilitaram a implementação integral dessa tecnologia sem comprometer o isolamento elétrico e ocasionar possíveis curtos-circuitos. Dessa forma, tornou-se necessária a utilização de componentes com encapsulamento PTH (Pin Through Hole) em parte do circuito, exigindo maior espaço interno para sua acomodação.

Além disso, houve alterações no modelo de bateria utilizado, o que também demandou a ampliação do espaço interno disponível para garantir seu correto posicionamento e acomodação, sem interferir nos demais componentes.

<div align="center">
  <img src="./img/parte_central_freecad.png" alt="" width="70%">
  <p>Figura 5 - Estrutura central do Syscare</p>
</div>

Por fim, foi desenvolvida uma nova estrutura superior (tampa) para a pulseira (Figura 5), incorporando aberturas que permitem a visualização do LED de indicação e o acesso ao botão físico de acionamento. Essa alteração possibilitou integrar os elementos de interação com o usuário diretamente à carcaça, mantendo-os acessíveis durante a utilização do dispositivo.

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
  <p>Figura 8 - Montagem da pulseira</p>
</div>


### 4. Testes e correções do algoritmo de detecção de queda

O algoritmo de detecção de quedas será submetido a testes para avaliar sua capacidade de identificar eventos reais e diferenciá-los de movimentos cotidianos. Serão analisadas diferentes condições de movimentação, considerando as leituras do acelerômetro e os parâmetros utilizados para caracterizar uma possível queda.

A partir dos resultados, serão realizados ajustes nos critérios de detecção, buscando reduzir falsos positivos e evitar que quedas reais deixem de ser identificadas.

**(Descrever os cenários de teste, parâmetros utilizados, resultados obtidos e alterações realizadas no algoritmo.)**

### 5. Testes e correções do aplicativo

Serão realizados testes de funcionamento do aplicativo responsável pela comunicação com a pulseira e pelo recebimento dos eventos identificados pelo firmware. Serão avaliados o estabelecimento da comunicação BLE, o recebimento e a interpretação dos dados transmitidos, a identificação dos eventos e o encaminhamento das notificações.

Também serão verificadas possíveis falhas de interface e comunicação, implementando as correções necessárias para melhorar a estabilidade e a experiência de utilização.

**(Adicionar capturas de tela do aplicativo, descrição dos testes realizados e correções implementadas.)**

## Testes

Nesta seção serão apresentados os resultados gerais dos testes de validação realizados durante a Etapa 4, reunindo as evidências de funcionamento do hardware, firmware, estrutura mecânica e aplicativo.

Os resultados deverão demonstrar se os objetivos definidos para esta etapa foram alcançados, destacando os problemas identificados, as correções realizadas e as melhorias observadas após as modificações.

**(Adicionar tabelas comparativas, fotografias, gráficos de medições e registros dos testes finais.)**

