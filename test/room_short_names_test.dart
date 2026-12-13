import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:campus_path_navigator/data/anchor_photos.dart';
import 'package:campus_path_navigator/data/campus_data.dart';
import 'package:campus_path_navigator/data/indoor_graph_data.dart';
import 'package:campus_path_navigator/data/room_short_names.dart';
import 'package:campus_path_navigator/models/indoor_graph.dart';

void main() {
  IndoorNode node(String building, String id) {
    final n = indoorGraphs[building]!.nodes[id];
    expect(n, isNotNull, reason: 'node $id missing from $building');
    return n!;
  }

  group('shortRoomLabel', () {
    test('uses the explicit override', () {
      expect(shortRoomLabel(node('Block B', 'bb_g_dk1')), 'DK1');
      expect(shortRoomLabel(node('Block A', 'ba_1_ctlab')), 'CT LAB');
      expect(shortRoomLabel(node('Block A', 'ba_g_toilet')), 'WC(F)');
    });

    test('an empty override hides the label', () {
      // bb_1_n43 / bb_1_n44 are decorative wall polygons named "Wall".
      expect(shortRoomLabel(node('Block B', 'bb_1_n43')), '');
      expect(shortRoomLabel(node('Block B', 'bb_1_n44')), '');
    });

    test('falls back to an auto abbreviation', () {
      // The generic "Lecture Room" strips carry no override.
      expect(shortRoomLabel(node('Block A', 'ba_2_n20')), 'LR');
      expect(shortRoomLabel(node('Block B', 'bb_2_n24')), 'LR');
    });
  });

  group('autoShortLabel', () {
    test('initials plus a trailing number', () {
      expect(autoShortLabel('Lecture Room'), 'LR');
      expect(autoShortLabel('Micro Lab 3'), 'ML3');
      expect(autoShortLabel('Seminar Room 1'), 'SR1');
    });

    test('drops parentheses and anything after a comma', () {
      expect(autoShortLabel('Micro Lab 7 (Makmal 7)'), 'ML7');
      expect(autoShortLabel('Toilet Female, Level 1'), 'TF');
    });

    test('keeps a single short word whole', () {
      expect(autoShortLabel('Cubes'), 'CUBES');
      expect(autoShortLabel('Surau'), 'SURAU');
    });

    test('handles an empty name', () {
      expect(autoShortLabel(''), '');
    });
  });

  test('every new indoor locationId has a matching CampusLocation', () {
    final ids = allLocations.map((l) => l.id).toSet();
    for (final g in indoorGraphs.values) {
      for (final n in g.nodes.values) {
        if (n.locationId == null) continue;
        expect(ids, contains(n.locationId),
            reason: 'node ${n.id} links to a missing CampusLocation');
      }
    }
  });

  // The editor round-trip silently dropped one node's locationId once (an
  // escaped apostrophe in the name desynced its Dart parser). The graph -> POI
  // check above cannot see that; this one can.
  test('every indoor POI in a mapped building resolves to a graph node', () {
    final unresolved = allLocations
        .where((l) => l.isIndoor && indoorGraphs.containsKey(l.building))
        .where((l) => resolveIndoorDestination(l.id) == null)
        .map((l) => '${l.id} (${l.name}, ${l.building})')
        .toList();
    expect(unresolved, isEmpty,
        reason: 'these POIs are searchable but not navigable — a graph node '
            'lost its locationId, or the id was mistyped');
  });

  // Photos are matched to anchors purely by filename, so a misnamed file is
  // silent: no error, just an icon where a photo should be. A photo you took
  // but can't see is worse than no photo.
  group('anchor photos', () {
    final anchorIds = {
      for (final g in indoorGraphs.values)
        for (final n in g.anchors) n.id,
    };

    test('every file in assets/anchors is named after a real anchor', () {
      final dir = Directory('assets/anchors');
      final stems = dir
          .listSync()
          .whereType<File>()
          .map((f) => f.uri.pathSegments.last)
          .where((n) => !n.endsWith('.md'))
          .map((n) => n.substring(0, n.lastIndexOf('.')))
          .toList();

      for (final stem in stems) {
        expect(anchorIds, contains(stem),
            reason: '"$stem.jpg" matches no anchor node — the picker will '
                'never show it. Check the id against BuildingGraph.anchors.');
      }
    });

    test('aliases point from and to real anchors', () {
      for (final e in kAnchorPhotoAliases.entries) {
        expect(anchorIds, contains(e.key), reason: 'alias source ${e.key}');
        expect(anchorIds, contains(e.value), reason: 'alias target ${e.value}');
      }
    });

    test('resolves by naming convention, and falls back when absent', () {
      final node = indoorGraphs['Block B']!.nodes['bb_stairs_s_g']!;
      debugSetAnchorPhotos({'assets/anchors/bb_stairs_s_g.jpg'});
      expect(anchorPhotoFor(node), 'assets/anchors/bb_stairs_s_g.jpg');

      debugSetAnchorPhotos({});
      expect(anchorPhotoFor(node), isNull);
    });

    test('an alias borrows the target node photo', () {
      final dup = indoorGraphs['Block A']!.nodes['ba_g_r_entrance']!;
      debugSetAnchorPhotos({'assets/anchors/ba_g_l_entrance.jpg'});
      expect(anchorPhotoFor(dup), 'assets/anchors/ba_g_l_entrance.jpg');
      debugSetAnchorPhotos({});
    });
  });

  // Block B's lift is its only accessible vertical route, and a lift lobby is
  // one of the least ambiguous places a user can be — but elevators were
  // missing from isAnchor, so the picker never offered them.
  test('lifts are offered as start points', () {
    final ids = blockBGraph.anchors.map((n) => n.id);
    expect(ids, containsAll(['bb_lift_g', 'bb_lift_1', 'bb_2_n1']));
  });

  test('graphs validate, incl. the new location links', () {
    expect(blockAGraph.validate(requiredLocationIds: const [
      'ba_bilik_kuliah_1',
      'ba_ccna_lab',
    ]), isEmpty);
    expect(blockBGraph.validate(requiredLocationIds: const [
      'bb_dewan_kuliah_2',
      'bb_stroustrup_lab_1',
    ]), isEmpty);
  });
}
