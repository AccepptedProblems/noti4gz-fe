import 'models.dart';

typedef SourceRow = ({Source source, int depth});

/// Lays sources out as categories > channels > threads. With a [query], keeps
/// only matches and the parents needed to see where they are.
List<SourceRow> buildRows(List<Source> sources, [String query = '']) {
  final ids = {for (final s in sources) s.id};
  final children = <String?, List<Source>>{};
  for (final s in sources) {
    final parent = ids.contains(s.parentId) ? s.parentId : null;
    children.putIfAbsent(parent, () => []).add(s);
  }
  // As in Discord, channels without a category come first.
  final roots = children[null] ?? [];
  children[null] = [
    ...roots.where((s) => s.type != SourceType.category),
    ...roots.where((s) => s.type == SourceType.category),
  ];

  final needle = fold(query.trim());
  List<SourceRow> visit(String? parentId, int depth, bool parentMatched) {
    final rows = <SourceRow>[];
    for (final s in children[parentId] ?? const <Source>[]) {
      final matched = parentMatched || fold(s.name).contains(needle);
      final below = visit(s.id, depth + 1, matched);
      if (matched || below.isNotEmpty) rows.addAll([(source: s, depth: depth), ...below]);
    }
    return rows;
  }

  return visit(null, 0, false);
}

const _accents = {
  'a': 'àáảãạăằắẳẵặâầấẩẫậ',
  'e': 'èéẻẽẹêềếểễệ',
  'i': 'ìíỉĩị',
  'o': 'òóỏõọôồốổỗộơờớởỡợ',
  'u': 'ùúủũụưừứửữự',
  'y': 'ỳýỷỹỵ',
  'd': 'đ',
  ' ': '-_',
};
final _plain = {
  for (final MapEntry(:key, :value) in _accents.entries)
    for (final c in value.split('')) c: key,
};

/// Lets "tan gau" find "tán-gẫu".
String fold(String text) => text.toLowerCase().split('').map((c) => _plain[c] ?? c).join();
