# Servidor local: testar o SysCare no seu computador

O aplicativo vem configurado para o servidor da equipe, na nuvem. Para experimentar o projeto sem depender dele, rode a API no seu computador e aponte o aplicativo para ela. Este tutorial cobre os dois casos: **sem a pulseira**, simulando os alertas pelo computador, e **com a pulseira** montada.

## O que é preciso

- Um computador com [Python 3](https://www.python.org/downloads/) (testado com o 3.13) e o [Git](https://git-scm.com/downloads).
- Um celular Android com o aplicativo instalado ([APKs](../app/apk/README.md)), na **mesma rede Wi-Fi** do computador. Também serve o emulador do Android Studio.
- Opcional: a pulseira montada, com o [firmware](../../firmware/README.md).

## 1. Baixar o projeto

```bash
git clone https://github.com/muriklo/pi3_project.git
cd pi3_project/etapa_4/software/api
```

## 2. Subir a API

No Windows (PowerShell):

```powershell
python -m venv .venv
.venv\Scripts\python -m pip install -r requirements.txt
copy .env.example .env
.venv\Scripts\python -m uvicorn app.main:app --host 0.0.0.0 --port 8000
```

No Linux ou no macOS:

```bash
python3 -m venv .venv
.venv/bin/python -m pip install -r requirements.txt
cp .env.example .env
.venv/bin/python -m uvicorn app.main:app --host 0.0.0.0 --port 8000
```

Abra <http://localhost:8000/health> no navegador do computador. A resposta deve ser:

```json
{"status":"ok","env":"dev","push":"console"}
```

- `"push":"console"` indica que o servidor roda sem o Firebase: os alertas aparecem no aplicativo, mas não chegam por *push* (veja [Limitações](#limitações)).
- A documentação interativa das rotas fica em <http://localhost:8000/docs>.
- No Windows, na primeira vez, o firewall pergunta se o Python pode usar a rede: permita em **redes privadas**, senão o celular não alcança o computador.
- Os dados ficam no arquivo `syscare.db`, na pasta `api`. Para recomeçar do zero, pare o servidor (Ctrl+C) e apague esse arquivo.
- O `.env` copiado serve para testes. Se o servidor ficar acessível a outras pessoas, troque o `SYSCARE_JWT_SECRET` pelo valor gerado com o comando que está no próprio arquivo.

## 3. Apontar o aplicativo para o seu computador

1. Descubra o endereço IP do computador na rede Wi-Fi:
   - Windows: `ipconfig`, no campo **Endereço IPv4** do adaptador Wi-Fi (por exemplo, `192.168.1.20`).
   - Linux: `hostname -I`.
   - macOS: `ipconfig getifaddr en0`.
2. No navegador do celular, abra `http://192.168.1.20:8000/health`, com o IP do seu computador. Deve aparecer a mesma resposta do passo 2. Se não aparecer, veja [Problemas comuns](#problemas-comuns).
3. Abra o aplicativo e, na tela de entrada, toque em **Servidor**. Apague o endereço da nuvem e digite só o IP: o aplicativo completa com `http://` e a porta `8000`. No emulador do Android Studio, use `10.0.2.2`, que é o próprio computador visto de dentro do emulador.
4. Toque em **Criar conta**. A conta existe só no seu servidor.
5. Escolha como o celular vai ser usado: **Fica com quem usa a pulseira** ou **É de um responsável**. Dá para trocar depois em Ajustes.

## 4. Testar sem a pulseira

1. No celular de um responsável, toque em **Adicionar pulseira**. Digite um identificador de 8 caracteres hexadecimais, por exemplo `a1b2c3d4`, e o nome de quem vai usar. Toque em **Cadastrar**. A chave que aparece só é necessária para uma pulseira de verdade: toque em **Já guardei**.
2. No computador, abra outro terminal na pasta `api` e simule uma queda dessa pulseira. O script pede a senha da conta.

   ```powershell
   .venv\Scripts\python scripts/simular_alerta.py --email seu@email.com --ble-id a1b2c3d4
   ```

   No Linux ou no macOS, troque `.venv\Scripts\python` por `.venv/bin/python`. O script assina o anúncio com a chave da pulseira, como o firmware faria, e o envia à API. Com `--evento panic` ele simula o botão de ajuda e, com `--lat` e `--lon`, inclui a localização.
3. Abra o aplicativo, ou volte para ele: o alerta aparece no Início, como **Queda detectada**, e no Histórico.

No celular que fica com a pessoa, **Ajustes → Simular uma queda** mostra a tela de queda e manda um SMS de verdade, marcado como TESTE, aos responsáveis com telefone. Essa simulação não passa pelo servidor.

## 5. Testar com a pulseira

1. Cadastre a pulseira pelo celular que **fica com quem usa a pulseira**, com o Bluetooth ligado: o aplicativo lista as pulseiras por perto. O firmware anuncia o identificador `01020304`, definido em [`src/beacon.c`](../../firmware/src/beacon.c).
2. Copie a chave que o aplicativo mostra. Ela aparece **uma única vez**.
3. Grave a chave no firmware. O arquivo [`src/chave_pulseira.h`](../../firmware/src/chave_pulseira.h) guarda a chave da pulseira da equipe; troque os 16 bytes entre chaves de `SYSCARE_CHAVE_PULSEIRA` pelos da sua. Este comando converte a chave copiada para esse formato:

   ```bash
   python -c "k='COLE_A_CHAVE_AQUI'; print(', '.join('0x' + k[i:i+2].upper() for i in range(0, 32, 2)))"
   ```

4. Compile o firmware no nRF Connect SDK v3.4.1 para a placa `xiao_ble`, por exemplo pela extensão nRF Connect for VS Code. Para gravar, aperte o botão de reset da XIAO duas vezes seguidas: aparece uma unidade USB, para onde se copia o arquivo `zephyr.uf2` da pasta de build.
5. Deixe o aplicativo aberto no celular da pessoa e confira em **Ajustes → Verificar este celular** se o Bluetooth, as permissões e o servidor estão em ordem. Uma queda, ou o botão segurado por 3 segundos, gera o alerta, que passa pelo seu servidor e aparece no celular do responsável.

## Limitações

- **Sem *push*.** Sem o Firebase, o servidor não envia *push*: o responsável vê o alerta ao abrir o aplicativo, mas o celular não toca a sirene sozinho. O APK do repositório usa o projeto Firebase da equipe. Para ter *push* com o seu servidor, é preciso compilar o aplicativo com o seu próprio projeto Firebase e configurar a chave da conta de serviço na API. O passo a passo está no [README do aplicativo](../app/README.md) (busque por `google-services.json`) e no [README da API](../api/README.md).
- **O SMS não depende do servidor.** O SMS sai do chip do celular que fica com a pessoa, então funciona igual com o servidor local.
- **HTTP sem criptografia.** Serve para testes em rede local. Para um servidor público, com HTTPS, veja [`servidor_nuvem.md`](../api/docs/servidor_nuvem.md).
- **Voltar ao servidor da equipe.** Em Ajustes, saia da conta. Na tela de entrada, apague o endereço do campo **Servidor**: vazio, ele volta ao endereço da nuvem.

## Problemas comuns

| Sintoma | O que fazer |
|---|---|
| O navegador do celular não abre o `/health` | Confira se o celular e o computador estão na mesma rede Wi-Fi e se o firewall do Windows permite o Python em redes privadas. Redes de universidade ou de visitantes costumam isolar os aparelhos entre si: nesse caso, ligue o roteador do celular e conecte o computador nele. |
| `python` não é reconhecido | Instale o Python e, no Windows, marque **Add python.exe to PATH** no instalador. |
| O script diz que a pulseira não está cadastrada | Rode o script na pasta `api` do servidor que está no ar e use o mesmo identificador cadastrado no aplicativo. |
| O alerta não aparece no aplicativo | Puxe a tela para baixo no Histórico para atualizar e confira, na janela do servidor, se chegou o `POST /v1/alerts`. |
