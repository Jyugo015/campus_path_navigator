import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:campus_path_navigator/app_theme.dart';
import 'package:campus_path_navigator/data/indoor_graph_data.dart';
import 'package:campus_path_navigator/models/indoor_graph.dart';
import 'package:campus_path_navigator/widgets/indoor_floors_view.dart';
import 'package:campus_path_navigator/widgets/indoor_map_geometry.dart';

/// The stacked floors view used to paint the destination marker inside the
/// per-floor loop, so an upper floor's plane hid it whenever the target sat on
/// a lower floor. These tests rasterise the widget and assert the marker
/// colours actually reach the screen — in the auto-opened flat plan, and in
/// the stacked overview where upper floors render as frosted glass.
void main() {
  Future<void> pump(WidgetTester tester, String locationId) async {
    final target = resolveIndoorDestination(locationId);
    expect(target, isNotNull, reason: '$locationId has no indoor node');
    await _pumpView(tester, target!.graph, target.node);
  }

  testWidgets('opens on the destination floor with the marker visible',
      (tester) async {
    await pump(tester, 'bb_micro_lab_3'); // ground floor of a 3-floor block
    final colors = await _colors(tester);
    expect(colors, contains(AppTheme.primaryBlue.toARGB32()),
        reason: 'destination room fill not visible');
    expect(colors, contains(AppTheme.danger.toARGB32()),
        reason: 'destination pin not visible');
  });

  testWidgets('marker survives the stacked overview under two floors',
      (tester) async {
    await pump(tester, 'bb_micro_lab_3');
    await tester.tap(find.byTooltip('Back to 3D view'));
    await tester.pumpAndSettle();

    final colors = await _colors(tester);
    // The pin is painted last, at full opacity, on every floor.
    expect(colors, contains(AppTheme.danger.toARGB32()),
        reason: 'pin hidden in the stacked view');
    // The room fill stays in its own floor's layer, so two glass floors tint
    // it — check for a recognisably blue pixel rather than the exact colour.
    expect(colors.any(_isBlueish), isTrue,
        reason: 'destination room does not show through the glass floors');
  });

  testWidgets('top-floor destination is marked', (tester) async {
    await pump(tester, 'bb_stroustrup_lab_1');
    final colors = await _colors(tester);
    expect(colors, contains(AppTheme.primaryBlue.toARGB32()));
    expect(colors, contains(AppTheme.danger.toARGB32()));
  });

  testWidgets('Block A mid-floor destination is marked', (tester) async {
    await pump(tester, 'ba_ccna_lab');
    final colors = await _colors(tester);
    expect(colors, contains(AppTheme.primaryBlue.toARGB32()));
    expect(colors, contains(AppTheme.danger.toARGB32()));
  });

  testWidgets('stairs / lift / entrance badges reach the screen',
      (tester) async {
    // Block B ground has all three, plus a qrAnchor that must NOT be badged.
    await pump(tester, 'bb_micro_lab_3');
    final colors = await _colors(tester);
    expect(colors, contains(0xFFFF9F43), reason: 'stairs badge missing');
    expect(colors, contains(0xFF26DE81), reason: 'lift badge missing');
    expect(colors, contains(0xFFEE5253), reason: 'entrance badge missing');
  });

  group('circulationMarker', () {
    IndoorNode node(String building, String id) =>
        indoorGraphs[building]!.nodes[id]!;

    test('badges stairs, lifts and entrances', () {
      expect(circulationMarker(node('Block B', 'bb_stairs_e_g'))?.code, 'S');
      expect(circulationMarker(node('Block B', 'bb_lift_g'))?.code, 'L');
      expect(circulationMarker(node('Block B', 'bb_g_entrance'))?.code, 'IN');
    });

    test('ignores rooms, corridors and QR anchors', () {
      expect(circulationMarker(node('Block B', 'bb_g_mlab3')), isNull);
      expect(circulationMarker(node('Block B', 'bb_g_c1')), isNull);
      expect(circulationMarker(node('Block B', 'bb_g_qr_entr')), isNull);
    });
  });
}

bool _isBlueish(int argb) {
  final r = (argb >> 16) & 0xFF, g = (argb >> 8) & 0xFF, b = argb & 0xFF;
  return b > 140 && b - r > 50 && b - g > 30;
}

final _key = GlobalKey();

Future<void> _pumpView(
    WidgetTester tester, BuildingGraph graph, IndoorNode node) async {
  tester.view.physicalSize = const Size(800, 900);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);

  await tester.pumpWidget(RepaintBoundary(
    key: _key,
    child: MaterialApp(
      home: Scaffold(
        body: IndoorFloorsView(graph: graph, destination: node),
      ),
    ),
  ));
  await tester.pumpAndSettle();
}

/// Every distinct RGB the widget actually painted.
Future<Set<int>> _colors(WidgetTester tester) async {
  final boundary =
      _key.currentContext!.findRenderObject() as RenderRepaintBoundary;
  // Both toImage and toByteData must run inside runAsync — the fake async
  // zone never completes their futures.
  ByteData? data;
  await tester.runAsync(() async {
    final image = await boundary.toImage();
    data = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
  });
  final bytes = data!.buffer.asUint8List();
  final found = <int>{};
  for (var i = 0; i + 3 < bytes.length; i += 4) {
    found.add(
        0xFF000000 | (bytes[i] << 16) | (bytes[i + 1] << 8) | bytes[i + 2]);
  }
  return found;
}
