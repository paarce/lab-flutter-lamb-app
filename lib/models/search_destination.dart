/// Una aplicación en la que se puede buscar por voz ("busca en YouTube ...")
///
/// Añadir otra app (música, vídeo...) es añadir una entrada a [SearchDestinations.all]:
/// el parser, el mensaje hablado y el enlace salen de aquí. Cada app nueva hay que
/// probarla en el teléfono: su enlace de búsqueda y su comportamiento pueden cambiar.
class SearchDestination {
  const SearchDestination({
    required this.id,
    required this.name,
    required this.spokenNames,
    required this.host,
    required this.path,
    required this.queryParameter,
  });

  /// Identificador interno (`youtube`)
  final String id;

  /// Cómo lo dice la voz: "YouTube"
  final String name;

  /// Cómo se lo puede oír decir al usuario, en minúsculas y sin acentos de más
  /// (el reconocimiento escribe "YouTube", "youtube" o "you tube")
  final List<String> spokenNames;

  /// Enlace de búsqueda: `https://<host><path>?<queryParameter>=<texto>`. El sistema
  /// lo entrega a la app si está instalada, y si no, al navegador.
  final String host;
  final String path;
  final String queryParameter;

  Uri urlFor(String query) =>
      Uri.https(host, path, {queryParameter: query});
}

class SearchDestinations {
  static const youtube = SearchDestination(
    id: 'youtube',
    name: 'YouTube',
    spokenNames: ['youtube', 'you tube', 'yutub'],
    host: 'www.youtube.com',
    path: '/results',
    queryParameter: 'search_query',
  );

  static const List<SearchDestination> all = [youtube];

  static SearchDestination? byId(String? id) {
    for (final d in all) {
      if (d.id == id) return d;
    }
    return null;
  }

  /// Patrón con los nombres hablados de todos los destinos: `youtube|you\s*tube|...`
  static String get namesPattern => all
      .expand((d) => d.spokenNames)
      .map((n) => RegExp.escape(n).replaceAll(' ', r'\s*'))
      .join('|');

  /// Destino cuyo nombre aparece en [normalizedText] (minúsculas)
  static SearchDestination? mentionedIn(String normalizedText) {
    for (final d in all) {
      for (final n in d.spokenNames) {
        if (normalizedText.contains(n)) return d;
      }
    }
    return null;
  }
}
