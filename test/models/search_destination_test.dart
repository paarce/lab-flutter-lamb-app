import 'package:flutter_test/flutter_test.dart';
import 'package:lamb/models/search_destination.dart';

void main() {
  test('YouTube: el enlace codifica tildes, espacios y símbolos', () {
    final url = SearchDestinations.youtube.urlFor('música de Simón Díaz & más');
    expect(url.scheme, 'https');
    expect(url.host, 'www.youtube.com');
    expect(url.path, '/results');
    expect(url.queryParameters['search_query'], 'música de Simón Díaz & más');
    expect(url.toString(), isNot(contains(' ')));
    expect(url.toString(), contains('search_query='));
  });

  test('se encuentra por id y por cómo lo dice el usuario', () {
    expect(SearchDestinations.byId('youtube'), SearchDestinations.youtube);
    expect(SearchDestinations.byId('otra'), isNull);
    expect(SearchDestinations.mentionedIn('busca en you tube gatos'), SearchDestinations.youtube);
    expect(SearchDestinations.mentionedIn('busca gatos'), isNull);
  });

  test('añadir una app es añadir una entrada: el patrón incluye todos los nombres', () {
    final pattern = RegExp('^(?:${SearchDestinations.namesPattern})\$');
    expect(pattern.hasMatch('youtube'), isTrue);
    expect(pattern.hasMatch('you tube'), isTrue);
    expect(pattern.hasMatch('youtu be'), isFalse);
  });
}
