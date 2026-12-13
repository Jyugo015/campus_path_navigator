import 'package:flutter_test/flutter_test.dart';

import 'package:campus_path_navigator/models/timetable_entry.dart';
import 'package:campus_path_navigator/services/timetable_parser.dart';

/// One real Syllabus Plus block. Note `Occurrence: 1` glued to the header.
const _sample = '''Mon 20/Apr/2026 14:00 - 16:00Occurrence: 1
Code: WIG3004
Semester: SEMESTER 2
Activity: LECTURE
Campus: UNIVERSITI MALAYA KUALA LUMPUR
Room: Makmal Mikro 1 FSKTM (50)''';

String _block(String header, {String code = 'WIG3004', String room = 'Makmal Mikro 1 FSKTM (50)'}) =>
    '''$header
Code: $code
Semester: SEMESTER 2
Activity: LECTURE
Campus: UNIVERSITI MALAYA KUALA LUMPUR
Room: $room''';

void main() {
  group('parseTimetable', () {
    test('parses the real sample block', () {
      final r = parseTimetable(_sample);

      expect(r.entries, hasLength(1));
      final e = r.entries.single;
      expect(e.code, 'WIG3004');
      expect(e.activity, 'LECTURE');
      expect(e.semester, 'SEMESTER 2');
      expect(e.weekday, DateTime.monday);
      expect(e.startMin, 14 * 60);
      expect(e.endMin, 16 * 60);
      expect(e.roomRaw, 'Makmal Mikro 1 FSKTM (50)');
      expect(e.firstDate, '2026-04-20');
      expect(e.lastDate, '2026-04-20');
      expect(e.occurrences, 1);
      // A single occurrence is a one-off, not a weekly slot — flag it.
      expect(e.needsReview, isTrue);
    });

    test("'Occurrence: N' glued to the header does not become a key", () {
      final r = parseTimetable(_sample);
      // If the glue broke splitting, the code/room would be missing.
      expect(r.entries.single.code, 'WIG3004');
      expect(r.entries.single.roomRaw, isNotEmpty);
    });

    test('a semester of dated blocks collapses to one weekly entry', () {
      final text = [
        _block('Mon 20/Apr/2026 14:00 - 16:00Occurrence: 1'),
        _block('Mon 27/Apr/2026 14:00 - 16:00Occurrence: 2'),
        _block('Mon 04/May/2026 14:00 - 16:00Occurrence: 3'),
      ].join('\n\n');

      final r = parseTimetable(text);
      expect(r.entries, hasLength(1));
      final e = r.entries.single;
      expect(e.occurrences, 3);
      expect(e.firstDate, '2026-04-20');
      expect(e.lastDate, '2026-05-04');
      expect(e.dates, ['2026-04-20', '2026-04-27', '2026-05-04']);
      expect(e.datesTruncated, isFalse);
      expect(e.needsReview, isFalse);
    });

    test('distinct slots stay distinct', () {
      final text = [
        _block('Mon 20/Apr/2026 14:00 - 16:00Occurrence: 1'),
        _block('Wed 22/Apr/2026 09:00 - 10:00Occurrence: 1',
            code: 'WIA2005', room: 'Dewan Kuliah 1 FSKTM (200)'),
      ].join('\n\n');

      final r = parseTimetable(text);
      expect(r.entries, hasLength(2));
      // Sorted by weekday then start time.
      expect(r.entries[0].weekday, DateTime.monday);
      expect(r.entries[1].weekday, DateTime.wednesday);
      expect(r.entries[1].code, 'WIA2005');
    });

    test('a room change mid-semester keeps one entry and flags it', () {
      final text = [
        _block('Mon 20/Apr/2026 14:00 - 16:00Occurrence: 1'),
        _block('Mon 27/Apr/2026 14:00 - 16:00Occurrence: 2'),
        _block('Mon 04/May/2026 14:00 - 16:00Occurrence: 3',
            room: 'Dewan Kuliah 2 FSKTM (200)'),
      ].join('\n\n');

      final r = parseTimetable(text);
      // Room is not part of the dedup key — two cards in one grid cell would
      // be worse than one card plus a warning.
      expect(r.entries, hasLength(1));
      final e = r.entries.single;
      expect(e.occurrences, 3);
      // Modal room wins.
      expect(e.roomRaw, 'Makmal Mikro 1 FSKTM (50)');
      expect(e.needsReview, isTrue);
      expect(r.warnings.any((i) => i.message.contains('room differs')), isTrue);
    });

    test('weekday comes from the date, not the day token', () {
      // 20/Apr/2026 is a Monday; the text lies and says Fri.
      final r = parseTimetable(_block('Fri 20/Apr/2026 14:00 - 16:00'));
      expect(r.entries.single.weekday, DateTime.monday);
      expect(r.warnings.any((i) => i.message.contains('Monday')), isTrue);
    });

    test('an impossible date is rejected, not rolled forward', () {
      // DateTime(2026, 4, 31) silently becomes 1 May.
      final r = parseTimetable(_block('Fri 31/Apr/2026 14:00 - 16:00'));
      expect(r.entries, isEmpty);
      expect(r.skippedBlocks, 1);
    });

    test('two-digit years are read as 20xx', () {
      final r = parseTimetable(_block('Mon 20/Apr/26 14:00 - 16:00'));
      expect(r.entries.single.firstDate, '2026-04-20');
    });

    test('a numeric month works too', () {
      final r = parseTimetable(_block('Mon 20/04/2026 14:00 - 16:00'));
      expect(r.entries.single.firstDate, '2026-04-20');
    });

    test('an end time at or before the start is skipped', () {
      final r = parseTimetable(_block('Mon 20/Apr/2026 16:00 - 14:00'));
      expect(r.entries, isEmpty);
      expect(r.skippedBlocks, 1);
    });

    test('a missing course code still imports, flagged', () {
      final text = '''Mon 20/Apr/2026 14:00 - 16:00Occurrence: 1
Activity: LECTURE
Room: Makmal Mikro 1 FSKTM (50)''';
      final r = parseTimetable(text);
      expect(r.entries, hasLength(1));
      expect(r.entries.single.code, '');
      expect(r.entries.single.displayTitle, 'Class');
      expect(r.entries.single.needsReview, isTrue);
    });

    test('a missing room still imports, flagged', () {
      final text = '''Mon 20/Apr/2026 14:00 - 16:00Occurrence: 1
Code: WIG3004
Activity: LECTURE''';
      final r = parseTimetable(text);
      expect(r.entries.single.roomRaw, '');
      expect(r.entries.single.needsReview, isTrue);
    });

    test('unknown keys are ignored, not treated as errors', () {
      final text = '''Mon 20/Apr/2026 14:00 - 16:00Occurrence: 1
Code: WIG3004
Staff: Dr Someone
Group: G1
Weeks: 1-14
Activity: LECTURE
Room: Makmal Mikro 1 FSKTM (50)''';
      final r = parseTimetable(text);
      expect(r.entries, hasLength(1));
      expect(r.entries.single.code, 'WIG3004');
      expect(r.entries.single.roomRaw, 'Makmal Mikro 1 FSKTM (50)');
    });

    test('a "14:00 - 16:00" line is never parsed as a key/value pair', () {
      final text = '''Mon 20/Apr/2026 14:00 - 16:00Occurrence: 1
Code: WIG3004
Activity: LECTURE
Room: Makmal Mikro 1 FSKTM (50)''';
      final r = parseTimetable(text);
      expect(r.entries.single.activity, 'LECTURE');
    });

    test('text with no blocks reports a fatal issue and does not throw', () {
      final r = parseTimetable('just some random words, no timetable here');
      expect(r.entries, isEmpty);
      expect(r.issues.single.isFatal, isTrue);
    });

    test('empty input does not throw', () {
      expect(parseTimetable('').entries, isEmpty);
      expect(parseTimetable('   \n\n  ').entries, isEmpty);
    });

    test('a garbage block between good ones does not lose the good ones', () {
      final text = [
        _block('Mon 20/Apr/2026 14:00 - 16:00'),
        'Tue 99/Zzz/2026 10:00 - 11:00\nCode: JUNK',
        _block('Wed 22/Apr/2026 09:00 - 10:00', code: 'WIA2005'),
      ].join('\n\n');
      final r = parseTimetable(text);
      // The junk header can't even match the date regex, so it is simply not
      // a block — the two real ones must survive regardless.
      expect(r.entries.map((e) => e.code), containsAll(['WIG3004', 'WIA2005']));
    });

    test('CRLF line endings parse the same as LF', () {
      final r = parseTimetable(_sample.replaceAll('\n', '\r\n'));
      expect(r.entries.single.code, 'WIG3004');
      expect(r.entries.single.roomRaw, 'Makmal Mikro 1 FSKTM (50)');
    });

    test('ids are unique within one import', () {
      final text = [
        _block('Mon 20/Apr/2026 14:00 - 16:00'),
        _block('Mon 20/Apr/2026 16:00 - 18:00', code: 'WIA2005'),
        _block('Tue 21/Apr/2026 09:00 - 10:00', code: 'WIA2005'),
      ].join('\n\n');
      final r = parseTimetable(text);
      final ids = r.entries.map((e) => e.id).toSet();
      expect(ids, hasLength(r.entries.length));
    });
  });

  group('date helpers', () {
    test('month tokens', () {
      expect(monthFromToken('Apr'), 4);
      expect(monthFromToken('APRIL'), 4);
      expect(monthFromToken('dis'), 12); // Bahasa Malaysia
      expect(monthFromToken('7'), 7);
      expect(monthFromToken('13'), isNull);
      expect(monthFromToken('xyz'), isNull);
    });

    test('dateFromParts round-trips and rejects impossible days', () {
      expect(dateFromParts('20', 'Apr', '2026'), DateTime(2026, 4, 20));
      expect(dateFromParts('31', 'Apr', '2026'), isNull);
      expect(dateFromParts('29', 'Feb', '2024'), DateTime(2024, 2, 29));
      expect(dateFromParts('29', 'Feb', '2025'), isNull);
    });
  });

  group('TimetableEntry', () {
    const e = TimetableEntry(
      id: 'x',
      code: 'WIG3004',
      activity: 'LECTURE',
      weekday: DateTime.monday,
      startMin: 14 * 60,
      endMin: 16 * 60,
      roomRaw: 'Micro Lab 1',
      dates: ['2026-04-20', '2026-05-04'],
      firstDate: '2026-04-20',
      lastDate: '2026-05-04',
    );

    test('formats times without intl', () {
      expect(e.timeLabel, '14:00 – 16:00');
      expect(formatMinutes(9 * 60 + 5), '09:05');
    });

    test('occursOn respects the imported dates', () {
      expect(e.occursOn(DateTime(2026, 4, 20)), isTrue);
      // 27 Apr is a Monday inside the span but was NOT in the paste — a
      // cancelled or break week must not show a phantom class.
      expect(e.occursOn(DateTime(2026, 4, 27)), isFalse);
      expect(e.occursOn(DateTime(2026, 5, 4)), isTrue);
      // Wrong weekday.
      expect(e.occursOn(DateTime(2026, 4, 21)), isFalse);
    });

    test('a hand-entered class with no dates recurs every week', () {
      const manual = TimetableEntry(
        id: 'y',
        code: 'ABC',
        activity: 'LAB',
        weekday: DateTime.wednesday,
        startMin: 600,
        endMin: 660,
        roomRaw: '',
      );
      expect(manual.occursOn(DateTime(2026, 4, 22)), isTrue);
      expect(manual.occursOn(DateTime(2027, 1, 6)), isTrue);
      expect(manual.occursOn(DateTime(2026, 4, 23)), isFalse);
    });

    test('coversTime brackets the slot', () {
      expect(e.coversTime(DateTime(2026, 4, 20, 13, 59)), isFalse);
      expect(e.coversTime(DateTime(2026, 4, 20, 14, 0)), isTrue);
      expect(e.coversTime(DateTime(2026, 4, 20, 15, 59)), isTrue);
      expect(e.coversTime(DateTime(2026, 4, 20, 16, 0)), isFalse);
    });

    test('survives a Firestore round-trip', () {
      final back = TimetableEntry.fromMap(e.id, e.toMap());
      expect(back.code, e.code);
      expect(back.weekday, e.weekday);
      expect(back.startMin, e.startMin);
      expect(back.roomRaw, e.roomRaw);
      expect(back.dates, e.dates);
      expect(back.isOnline, e.isOnline);
    });

    test('the online flag round-trips and copyWith can clear it', () {
      final online = e.copyWith(isOnline: true);
      expect(online.isOnline, isTrue);
      expect(TimetableEntry.fromMap(online.id, online.toMap()).isOnline, isTrue);
      expect(online.copyWith(isOnline: false).isOnline, isFalse);
    });

    test('a class stored before the online flag existed reads as offline', () {
      final legacy = Map<String, dynamic>.from(e.toMap())..remove('isOnline');
      expect(TimetableEntry.fromMap(e.id, legacy).isOnline, isFalse);
    });
  });
}
