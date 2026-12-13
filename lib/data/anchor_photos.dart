/// Photos of the places a user can pick as their starting point in AR.
///
/// "West Stairwell, Level 1" means nothing to someone standing in front of an
/// unlabelled stairwell, and picking the wrong one starts the route on the
/// wrong floor. Rooms have door signs; stairwells don't — a picture is the
/// only reliable way to tell them apart.
///
/// ## Adding a photo
///
/// Save it as `assets/anchors/<node id>.jpg` and rebuild. That is the whole
/// procedure — there is no list to update here. Available photos are read from
/// the asset manifest at startup, so anything following the naming convention
/// is picked up automatically. `.jpeg` and `.png` work too.
///
/// ## Seeing what's left to shoot
///
/// ```
/// flutter test test/anchor_photo_coverage_test.dart
/// ```
///
/// prints a per-building checklist of shot vs missing. It is derived from
/// `BuildingGraph.anchors` and the folder itself, so it cannot go stale — a
/// hand-written checklist in this file would miss anchors added later in the
/// graph editor, which is exactly what happened to Block B's North and South
/// entrances.
///
/// A misnamed file is completely silent (you just see an icon), so
/// `test/room_short_names_test.dart` fails if a filename in the folder matches
/// no anchor id. That caught a `bb_2_n1..jpg`.
library;

import 'package:flutter/services.dart';

import '../models/indoor_graph.dart';

/// Extensions tried, in order, for `assets/anchors/<node id>.<ext>`.
const kAnchorPhotoExtensions = ['jpg', 'jpeg', 'png'];

/// Node ids that deliberately reuse another node's photo — Block A has two
/// "Block A Main Entrance" nodes for the same doorway.
const Map<String, String> kAnchorPhotoAliases = {
  'ba_g_r_entrance': 'ba_g_l_entrance',
};

Set<String> _available = const {};

/// Every `assets/anchors/...` path the bundle actually contains.
/// Empty until [loadAnchorPhotos] has run.
Set<String> get availableAnchorPhotos => _available;

/// Reads the asset manifest once, at startup. Safe to call repeatedly.
/// Failure is non-fatal — anchors just fall back to their type icons.
Future<void> loadAnchorPhotos() async {
  try {
    final manifest = await AssetManifest.loadFromAssetBundle(rootBundle);
    _available = manifest
        .listAssets()
        .where((a) => a.startsWith('assets/anchors/'))
        .toSet();
  } catch (_) {
    _available = const {};
  }
}

/// Seeds the photo set directly, for tests (which have no real asset bundle).
void debugSetAnchorPhotos(Set<String> assets) => _available = assets;

/// Photo for [node], or null to fall back to the type icon.
String? anchorPhotoFor(IndoorNode node) =>
    anchorPhotoPathFor(node.id, _available);

/// The resolution rule, split out so the coverage report can apply it to a set
/// of paths read straight off disk rather than from the bundle.
String? anchorPhotoPathFor(String nodeId, Set<String> available) {
  final id = kAnchorPhotoAliases[nodeId] ?? nodeId;
  for (final ext in kAnchorPhotoExtensions) {
    final path = 'assets/anchors/$id.$ext';
    if (available.contains(path)) return path;
  }
  return null;
}
