import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:campus_path_navigator/data/anchor_photos.dart';
import 'package:campus_path_navigator/data/indoor_graph_data.dart';
import 'package:campus_path_navigator/models/indoor_graph.dart';
import 'package:campus_path_navigator/widgets/anchor_thumb.dart';

/// "West Stairwell, Level 1" is meaningless in front of an unlabelled
/// stairwell, so the start picker shows a photo where one exists. Photos are
/// added a few at a time, so both branches have to hold up.
void main() {
  IndoorNode node(String building, String id) =>
      indoorGraphs[building]!.nodes[id]!;

  // Photos are supplied by a fake bundle so these tests pass whether or not a
  // given anchor has actually been photographed yet.
  // Above MaterialApp, so pushed routes (the full-screen viewer) inherit it
  // too — inside `home` it would only cover the first screen.
  Widget host(Widget child) => DefaultAssetBundle(
        bundle: _OnePixelBundle(),
        child: MaterialApp(home: Scaffold(body: Center(child: child))),
      );

  setUp(() => debugSetAnchorPhotos({}));

  testWidgets('falls back to the type icon when unphotographed',
      (tester) async {
    await tester.pumpWidget(host(AnchorThumb(node: node('Block A', 'ba_stairs_ctr_1'))));

    expect(find.byIcon(Icons.stairs_outlined), findsOneWidget);
    expect(find.byType(Image), findsNothing);
  });

  testWidgets('icon matches the anchor type', (tester) async {
    for (final (id, building, icon) in [
      ('ba_g_l_entrance', 'Block A', Icons.door_front_door_outlined),
      ('bb_lift_g', 'Block B', Icons.elevator_outlined),
      ('bb_g_qr_entr', 'Block B', Icons.qr_code_2),
    ]) {
      await tester.pumpWidget(host(AnchorThumb(node: node(building, id))));
      expect(find.byIcon(icon), findsOneWidget, reason: id);
    }
  });

  testWidgets('shows the photo once one is registered', (tester) async {
    await tester.pumpWidget(host(AnchorThumb(
        node: node('Block A', 'ba_stairs_ctr_1'),
        photoAsset: 'assets/anchors/ba_stairs_ctr_1.jpg')));
    await tester.pumpAndSettle();

    expect(find.byType(Image), findsOneWidget);
    expect(find.byIcon(Icons.stairs_outlined), findsNothing);
  });

  testWidgets('tapping a photo opens the full-screen viewer', (tester) async {
    await tester.pumpWidget(host(AnchorThumb(
        node: node('Block A', 'ba_stairs_ctr_1'),
        photoAsset: 'assets/anchors/ba_stairs_ctr_1.jpg')));
    await tester.pumpAndSettle();

    await tester.tap(find.byType(AnchorThumb));
    await tester.pumpAndSettle();

    // Titled with the anchor's name, and pinch-zoomable.
    expect(find.text('Central Stairs, Level 1'), findsOneWidget);
    expect(find.byType(InteractiveViewer), findsOneWidget);
  });

  testWidgets('an unphotographed anchor is not tappable', (tester) async {
    await tester
        .pumpWidget(host(AnchorThumb(node: node('Block A', 'ba_stairs_ctr_1'))));
    await tester.tap(find.byType(AnchorThumb));
    await tester.pumpAndSettle();

    expect(find.byType(InteractiveViewer), findsNothing);
  });

  test('anchorPhotoFor follows the filename convention', () {
    final n = indoorGraphs['Block A']!.nodes['ba_stairs_ctr_1']!;
    debugSetAnchorPhotos({'assets/anchors/ba_stairs_ctr_1.jpg'});
    expect(anchorPhotoFor(n), 'assets/anchors/ba_stairs_ctr_1.jpg');
    debugSetAnchorPhotos({});
    expect(anchorPhotoFor(n), isNull);
  });
}

/// Serves a valid 1×1 transparent PNG for every asset key, so image-loading
/// paths can be tested without committing a placeholder photo.
///
/// It must also serve an asset manifest: AssetImage loads one to resolve
/// resolution variants before it ever asks for the image itself.
class _OnePixelBundle extends CachingAssetBundle {
  static const _photo = 'assets/anchors/ba_stairs_ctr_1.jpg';

  static final _png = Uint8List.fromList(const [
    0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, //
    0x00, 0x00, 0x00, 0x0D, 0x49, 0x48, 0x44, 0x52,
    0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x01,
    0x08, 0x06, 0x00, 0x00, 0x00, 0x1F, 0x15, 0xC4,
    0x89, 0x00, 0x00, 0x00, 0x0A, 0x49, 0x44, 0x41,
    0x54, 0x78, 0x9C, 0x63, 0x00, 0x01, 0x00, 0x00,
    0x05, 0x00, 0x01, 0x0D, 0x0A, 0x2D, 0xB4, 0x00,
    0x00, 0x00, 0x00, 0x49, 0x45, 0x4E, 0x44, 0xAE,
    0x42, 0x60, 0x82,
  ]);

  @override
  Future<ByteData> load(String key) async {
    if (key == 'AssetManifest.bin') {
      return const StandardMessageCodec().encodeMessage(<String, Object>{
        _photo: <Object>[
          <String, Object>{'asset': _photo},
        ],
      })!;
    }
    return ByteData.view(_png.buffer);
  }
}
