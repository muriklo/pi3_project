/// Endereco da API do SysCare. O padrao e o servidor na nuvem (Azure, desde
/// 02/11/2026; ver api/docs/servidor_nuvem.md).
///
/// Para testar com a API rodando no computador:
///   flutter run --dart-define=SYSCARE_API=http://10.0.2.2:8000
/// (10.0.2.2 e o proprio computador visto de dentro do emulador Android).
const String urlApi = String.fromEnvironment(
  'SYSCARE_API',
  defaultValue: 'https://syscare-pi3.chilecentral.cloudapp.azure.com',
);

/// Aceita o que a pessoa digitar ou colar no campo Servidor e devolve so
/// esquema, maquina e porta: "192.168.1.20" e
/// "http://192.168.1.20:8000/docs#/" viram "http://192.168.1.20:8000".
String normalizarServidor(String texto) {
  final limpo = texto.trim();
  if (limpo.isEmpty) return urlApi;
  final esquema = RegExp(r'^https?://').firstMatch(limpo)?.group(0) ?? 'http://';
  // Caminho, consulta e fragmento (/docs, ?x=1, #/) ficam de fora: as rotas da
  // API sao montadas a partir da raiz do servidor.
  final autoridade = limpo.substring(limpo.startsWith(esquema) ? esquema.length : 0).split(RegExp(r'[/?#]')).first;
  // Olha o texto, nao o Uri: o Uri esconde a porta quando ela e a padrao do
  // esquema (443 no https) e o codigo acharia que nao ha porta nenhuma.
  // https sem porta e o servidor publico (443); so o http de teste usa a 8000.
  final temPorta = RegExp(r':\d+$').hasMatch(autoridade);
  final comPorta = temPorta || esquema == 'https://' ? autoridade : '$autoridade:8000';
  return '$esquema$comPorta';
}
