import 'package:flutter_test/flutter_test.dart';
import 'package:w4gz_noti/models.dart';
import 'package:w4gz_noti/source_tree.dart';

Source _source(String id, SourceType type, String name, [String? parentId]) =>
    Source(id: id, type: type, name: name, parentId: parentId, mode: null, effective: Mode.mute);

void main() {
  final sources = [
    _source('c', SourceType.category, 'Cộng đồng'),
    _source('t', SourceType.thread, 'Leo rank', 'b'),
    _source('a', SourceType.channel, 'tán-gẫu', 'c'),
    _source('b', SourceType.channel, 'tìm-đội', 'c'),
    _source('x', SourceType.channel, 'luật', 'unknown'),
  ];
  List<String> ids([String query = '']) => [
    for (final row in buildRows(sources, query)) '${row.source.id}${row.depth}',
  ];

  test('nests channels and threads, with loose channels first', () {
    expect(ids(), ['x0', 'c0', 'a1', 'b1', 't2']);
  });

  test('search ignores accents and keeps parents for context', () {
    expect(ids('tan gau'), ['c0', 'a1']);
    expect(ids('RANK'), ['c0', 'b1', 't2']);
    expect(ids('cong dong'), ['c0', 'a1', 'b1', 't2']);
    expect(ids('zzz'), isEmpty);
  });
}
