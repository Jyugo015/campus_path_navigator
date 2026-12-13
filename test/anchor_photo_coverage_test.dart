import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:campus_path_navigator/data/anchor_photos.dart';
import 'package:campus_path_navigator/data/indoor_graph_data.dart';

/// Which stairwells / entrances / lifts still need a photo.
///
///     flutter test test/anchor_photo_coverage_test.dart
///
/// Always passes — photos are meant to be shot a few at a time. It exists to
/// PRINT the checklist, derived from the graph and the folder so it can't go
/// stale the way a hand-written list in anchor_photos.dart did.
void main() {
  test('anchor photo coverage', () {
    final dir = Directory('assets/anchors');
    final onDisk = dir
        .listSync()
        .whereType<File>()
        .map((f) => 'assets/anchors/${f.uri.pathSegments.last}')
        .where((p) => !p.endsWith('.md'))
        .toSet();

    final buffer = StringBuffer();
    var shot = 0, total = 0;

    for (final entry in indoorGraphs.entries) {
      final anchors = entry.value.anchors;
      final have = anchors
          .where((n) => anchorPhotoPathFor(n.id, onDisk) != null)
          .length;
      shot += have;
      total += anchors.length;

      buffer.writeln('\n${entry.key}  $have/${anchors.length}');
      for (final n in anchors) {
        final path = anchorPhotoPathFor(n.id, onDisk);
        final floor = n.floor == 0 ? 'G ' : 'L${n.floor}';
        buffer.writeln('  ${path == null ? '✗' : '✓'} $floor  '
            '${n.id.padRight(18)}${n.name}');
      }
    }

    // ignore: avoid_print
    print('\nAnchor photos: $shot/$total\n$buffer');

    // Not an assertion on completeness — partial coverage is the normal state.
    expect(total, greaterThan(0));
  });
}
