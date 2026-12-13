import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:campus_path_navigator/data/campus_data.dart';
import 'package:campus_path_navigator/models/location.dart';
import 'package:campus_path_navigator/screens/startup_screen.dart';

void main() {
  test('catalog has unique IDs and valid coordinates', () {
    expect(allLocations.map((l) => l.id).toSet().length, allLocations.length);
    for (final loc in allLocations) {
      expect(loc.latitude, inInclusiveRange(3.10, 3.15), reason: loc.id);
      expect(loc.longitude, inInclusiveRange(101.62, 101.68), reason: loc.id);
    }
  });
  test('FSKTM overlaps parking and cafeteria without duplicating All', () {
    for (final id in ['parking_fcsit', 'cafeteria_fsktm']) {
      final loc = allLocations.firstWhere((l) => l.id == id);
      expect(
        searchLocations(
          '',
          category: LocationCategory.fsktm,
        ).any((l) => l.id == id),
        isTrue,
      );
      expect(
        searchLocations('', category: loc.category).any((l) => l.id == id),
        isTrue,
      );
      expect(searchLocations('').where((l) => l.id == id).length, 1);
    }
  });
  test('old cloud categories normalize without changing IDs', () {
    final lab = CampusLocation.fromMap('micro_lab_1', {
      'category': 'laboratories',
      'building': 'Block A',
    });
    final office = CampusLocation.fromMap('admin_office', {
      'category': 'administrative',
    });
    final college = CampusLocation.fromMap('kk8', {'category': 'buildings'});
    expect(lab.category, LocationCategory.fsktm);
    expect(office.category, LocationCategory.fsktm);
    expect(college.category, LocationCategory.accommodation);
    expect(
      CampusLocation.fromMap('custom', {
        'building': 'Block A',
        'category': 'buildings',
      }).category,
      LocationCategory.buildings,
    );
  });
  test('cloud override wins once and metadata survives serialization', () {
    final loc = allLocations.firstWhere((l) => l.id == 'international_house');
    final restored = CampusLocation.fromMap(
      loc.id,
      loc.toMap(),
    ).copyWith(imageUrl: 'photo');
    expect(restored.isOffCampus, isTrue);
    expect(restored.sourceUrl, loc.sourceUrl);
    expect(restored.accessibilityVerified, isFalse);
    expect(
      searchLocations(
        '',
        extra: [restored, restored],
      ).where((l) => l.id == loc.id).length,
      1,
    );
  });
  test('all 13 colleges and off-campus residences are available', () {
    final accommodation = searchLocations(
      '',
      category: LocationCategory.accommodation,
    );
    for (var n = 1; n <= 13; n++) {
      expect(accommodation.any((l) => l.id == 'kk$n'), isTrue);
    }
    expect(accommodation.where((l) => l.isOffCampus).length, 3);
    expect(
      searchLocations(
        'exam hall',
        category: LocationCategory.buildings,
      ).any((l) => l.id == 'exam_hall'),
      isTrue,
    );
    expect(
      searchLocations(
        '',
        category: LocationCategory.buildings,
      ).any((l) => l.belongsToFsktm),
      isFalse,
    );
  });
  test('user supplied Nurich coordinates and all KK cafeterias are retained', () {
    final kk6 = allLocations.firstWhere((l) => l.id == 'cafeteria_kk6');
    final kk13 = allLocations.firstWhere((l) => l.id == 'cafeteria_kk13');
    expect(kk6.latitude, 3.1144417040497347);
    expect(kk6.longitude, 101.65413117979902);
    expect(kk13.latitude, 3.120655606975418);
    expect(kk13.longitude, 101.6400512999002);
    expect(kk13.isOffCampus, isTrue);
    for (var n = 1; n <= 13; n++) {
      expect(searchLocations('', category: LocationCategory.cafeterias).any((l) => l.id == 'cafeteria_kk$n'), isTrue);
    }
  });
  testWidgets('startup displays logo, loading and retry state', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: StartupScreen()));
    expect(find.byType(Image), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    var retried = false;
    await tester.pumpWidget(
      MaterialApp(
        home: StartupScreen(hasError: true, onRetry: () => retried = true),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();
    expect(retried, isTrue);
    expect(find.byType(CircularProgressIndicator), findsNothing);
  });
}
