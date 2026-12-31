import '../models/contact.dart';

/// Un contacto (u otro elemento con nombre) que se parece a lo dicho
class NameMatch<T> {
  const NameMatch(this.item, this.score);

  final T item;

  /// 1.0 = suena igual; 0.8 = una letra de diferencia; 0.6 = dos letras (nombres largos)
  final double score;

  /// ¿Suena igual (aunque se escriba distinto)?
  bool get strong => score >= 1.0;

  /// ¿Es parecido de verdad como para abrirlo sin preguntar? (suena igual o
  /// una sola letra de diferencia)
  bool get confident => score >= 0.8;
}

/// Compara nombres **por cómo suenan**, no por cómo se escriben.
///
/// Nace de los registros de voz reales (dic 2026): el reconocimiento escribía
/// *Gilberd*, *Gilberde* o *Gilberdd* para quien está guardado como *Gilbert*,
/// *Laura Diez* para *Laura 10*, o *Ahumada / Aumadas / Aumada* para el
/// mismo apellido. El 46 % de los chats pedidos por nombre terminaban en
/// "contacto no encontrado".
///
/// Todo se hace en el teléfono (los nombres de los contactos no salen de él).
///
/// - Se ignoran mayúsculas, acentos y puntuación.
/// - Los números se igualan: "diez" = "10", "dos" = "2".
/// - Letras que suenan igual en español: b/v, h muda, c/z/s, qu/k, ll/y, g/j,
///   d/t al final, letras dobles, "s" final.
/// - Si aun así no coincide, se admite una letra de diferencia (dos en
///   nombres largos), con menos confianza.
class NameMatcher {
  NameMatcher._();

  static const _numberWords = {
    'cero': '0', 'uno': '1', 'dos': '2', 'tres': '3', 'cuatro': '4', 'cinco': '5',
    'seis': '6', 'siete': '7', 'ocho': '8', 'nueve': '9', 'diez': '10',
    'once': '11', 'doce': '12', 'trece': '13', 'catorce': '14', 'quince': '15',
    'veinte': '20',
  };

  /// Palabras de una orden que nunca son parte de un nombre
  static const _stopwords = {
    'el', 'la', 'los', 'las', 'un', 'una', 'de', 'del', 'a', 'al', 'en', 'con', 'por', 'para',
    'mi', 'mis', 'me', 'te', 'le', 'se', 'lo', 'y', 'o', 'que', 'es', 'ver', 'ya', 'si', 'no',
    'chat', 'chats', 'whatsapp', 'whats', 'wasap', 'abre', 'abrir', 'abreme', 'llama', 'llamar',
    'llame', 'llamame', 'habla', 'hablar', 'hablame', 'escribe', 'escribir', 'escribeme',
    'mensaje', 'mensajes', 'ubica', 'ubicar', 'ubicame', 'busca', 'buscar', 'checa', 'conversacion',
    'contacto', 'contactos', 'ponme', 'pon', 'quiero', 'favor', 'ahora', 'solo', 'primero',
    'traves', 'utilizando', 'usando', 'mediante', 'enviar', 'envia', 'manda', 'mandar',
  };

  /// Palabras sueltas del texto, sin acentos, con los números como cifras
  static List<String> tokens(String text) {
    final cleaned = Contact.normalizeString(text)
        .replaceAll(RegExp(r'[^a-z0-9\s]'), ' ')
        .split(RegExp(r'\s+'))
        .where((t) => t.isNotEmpty);
    return [for (final t in cleaned) _numberWords[t] ?? t];
  }

  /// Cómo suena una palabra (clave fonética): palabras que se oyen igual dan la misma
  static String phoneticKey(String token) {
    if (RegExp(r'^\d+$').hasMatch(token)) return token;
    var s = token;
    s = s.replaceAll('ch', '5'); // la "ch" es un sonido propio: se protege de la "h" muda
    s = s.replaceAll('h', '');
    s = s.replaceAll('ll', 'y');
    s = s.replaceAll(RegExp(r'qu(?=[ei])'), 'k');
    s = s.replaceAll(RegExp(r'gu(?=[ei])'), 'g');
    s = s.replaceAll(RegExp(r'g(?=[ei])'), 'j');
    s = s.replaceAll(RegExp(r'c(?=[ei])'), 's');
    s = s.replaceAll('z', 's');
    s = s.replaceAll('c', 'k');
    s = s.replaceAll('q', 'k');
    s = s.replaceAll('v', 'b');
    s = s.replaceAll('w', 'u');
    s = s.replaceAll('x', 'ks');
    s = s.replaceAll('y', 'i');
    // Letras dobles suenan como una ("gilberdd", "baamonde")
    s = s.replaceAllMapped(RegExp(r'([a-z5])\1+'), (m) => m[1]!);
    if (s.length > 3 && s.endsWith('s')) s = s.substring(0, s.length - 1);
    if (s.length > 2 && s.endsWith('d')) s = '${s.substring(0, s.length - 1)}t';
    return s;
  }

  /// Parecido entre dos palabras: 1.0 suenan igual, 0.8 una letra de diferencia,
  /// 0.6 dos letras (solo palabras largas), 0.0 no se parecen
  static double wordSimilarity(String a, String b) {
    // Acepta la palabra tal cual se dijo ("Gilberd.", "Diez"): se limpia igual que el resto
    a = tokens(a).join();
    b = tokens(b).join();
    if (a.isEmpty || b.isEmpty) return 0.0;
    final isNumber = RegExp(r'^\d+$');
    if (isNumber.hasMatch(a) || isNumber.hasMatch(b)) return a == b ? 1.0 : 0.0;
    final pa = phoneticKey(a), pb = phoneticKey(b);
    if (pa == pb) return 1.0;
    final shortest = pa.length < pb.length ? pa.length : pb.length;
    final longest = pa.length > pb.length ? pa.length : pb.length;
    var best = 0.0;
    if (shortest >= 4) {
      final d = _distance(pa, pb);
      if (d <= 1) {
        best = 0.8;
      } else if (d == 2 && longest >= 7) {
        best = 0.6;
      }
    }
    final prefix = _prefixSimilarity(a, b);
    return prefix > best ? prefix : best;
  }

  /// La palabra dicha es el **principio** de una más larga, o se le parece mucho:
  /// el usuario llama "Jubi" a sus contactos guardados como "Jubilado Pérez", y el
  /// reconocimiento lo escribe *Jubi, Hubi, Yubi, Jovi, Jupi, Hobby*...
  ///
  /// - Al principio de la palabra, h / j / y suenan parecido para el reconocimiento
  ///   (la h muda, el "hobby" inglés): se igualan.
  /// - Mismo principio → 1.0; una letra de diferencia ("Jovi", "Hobby") → 0.8.
  /// - Exige 4+ sonidos y que la otra palabra sea al menos 2 más larga.
  static double _prefixSimilarity(String a, String b) {
    final ka = _startKey(a), kb = _startKey(b);
    final short = ka.length <= kb.length ? ka : kb;
    final long = ka.length <= kb.length ? kb : ka;
    if (short.length < 4 || long.length < short.length + 2) return 0.0;
    final d = _distance(short, long.substring(0, short.length));
    if (d == 0) return 1.0;
    if (d == 1) return 0.8;
    return 0.0;
  }

  /// Clave fonética para comparar principios de palabra: como [phoneticKey], con
  /// la h / y / j inicial igualadas
  static String _startKey(String token) {
    var t = token;
    if (t.startsWith('h') || t.startsWith('y')) t = 'j${t.substring(1)}';
    return phoneticKey(t);
  }

  /// Contactos que se parecen a [query] (lo que se dijo o escribió), del más al
  /// menos parecido. **Todas** las palabras de [query] deben parecerse a alguna
  /// del nombre ("beatriz" encuentra "Beatriz Ferrer"; "beatriz ahumada" no).
  static List<NameMatch<T>> rank<T>(
    String query,
    Iterable<T> items,
    String Function(T) nameOf,
  ) {
    final q = [for (final t in tokens(query)) if (!_stopwords.contains(t)) t];
    if (q.isEmpty) return const [];
    final out = <NameMatch<T>>[];
    for (final item in items) {
      final c = tokens(nameOf(item));
      if (c.isEmpty) continue;
      var worst = 1.0;
      var total = 0.0;
      for (final word in q) {
        var best = 0.0;
        for (final other in c) {
          final s = wordSimilarity(word, other);
          if (s > best) best = s;
        }
        if (best < worst) worst = best;
        total += best;
      }
      if (worst < 0.6) continue;
      // Más parecido primero; a igualdad, el que más palabras de la búsqueda cubre
      out.add(NameMatch(item, worst + (total / q.length) / 100));
    }
    out.sort((x, y) => y.score.compareTo(x.score));
    return [for (final m in out) NameMatch(m.item, _round(m.score))];
  }

  /// Busca en una frase entera qué contacto se nombra, aunque el reconocimiento
  /// la haya torcido ("Averéchate de Beatriz Ferrer en WhatsApp").
  ///
  /// Devuelve los contactos que más palabras de su nombre tienen en la frase
  /// (todos los que empatan: "Beatriz" sola da todas las Beatriz). Las palabras
  /// de la propia orden (abre, chat, whatsapp...) y las de menos de 3 letras no cuentan.
  ///
  /// Con [fullName] solo vale el contacto cuyo nombre **entero** está en la frase
  /// ("Beatriz Ahumada" no se da por "Beatriz Ferrer" solo porque ambas son Beatriz).
  static List<NameMatch<T>> findInSentence<T>(
    String sentence,
    Iterable<T> items,
    String Function(T) nameOf, {
    bool fullName = false,
  }) {
    final words = [
      for (final t in tokens(sentence))
        if (!_stopwords.contains(t) && (t.length >= 3 || RegExp(r'^\d+$').hasMatch(t))) t,
    ];
    if (words.isEmpty) return const [];

    final scored = <(T, int, double)>[];
    for (final item in items) {
      final c = [for (final t in tokens(nameOf(item))) if (!_stopwords.contains(t)) t];
      if (c.isEmpty) continue;
      var matched = 0;
      var sum = 0.0;
      for (final name in c) {
        var best = 0.0;
        for (final word in words) {
          final s = wordSimilarity(word, name);
          if (s > best) best = s;
        }
        // Un nombre de una sola palabra ("Norma") es fácil de confundir con otra
        // palabra: exige que suene igual (o ser largo y casi igual). En nombres de
        // varias palabras basta una letra de diferencia (dos si la palabra es larga).
        final ok = c.length == 1
            ? (best >= 1.0 || (name.length >= 6 && best >= 0.6))
            : (best >= 0.8 || (name.length >= 6 && best >= 0.6));
        if (ok) {
          matched++;
          sum += best;
        }
      }
      if (matched == 0) continue;
      if (fullName && matched < c.length) continue;
      scored.add((item, matched, sum / matched));
    }
    if (scored.isEmpty) return const [];
    final top = scored.map((e) => e.$2).reduce((a, b) => a > b ? a : b);
    final best = scored.where((e) => e.$2 == top).toList()
      ..sort((x, y) => y.$3.compareTo(x.$3));
    return [for (final e in best) NameMatch(e.$1, _round(e.$3))];
  }

  static double _round(double v) => v >= 1.0 ? 1.0 : (v >= 0.8 ? 0.8 : 0.6);

  /// Distancia de edición (letras que hay que cambiar, quitar o añadir)
  static int _distance(String a, String b) {
    if (a == b) return 0;
    if (a.isEmpty) return b.length;
    if (b.isEmpty) return a.length;
    var prev = List<int>.generate(b.length + 1, (i) => i);
    for (var i = 1; i <= a.length; i++) {
      final cur = List<int>.filled(b.length + 1, 0)..[0] = i;
      for (var j = 1; j <= b.length; j++) {
        final cost = a[i - 1] == b[j - 1] ? 0 : 1;
        cur[j] = [cur[j - 1] + 1, prev[j] + 1, prev[j - 1] + cost].reduce((x, y) => x < y ? x : y);
      }
      prev = cur;
    }
    return prev[b.length];
  }
}
