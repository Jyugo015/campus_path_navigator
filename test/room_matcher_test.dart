import 'package:flutter_test/flutter_test.dart';

import 'package:campus_path_navigator/data/room_matcher.dart';

void main() {
  group('normalizeRoom', () {
    test('strips the trailing capacity but keeps a bilingual bracket', () {
      expect(normalizeRoom('Makmal Mikro 1 FSKTM (50)'), 'makmal mikro 1');
      // The general \([^)]*\) strip would destroy this — it must not.
      expect(normalizeRoom('Makmal Mikro 1 (Micro Lab 1)'),
          'makmal mikro 1 micro lab 1');
    });

    test('strips faculty and campus noise', () {
      expect(normalizeRoom('Dewan Kuliah 1 FSKTM (200)'), 'dewan kuliah 1');
      expect(
          normalizeRoom('Micro Lab 3 FCSIT UNIVERSITI MALAYA KUALA LUMPUR'),
          'micro lab 3');
    });

    test('collapses punctuation and whitespace', () {
      expect(normalizeRoom('  DK-2 ,  '), 'dk 2');
    });
  });

  group('roomVariants', () {
    test('generates the English form of a Malay room name', () {
      expect(roomVariants('bilik seminar 1'), contains('seminar room 1'));
      expect(roomVariants('dewan kuliah 1'), contains('lecture hall 1'));
      expect(roomVariants('makmal mikro 1'), contains('micro lab 1'));
    });

    test('generates the Malay form of an English room name', () {
      expect(roomVariants('micro lab 1'), contains('makmal mikro 1'));
    });

    test('longer phrases win over shorter ones', () {
      // 'makmal mikro' must not be mangled into 'lab mikro' by the bare
      // 'makmal' -> 'lab' rule.
      expect(roomVariants('makmal mikro 1'), contains('micro lab 1'));
    });
  });

  group('matchRoom', () {
    test('resolves the real timetable room string', () {
      final m = matchRoom('Makmal Mikro 1 FSKTM (50)');
      expect(m.locationId, 'micro_lab_1');
      expect(m.confidence, RoomMatchConfidence.exact);
      expect(m.needsReview, isFalse);
    });

    test('resolves a lecture hall in Malay', () {
      final m = matchRoom('Dewan Kuliah 1 FSKTM (200)');
      expect(m.locationId, 'lecture_hall_1');
      expect(m.needsReview, isFalse);
    });

    test('resolves the English form of the same room', () {
      expect(matchRoom('Micro Lab 1').locationId, 'micro_lab_1');
      expect(matchRoom('Lecture Hall 1').locationId, 'lecture_hall_1');
    });

    test('resolves a spaced short code', () {
      final m = matchRoom('DK 2');
      expect(m.locationId, 'bb_dewan_kuliah_2');
      expect(m.locationId, isNotNull);
    });

    test('resolves a Malay name our keywords lack', () {
      // ba_seminar_room_1's keywords only carry the English form — the Malay
      // noun table is what closes this gap.
      final m = matchRoom('Bilik Seminar 1');
      expect(m.locationId, 'ba_seminar_room_1');
    });

    test('a room number is never swallowed by a longer number', () {
      // 'micro lab 1' must not be matched by containment against 'micro lab
      // 10' / 'micro lab 11'. Assert the guard directly rather than relying on
      // lab 10 not existing yet.
      for (final n in [3, 4, 5, 6]) {
        expect(matchRoom('Micro Lab $n').locationId, isNot('micro_lab_1'),
            reason: 'Micro Lab $n leaked into Micro Lab 1');
      }
      expect(matchRoom('Micro Lab 1').locationId, 'micro_lab_1');
    });

    test('a bare faculty token resolves to nothing', () {
      // normalizeRoom strips FSKTM entirely — if this ever returned a room it
      // would mean searchLocations' fsktm -> "block a"/"block b" alias leaked
      // through and picked an arbitrary FCSIT room.
      final m = matchRoom('FSKTM');
      expect(m.locationId, isNull);
      expect(m.confidence, RoomMatchConfidence.none);
    });

    test('a generic word resolves to nothing', () {
      for (final q in ['lab', 'makmal', 'bilik', 'seminar', 'kuliah']) {
        expect(matchRoom(q).locationId, isNull, reason: '"$q" matched a room');
      }
    });

    test('empty and junk input never throw and never guess', () {
      expect(matchRoom('').confidence, RoomMatchConfidence.none);
      expect(matchRoom('   ').confidence, RoomMatchConfidence.none);
      expect(matchRoom('(50)').confidence, RoomMatchConfidence.none);
    });

    test('an unmatched room offers no id but may offer candidates', () {
      final m = matchRoom('Bilik Rahsia 99 FSKTM (12)');
      expect(m.locationId, isNull);
      expect(m.needsReview, isTrue);
    });

    test('every auto-assigned id is a real location', () {
      const queries = [
        'Makmal Mikro 1 FSKTM (50)',
        'Dewan Kuliah 1 FSKTM (200)',
        'Dewan Kuliah 2 FSKTM (200)',
        'Micro Lab 3',
        'Bilik Seminar 1',
        'DK 2',
      ];
      for (final q in queries) {
        final m = matchRoom(q);
        if (m.locationId == null) continue;
        expect(locationForId(m.locationId), isNotNull,
            reason: '"$q" resolved to a dangling id ${m.locationId}');
      }
    });
  });
}
