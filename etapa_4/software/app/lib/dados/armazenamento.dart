import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../dominio/modelos.dart';

class SessaoSalva {
  const SessaoSalva({required this.token, required this.usuario});

  final String token;
  final Usuario usuario;

  /// Vencimento lido do proprio JWT. A API nao tem renovacao (pendencia P2),
  /// entao a tela Saude do sistema mostra quantos dias faltam.
  DateTime? get venceEm {
    final partes = token.split('.');
    if (partes.length != 3) return null;
    try {
      final corpo = jsonDecode(utf8.decode(base64Url.decode(base64Url.normalize(partes[1]))));
      final exp = (corpo as Map)['exp'];
      return exp is int ? DateTime.fromMillisecondsSinceEpoch(exp * 1000) : null;
    } catch (_) {
      return null;
    }
  }
}

/// Token e usuario no armazenamento seguro do sistema (Keystore no Android).
class CofreSessao {
  const CofreSessao();

  static const _cofre = FlutterSecureStorage();
  static const _chaveToken = 'token';
  static const _chaveUsuario = 'usuario';

  Future<SessaoSalva?> ler() async {
    final token = await _cofre.read(key: _chaveToken);
    final usuario = await _cofre.read(key: _chaveUsuario);
    if (token == null || usuario == null) return null;
    return SessaoSalva(
      token: token,
      usuario: Usuario.deJson(jsonDecode(usuario) as Map<String, dynamic>),
    );
  }

  Future<void> salvar(SessaoSalva sessao) async {
    await _cofre.write(key: _chaveToken, value: sessao.token);
    await _cofre.write(key: _chaveUsuario, value: jsonEncode(sessao.usuario.paraJson()));
  }

  Future<void> apagar() async {
    await _cofre.delete(key: _chaveToken);
    await _cofre.delete(key: _chaveUsuario);
  }
}

/// Estado do receptor que precisa sobreviver a reabertura do app.
class PreferenciasReceptor {
  PreferenciasReceptor._(this._prefs);

  final SharedPreferences _prefs;

  static Future<PreferenciasReceptor> abrir() async =>
      PreferenciasReceptor._(await SharedPreferences.getInstance());

  static const _escutar = 'escutar';
  static const _dedup = 'dedup';
  static const _pulseiras = 'pulseiras_da_conta';

  /// O usuario deixou a escuta ligada neste celular.
  bool get escutar => _prefs.getBool(_escutar) ?? false;
  Future<void> salvarEscutar(bool valor) => _prefs.setBool(_escutar, valor);

  /// Ultimo seq tratado por pulseira: reabrir o app durante o anuncio de
  /// emergencia sustentado nao repete a sirene.
  Map<String, int> get dedup {
    final texto = _prefs.getString(_dedup);
    if (texto == null) return {};
    return (jsonDecode(texto) as Map<String, dynamic>).map((k, v) => MapEntry(k, v as int));
  }

  Future<void> salvarDedup(Map<String, int> estado) => _prefs.setString(_dedup, jsonEncode(estado));

  /// `ble_id` das pulseiras da conta, para alarmar mesmo sem conexao.
  Set<String> get pulseirasDaConta => (_prefs.getStringList(_pulseiras) ?? const []).toSet();

  Future<void> salvarPulseirasDaConta(Set<String> ids) => _prefs.setStringList(_pulseiras, ids.toList());

  static const _servidor = 'servidor';

  /// Endereco da API escolhido na tela de entrada (muda de rede para rede).
  String? get servidor => _prefs.getString(_servidor);
  Future<void> salvarServidor(String url) => _prefs.setString(_servidor, url);

  static const _contatos = 'contatos_sms';

  /// Responsaveis com telefone, por `ble_id`: o SMS sai mesmo sem internet.
  Map<String, List<ContatoSms>> get contatosSms {
    final texto = _prefs.getString(_contatos);
    if (texto == null) return {};
    return (jsonDecode(texto) as Map<String, dynamic>).map((bleId, lista) => MapEntry(
          bleId,
          [for (final c in lista as List) ContatoSms.deJson(c as Map<String, dynamic>)],
        ));
  }

  Future<void> salvarContatosSms(Map<String, List<ContatoSms>> contatos) => _prefs.setString(
        _contatos,
        jsonEncode(contatos.map((bleId, lista) => MapEntry(bleId, [for (final c in lista) c.paraJson()]))),
      );

  static const _push = 'push_token_id';

  /// Id do token FCM deste celular na API, para remove-lo no logout.
  String? get pushId => _prefs.getString(_push);

  Future<void> salvarPushId(String? id) => id == null ? _prefs.remove(_push) : _prefs.setString(_push, id);

  static const _papel = 'papel';

  /// Papel escolhido logo depois de entrar. null: ainda nao escolheu.
  PapelCelular? get papel => PapelCelular.deNome(_prefs.getString(_papel));

  Future<void> salvarPapel(PapelCelular? papel) =>
      papel == null ? _prefs.remove(_papel) : _prefs.setString(_papel, papel.name);

  Future<void> limpar() async {
    await _prefs.remove(_escutar);
    // Outra conta pode usar o celular de outro jeito: pergunta de novo.
    await _prefs.remove(_papel);
    await _prefs.remove(_pulseiras);
    // Telefones de terceiros nao ficam no aparelho depois que o usuario sai.
    await _prefs.remove(_contatos);
  }
}
