# SysCare - Sistema Portátil de Detecção de Quedas e Emergências de Pessoas

O projeto consiste em conceber, desenvolver, implementar e operar um dispositivo portátil, pequeno e de baixo consumo, semelhante a um relógio ou pulseira, capaz de identificar quedas e acidentes de uma pessoa e que tenha a capacidade de enviar um alerta para familiares ou responsáveis.


## Etapas do projeto 

O projeto foi desenvolvido utilizando a iniciativa CDIO, um framework educacional baseado na aprendizagem ativa com foco na resolução de problemas. Mais informações estão disponíveis no site oficial da iniciativa: http://www.cdio.org/. Baseado nas etapas do CDIO, o projeto está dividido nos seguintes tópicos:

- [Etapa 1](./etapa_1/README.md) (10/09/2026): Pesquisa, planejamento e outline do projeto.
- [Etapa 2](./etapa_2/README.md) (01/10/2026): Teste dos módulos e desenvolvimento de protótipo.
- [Etapa 3](./etapa_3/README.md) (05/11/2026): Desenvolvimento do produto.
- [Etapa 4](./etapa_4/README.md) (10/12/2026): Implementação e análise de desempenho.


## Requisitos

Este projeto deve implementar:

- Microcontrolador; 
- Comunicação Bluetooth Low Energy.
- Unidade de medição inercial (IMU) de 6 eixos.
- Desenvolvimento do aplicativo móvel.
- *Application Programming Interface* (API).


## Visão geral

<div align="center">
  <img src="./etapa_1/img/diagrama_de_blocos.png" alt="Diagrama de blocos do sistema" width="85%">
  <p>Figura 1 - Diagrama de blocos do sistema</p>
</div>

O sistema funciona em fluxo contínuo iniciando no Dispositivo Vestível (Camada 0) e seu *Hardware* Embarcado (Camada 1), onde a Camada 2 (Detecção e Comunicação) monitora os movimentos via algoritmos de detecção de queda, gerencia o botão de emergência, a bateria e o status luminoso, enviando os alertas via BLE para a Camada 3 (Aplicação Móvel/Smartphone); em seguida, o aplicativo repassa esses dados pela internet até a Camada 4 (Backend/Servidor) para processamento via API, resultando no disparo de notificações para a Camada 5 (Familiares/Responsáveis) prestarem o auxílio necessário.

## Protótipo

O primeiro protótipo da Pulseira SysCare, apresentado na Figura 2, reúne na carcaça impressa em 3D a placa de circuito impresso com o microcontrolador XIAO nRF52840 e o acelerômetro IIM-42351. A queda detectada pelo acelerômetro é anunciada por BLE com assinatura; o celular que recebe o anúncio toca o alarme e repassa o alerta ao servidor na nuvem, que avisa os responsáveis por *push*, além do SMS enviado pelo próprio celular. O desenvolvimento e os testes do protótipo estão descritos na [Etapa 3](./etapa_3/README.md).

<div align="center">
  <img src="./etapa_3/img/prototipo.png" alt="Primeiro protótipo da Pulseira SysCare" width="40%">
  <p>Figura 2 - Primeiro protótipo da Pulseira SysCare</p>
</div>

## Versão final

Na [Etapa 4](./etapa_4/README.md), o sistema foi testado de ponta a ponta e corrigido. A pulseira (Figura 3) recebeu uma nova placa de circuito impresso de dupla face, com conector para as baterias, e uma carcaça impressa em 3D adaptada a ela, com o botão e o LED na tampa. Segurar o botão por 3 segundos cancela um alerta de queda ou, quando não há queda, pede ajuda; o LED indica que a queda foi detectada.

<div align="center">
  <img src="./etapa_4/img/syscare_sem_tampa.png" alt="Pulseira SysCare aberta, mostrando a placa com o XIAO nRF52840 e o acelerômetro" width="70%">
  <img src="./etapa_4/img/syscare_com_tampa.png" alt="Pulseira SysCare fechada, com o LED e o botão na tampa" width="70%">
  <p>Figura 3 - Pulseira SysCare montada: aberta, com a placa à mostra, e fechada, com o LED e o botão na tampa</p>
</div>

O aplicativo (Figura 4) passou a ter um papel para cada celular. O celular que fica com quem usa a pulseira escuta os anúncios BLE, envia o alerta ao servidor e o SMS aos responsáveis e avisa em voz alta que o pedido de ajuda saiu. O celular do responsável recebe o *push*, toca a sirene e mostra quem caiu, quando e onde; se a pessoa cancelar o alerta na pulseira, ele aparece como **Cancelado na pulseira**. Os instaladores do aplicativo estão em [`etapa_4/software/app/apk`](./etapa_4/software/app/apk/README.md).

<div align="center">
  <img src="./etapa_4/img/app/papel.png" alt="Escolha do papel do celular" width="23%">
  <img src="./etapa_4/img/app/inicio_pessoa.png" alt="Início no celular da pessoa" width="23%">
  <img src="./etapa_4/img/app/alerta.png" alt="Alerta de queda no celular do responsável" width="23%">
  <img src="./etapa_4/img/app/alerta_cancelado.png" alt="Alerta cancelado na pulseira, no celular do responsável" width="23%">
  <p>Figura 4 - Aplicativo: escolha do papel do celular, Início no celular da pessoa, alerta de queda no celular do responsável e alerta cancelado na pulseira</p>
</div>

## Como testar

Para experimentar o SysCare sem depender do servidor da equipe, siga o tutorial [Servidor local](./etapa_4/software/servidor_local/README.md). Ele mostra como rodar a API no seu computador, apontar o aplicativo para ela e gerar alertas com a pulseira ou, sem ela, simulados pelo computador.
