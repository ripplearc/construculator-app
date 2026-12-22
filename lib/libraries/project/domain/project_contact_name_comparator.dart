import 'package:construculator/libraries/project/domain/entities/project_contact.dart';

/// The order a project's contacts are listed in: by name, then by email.
///
/// Case and the accents of Latin letters are ignored, so "Álvaro" sorts with
/// the other names that start with A. Letters of other alphabets keep the order
/// of their code points.
abstract final class ProjectContactNameComparator {
  static const _accentedByLetter = {
    'a': 'àáâãäåāăą',
    'ae': 'æ',
    'c': 'çćĉċč',
    'd': 'ďđð',
    'e': 'èéêëēĕėęě',
    'g': 'ĝğġģ',
    'h': 'ĥħ',
    'i': 'ìíîïĩīĭįı',
    'j': 'ĵ',
    'k': 'ķ',
    'l': 'ĺļľŀł',
    'n': 'ñńņň',
    'o': 'òóôõöøōŏő',
    'oe': 'œ',
    'r': 'ŕŗř',
    's': 'śŝşšș',
    'ss': 'ß',
    't': 'ţťŧț',
    'u': 'ùúûüũūŭůűų',
    'w': 'ŵ',
    'y': 'ýÿŷ',
    'z': 'źżž',
  };

  static final _plainByAccented = {
    for (final MapEntry(:key, :value) in _accentedByLetter.entries)
      for (final accented in value.runes) accented: key,
  };

  static final _combiningMarks = RegExp('[\u0300-\u036f]');

  /// Negative when [a] is listed before [b], positive when after it.
  static int compare(ProjectContact a, ProjectContact b) {
    final byName = _key(a.name).compareTo(_key(b.name));
    return byName != 0 ? byName : _key(a.email).compareTo(_key(b.email));
  }

  static String _key(String value) => String.fromCharCodes(
    value
        .toLowerCase()
        .replaceAll(_combiningMarks, '')
        .runes
        .expand((rune) => _plainByAccented[rune]?.codeUnits ?? [rune]),
  );
}
