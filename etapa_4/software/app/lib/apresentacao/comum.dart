import 'dart:async';

import 'package:flutter/material.dart';

import '../dados/api.dart';
import '../dominio/modelos.dart';
import 'tema.dart';

String doisDigitos(int n) => n.toString().padLeft(2, '0');

String dataHora(DateTime d) {
  final l = d.toLocal();
  return '${doisDigitos(l.day)}/${doisDigitos(l.month)} ${doisDigitos(l.hour)}:${doisDigitos(l.minute)}';
}

String hora(DateTime d) {
  final l = d.toLocal();
  return '${doisDigitos(l.hour)}:${doisDigitos(l.minute)}';
}

String mensagemDeErro(Object erro) => erro is ErroApi ? erro.mensagem : 'Algo deu errado: $erro';

/// Roda uma acao da tela e mostra o erro, se houver, sem derrubar a tela.
Future<bool> executar(BuildContext context, Future<void> Function() acao, {String? sucesso}) async {
  final mensageiro = ScaffoldMessenger.of(context);
  try {
    await acao();
    if (sucesso != null) mensageiro.showSnackBar(SnackBar(content: Text(sucesso)));
    return true;
  } catch (e) {
    mensageiro.showSnackBar(SnackBar(content: Text(mensagemDeErro(e))));
    return false;
  }
}

IconData iconeDoEvento(String tipo) => switch (tipo) {
      'fall' => Icons.personal_injury,
      'panic' => Icons.sos,
      'no_movement' => Icons.airline_seat_flat,
      'low_battery' => Icons.battery_alert,
      'device_offline' => Icons.bluetooth_disabled,
      _ => Icons.notifications,
    };

/// Por onde o responsavel recebe: push (tem conta no app) e/ou SMS (tem telefone).
String canaisDoResponsavel(Responsavel r) => switch ((r.usuarioId != null, r.telefone != null)) {
      (true, true) => 'App e SMS',
      (true, false) => 'Só app',
      (false, true) => 'Só SMS',
      (false, false) => 'Sem contato',
    };

bool ehEmergencia(String tipo) => tipo == 'fall' || tipo == 'panic' || tipo == 'no_movement';

/// Tempo curto para os numeros grandes: "8 s", "2 min", "3 h", "2 dias".
String tempoCurto(DateTime quando, [DateTime? agora]) {
  final d = (agora ?? DateTime.now()).difference(quando);
  if (d.inSeconds < 60) return '${d.inSeconds.clamp(0, 59)} s';
  if (d.inMinutes < 60) return '${d.inMinutes} min';
  if (d.inHours < 24) return '${d.inHours} h';
  return '${d.inDays} dia${d.inDays > 1 ? 's' : ''}';
}

/// "Sr. Joao Silva" vira "JS": os pronomes de tratamento ficam de fora.
String iniciais(String nome) {
  final tratamento = RegExp(r'^(sr|sra|srta|dr|dra|d)\.?$', caseSensitive: false);
  final partes = nome.split(RegExp(r'\s+')).where((p) => p.isNotEmpty && !tratamento.hasMatch(p)).toList();
  if (partes.isEmpty) return '?';
  final ultima = partes.length > 1 ? partes.last[0] : '';
  return '${partes.first[0]}$ultima'.toUpperCase();
}

/// Junta nomes como numa frase: "Maria", "Maria e Carlos", "Ana, Maria e Carlos".
String juntarNomes(List<String> nomes) => switch (nomes.length) {
      0 => '',
      1 => nomes.single,
      _ => '${nomes.sublist(0, nomes.length - 1).join(', ')} e ${nomes.last}',
    };

/// Situacao do alerta com cor, icone e texto: nunca so a cor (Secao 3).
class SeloStatus extends StatelessWidget {
  const SeloStatus(this.status, {this.canceladoNaPulseira = false, super.key});

  /// Situacao do alerta.
  SeloStatus.doAlerta(Alerta alerta, {Key? key})
      : this(alerta.status, canceladoNaPulseira: alerta.canceladoNaPulseira, key: key);

  final String status;

  /// Falso alarme avisado pela propria pessoa, no botao da pulseira.
  final bool canceladoNaPulseira;

  @override
  Widget build(BuildContext context) {
    final cores = Theme.of(context).colorScheme;
    final (icone, cor) = switch (status) {
      _ when canceladoNaPulseira => (Icons.cancel, cores.outline),
      'open' => (Icons.error, cores.error),
      'acked' => (Icons.directions_run, cores.tertiary),
      'resolved' => (Icons.check_circle, cores.primary),
      _ => (Icons.do_not_disturb_on, cores.outline),
    };
    final texto = canceladoNaPulseira ? 'Cancelado na pulseira' : (rotulosStatus[status] ?? status);
    return Row(mainAxisSize: MainAxisSize.min, children: [
      Icon(icone, color: cor, size: 20),
      const SizedBox(width: 4),
      Text(texto, style: TextStyle(color: cor, fontWeight: FontWeight.w600)),
    ]);
  }
}

class ErroCarregar extends StatelessWidget {
  const ErroCarregar({required this.erro, required this.tentarDeNovo, super.key});

  final Object erro;
  final VoidCallback tentarDeNovo;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.all(24),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Text(mensagemDeErro(erro), textAlign: TextAlign.center),
          const SizedBox(height: 16),
          OutlinedButton.icon(
            onPressed: tentarDeNovo,
            icon: const Icon(Icons.refresh),
            label: const Text('Tentar de novo'),
          ),
        ]),
      );
}

class Carregando extends StatelessWidget {
  const Carregando({super.key});

  @override
  Widget build(BuildContext context) =>
      const Padding(padding: EdgeInsets.all(32), child: Center(child: CircularProgressIndicator()));
}

/// Cartao grande do topo do Inicio: diz numa frase se este celular esta pronto.
class CartaoStatus extends StatelessWidget {
  const CartaoStatus({
    required this.nivel,
    required this.icone,
    required this.titulo,
    required this.texto,
    this.rotuloAcao,
    this.acao,
    this.rotuloSecundaria,
    this.acaoSecundaria,
    super.key,
  });

  final NivelStatus nivel;
  final IconData icone;
  final String titulo;
  final String texto;
  final String? rotuloAcao;
  final VoidCallback? acao;
  final String? rotuloSecundaria;
  final VoidCallback? acaoSecundaria;

  @override
  Widget build(BuildContext context) {
    final (fundo, cor) = coresStatus(context, nivel);
    final estilos = Theme.of(context).textTheme;
    return Card(
      color: fundo,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Icon(icone, size: 40, color: cor),
            const SizedBox(width: 14),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(titulo, style: estilos.titleLarge?.copyWith(color: cor, fontWeight: FontWeight.w700)),
                const SizedBox(height: 2),
                Text(texto, style: estilos.bodyLarge?.copyWith(color: cor)),
              ]),
            ),
          ]),
          if (rotuloAcao != null && acao != null) ...[
            const SizedBox(height: 14),
            FilledButton(
              style: nivel == NivelStatus.problema
                  ? FilledButton.styleFrom(backgroundColor: corEmergencia, foregroundColor: Colors.white)
                  : null,
              onPressed: acao,
              child: Text(rotuloAcao!),
            ),
          ],
          if (rotuloSecundaria != null && acaoSecundaria != null)
            TextButton(
              style: TextButton.styleFrom(foregroundColor: cor, minimumSize: const Size.fromHeight(48)),
              onPressed: acaoSecundaria,
              child: Text(rotuloSecundaria!),
            ),
        ]),
      ),
    );
  }
}

/// Etiqueta no topo: deixa sempre a vista para que serve este celular.
class EtiquetaPapel extends StatelessWidget {
  const EtiquetaPapel(this.papel, {super.key});

  final PapelCelular? papel;

  @override
  Widget build(BuildContext context) {
    final papel = this.papel;
    if (papel == null) return const SizedBox.shrink();
    final cores = Theme.of(context).colorScheme;
    final (icone, texto, fundo, cor) = switch (papel) {
      PapelCelular.pessoa => (Icons.watch, 'Celular da pessoa', cores.tertiaryContainer, cores.onTertiaryContainer),
      PapelCelular.responsavel => (
          Icons.notifications_active,
          'Responsável',
          cores.secondaryContainer,
          cores.onSecondaryContainer,
        ),
    };
    return Container(
      margin: const EdgeInsets.only(right: 12),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(color: fundo, borderRadius: BorderRadius.circular(20)),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(icone, size: 18, color: cor),
        const SizedBox(width: 6),
        Text(texto, style: TextStyle(color: cor, fontWeight: FontWeight.w600)),
      ]),
    );
  }
}

class AvatarPessoa extends StatelessWidget {
  const AvatarPessoa(this.nome, {this.raio = 24, super.key});

  final String nome;
  final double raio;

  @override
  Widget build(BuildContext context) {
    final cores = Theme.of(context).colorScheme;
    return CircleAvatar(
      radius: raio,
      backgroundColor: cores.primaryContainer,
      foregroundColor: cores.onPrimaryContainer,
      child: Text(iniciais(nome), style: TextStyle(fontWeight: FontWeight.w700, fontSize: raio * 0.7)),
    );
  }
}

/// Titulo de uma secao da tela.
class TituloSecao extends StatelessWidget {
  const TituloSecao(this.texto, {super.key});

  final String texto;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(4, 20, 4, 6),
        child: Text(
          texto,
          style: Theme.of(context).textTheme.titleMedium?.copyWith(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
                fontWeight: FontWeight.w600,
              ),
        ),
      );
}

/// Item de "O que ja aconteceu": icone colorido e uma frase.
class PassoAndamento extends StatelessWidget {
  const PassoAndamento({required this.icone, required this.texto, this.nivel = NivelStatus.ok, super.key});

  final IconData icone;
  final String texto;
  final NivelStatus nivel;

  @override
  Widget build(BuildContext context) {
    final cores = Theme.of(context).colorScheme;
    final cor = switch (nivel) {
      NivelStatus.ok => cores.primary,
      NivelStatus.problema => cores.error,
      NivelStatus.atencao => coresStatus(context, NivelStatus.atencao).$2,
      NivelStatus.neutro => cores.onSurfaceVariant,
    };
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Icon(icone, color: cor, size: 26),
        const SizedBox(width: 12),
        Expanded(child: Text(texto, style: Theme.of(context).textTheme.bodyLarge)),
      ]),
    );
  }
}

/// Reconstroi a cada [intervalo]: "ultimo sinal ha 8 s" precisa andar sozinho.
class Relogio extends StatefulWidget {
  const Relogio({required this.builder, this.intervalo = const Duration(seconds: 5), super.key});

  final Widget Function(BuildContext context, DateTime agora) builder;
  final Duration intervalo;

  @override
  State<Relogio> createState() => _RelogioState();
}

class _RelogioState extends State<Relogio> {
  late final Timer _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(widget.intervalo, (_) => setState(() {}));
  }

  @override
  void dispose() {
    _timer.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.builder(context, DateTime.now());
}
