import 'package:construculator/libraries/project/domain/entities/project_contact.dart';

/// The order a project's contacts are listed in: by name, then by email.
///
/// Case and the accents of Latin letters are ignored, so "Álvaro" sorts with
/// the other names that start with A. Letters of other alphabets keep the order
/// of their code points.
abstract final class ProjectContactNameComparator {
  static const _accentedByLetter = {
    'a': 'àáâãäåāăąǎạảấầẩẫậắằẳẵặ',
    'ae': 'æ',
    'c': 'çćĉċč',
    'd': 'ďđð',
    'e': 'èéêëēĕėęěẹẻẽếềểễệ',
    'g': 'ĝğġģ',
    'h': 'ĥħ',
    'i': 'ìíîïĩīĭįıǐỉị',
    'j': 'ĵ',
    'k': 'ķ',
    'l': 'ĺļľŀł',
    'n': 'ñńņň',
    'o': 'òóôõöøōŏőơǒọỏốồổỗộớờởỡợ',
    'oe': 'œ',
    'r': 'ŕŗř',
    's': 'śŝşšș',
    'ss': 'ß',
    't': 'ţťŧț',
    'u': 'ùúûüũūŭůűųưǔụủứừửữự',
    'w': 'ŵ',
    'y': 'ýÿŷỳỵỷỹ',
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
