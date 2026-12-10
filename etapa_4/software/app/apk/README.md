# APKs do aplicativo

Versão **1.3.1** (código 6), gerada a partir do código desta pasta (`etapa_4/software/app`), com o servidor na nuvem como padrão e o Firebase ativo para o aviso por *push*.

Novidade da 1.3.1:
- no celular do responsável, o alerta cancelado no botão da pulseira aparece como **Cancelado na pulseira** no histórico, na página da pulseira e na tela do alerta, que explica que a própria pessoa avisou que foi um falso alarme.

Novidades da 1.3.0:
- o celular de quem usa a pulseira avisa em voz alta quando o alerta é enviado;
- o alerta pode ser cancelado segurando o botão da pulseira por 3 segundos (firmware com o botão);
- ícone novo do SysCare (escudo com a linha de batimento), também na barra de notificações; o desenho é gerado por `icone/gerar_icone.py`.

| Arquivo | Para qual celular |
|---|---|
| `SysCare.apk` | Celulares Android de 64 bits (a maioria dos atuais) |
| `SysCare-celular-antigo.apk` | Celulares de 32 bits, como o Samsung A01 Core usado nos testes; também funciona na maior parte dos celulares de 64 bits |

É preciso Android 7 ou mais novo. Se o celular disser que o aplicativo não é compatível, instale o outro arquivo. A versão instala por cima da anterior sem perder o login.

Os dois arquivos são assinados com a chave de depuração do ambiente de desenvolvimento, como nas versões de teste anteriores. Por isso servem para instalação direta (fora da Play Store).
