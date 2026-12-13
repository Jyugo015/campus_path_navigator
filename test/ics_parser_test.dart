import 'package:campus_path_navigator/services/ics_parser.dart';
import 'package:flutter_test/flutter_test.dart';

// Fixtures mirror test/timetable_parser_test.dart's `_sample` / `_block`
// style: one builder with sensible defaults, overridden per test.

String _ics(String body) => 'BEGIN:VCALENDAR\r\n'
    'VERSION:2.0\r\n'
    'PRODID:-//TimeEdit//EN\r\n'
    '$body\r\n'
    'END:VCALENDAR\r\n';

String _vevent({
  String dtstart = 'DTSTART;TZID=Asia/Kuala_Lumpur:20260420T140000',
  String dtend = 'DTEND;TZID=Asia/Kuala_Lumpur:20260420T160000',
  String summary = 'WIG3004 LECTURE',
  String? location = 'Makmal Mikro 1 FSKTM (50)',
  String? description =
      r'Code: WIG3004\nSemester: SEMESTER 2\nActivity: LECTURE\nRoom: Makmal Mikro 1 FSKTM (50)',
  String extra = '',
}) {
  final lines = <String>[
    'BEGIN:VEVENT',
    'UID:${summary.hashCode}@timeedit',
    dtstart,
    if (dtend.isNotEmpty) dtend,
    'SUMMARY:$summary',
    if (location != null) 'LOCATION:$location',
    if (description != null) 'DESCRIPTION:$description',
    if (extra.isNotEmpty) extra,
    'END:VEVENT',
  ];
  return lines.join('\r\n');
}

/// Three weekly occurrences of the same class, as TimeEdit writes a semester.
String _weekly(List<String> days, {String location = 'Makmal Mikro 1 FSKTM (50)'}) =>
    days
        .map((d) => _vevent(
              dtstart: 'DTSTART;TZID=Asia/Kuala_Lumpur:${d}T140000',
              dtend: 'DTEND;TZID=Asia/Kuala_Lumpur:${d}T160000',
              location: location,
            ))
        .join('\r\n');

void main() {
  group('ics lexer', () {
    test('unfolds continuation lines with no separator', () {
      final lines = unfoldIcsLines(
          'DESCRIPTION:Code: WIG\r\n 3004\r\n\tX\r\nSUMMARY:Hi\r\n');
      expect(lines[0], 'DESCRIPTION:Code: WIG3004X');
      expect(lines[1], 'SUMMARY:Hi');
    });

    test('strips a leading BOM', () {
      expect(unfoldIcsLines('\uFEFFBEGIN:VCALENDAR').first, 'BEGIN:VCALENDAR');
    });

    test('splits name, params and value', () {
      final p = parseIcsPropertyLine(
          'DTSTART;TZID=Asia/Kuala_Lumpur;VALUE=DATE-TIME:20260420T140000')!;
      expect(p.name, 'DTSTART');
      expect(p.param('tzid'), 'Asia/Kuala_Lumpur');
      expect(p.param('VALUE'), 'DATE-TIME');
      expect(p.rawValue, '20260420T140000');
    });

    test('a quoted parameter may contain both ; and :', () {
      final p = parseIcsPropertyLine('ORGANIZER;CN="Lim, A;B":mailto:a@b.com')!;
      expect(p.name, 'ORGANIZER');
      expect(p.param('CN'), 'Lim, A;B');
      expect(p.rawValue, 'mailto:a@b.com');
    });

    test('keeps colons that belong to the value', () {
      expect(parseIcsPropertyLine('SUMMARY:14:00 - 16:00')!.rawValue,
          '14:00 - 16:00');
    });

    test('a line with no colon is not a property', () {
      expect(parseIcsPropertyLine('not a property'), isNull);
      expect(parseIcsPropertyLine('   '), isNull);
    });

    test('unescapes text in a single pass', () {
      expect(unescapeIcsText(r'Lab A\, B\; C\\D'), r'Lab A, B; C\D');
      expect(unescapeIcsText(r'one\ntwo'), 'one\ntwo');
    });

    test(r'an escaped backslash before n does not become a newline', () {
      // In the file: `\\n` — a literal backslash, then the letter n.
      expect(unescapeIcsText(r'C:\\next'), r'C:\next');
      expect(unescapeIcsText(r'C:\\next').contains('\n'), isFalse);
    });

    test('parses durations', () {
      expect(parseIcsDuration('PT2H'), const Duration(hours: 2));
      expect(parseIcsDuration('PT1H30M'), const Duration(minutes: 90));
      expect(parseIcsDuration('P1DT2H'), const Duration(days: 1, hours: 2));
      expect(parseIcsDuration('P1W'), const Duration(days: 7));
      expect(parseIcsDuration('nonsense'), isNull);
      expect(parseIcsDuration(''), isNull);
    });
  });

  group('parseIcs', () {
    test('reads a TimeEdit-shaped event', () {
      final r = parseIcs(_ics(_vevent()));
      expect(r.entries, hasLength(1));
      final e = r.entries.single;
      expect(e.code, 'WIG3004');
      expect(e.activity, 'LECTURE');
      expect(e.semester, 'SEMESTER 2');
      expect(e.roomRaw, 'Makmal Mikro 1 FSKTM (50)');
      expect(e.weekday, DateTime.monday);
      expect(e.startMin, 14 * 60);
      expect(e.endMin, 16 * 60);
      expect(e.firstDate, '2026-04-20');
    });

    test('looksLikeIcs recognises the file, with or without a BOM', () {
      expect(looksLikeIcs(_ics(_vevent())), isTrue);
      expect(looksLikeIcs('\uFEFF${_ics(_vevent())}'), isTrue);
      expect(looksLikeIcs('Mon 20/Apr/2026 14:00 - 16:00'), isFalse);
    });

    test('a folded DESCRIPTION still yields its key/value pairs', () {
      final folded = 'BEGIN:VEVENT\r\n'
          'DTSTART;TZID=Asia/Kuala_Lumpur:20260420T140000\r\n'
          'DTEND;TZID=Asia/Kuala_Lumpur:20260420T160000\r\n'
          'SUMMARY:Class\r\n'
          r'DESCRIPTION:Code: WIG'
          '\r\n 3004\\nActivity: LEC\r\n TURE\\nRoom: Makmal Mik\r\n ro 1\r\n'
          'END:VEVENT';
      final r = parseIcs(_ics(folded));
      expect(r.entries, hasLength(1));
      expect(r.entries.single.code, 'WIG3004');
      expect(r.entries.single.activity, 'LECTURE');
      expect(r.entries.single.roomRaw, 'Makmal Mikro 1');
    });

    test('unescapes commas and semicolons in LOCATION', () {
      final r = parseIcs(
          _ics(_vevent(location: r'Lab A\, Level 2\; Block B', description: null)));
      expect(r.entries.single.roomRaw, 'Lab A, Level 2; Block B');
    });

    test('CRLF and LF parse identically', () {
      final crlf = parseIcs(_ics(_vevent()));
      final lf = parseIcs(_ics(_vevent()).replaceAll('\r\n', '\n'));
      expect(lf.entries.single.code, crlf.entries.single.code);
      expect(lf.entries.single.startMin, crlf.entries.single.startMin);
      expect(lf.entries.single.firstDate, crlf.entries.single.firstDate);
    });

    test('a UTC time is shifted to Malaysia, not to the device timezone', () {
      final r = parseIcs(_ics(_vevent(
        dtstart: 'DTSTART:20260420T060000Z',
        dtend: 'DTEND:20260420T080000Z',
      )));
      expect(r.entries.single.startMin, 14 * 60);
      expect(r.entries.single.endMin, 16 * 60);
      expect(r.entries.single.weekday, DateTime.monday);
    });

    test('a UTC time that crosses midnight lands on the next day', () {
      // 17:00Z Monday is 01:00 Tuesday in Malaysia. Asserted with no
      // DateTime.now() anywhere, so it fails if toLocal() ever creeps in.
      final r = parseIcs(_ics(_vevent(
        dtstart: 'DTSTART:20260420T170000Z',
        dtend: 'DTEND:20260420T190000Z',
      )));
      final e = r.entries.single;
      expect(e.firstDate, '2026-04-21');
      expect(e.weekday, DateTime.tuesday);
      expect(e.startMin, 60);
      expect(e.endMin, 3 * 60);
    });

    test('a +08 TZID is taken as wall clock with no warning', () {
      final r = parseIcs(_ics(_vevent()));
      expect(r.entries.single.startMin, 14 * 60);
      expect(
          r.issues.where((i) => i.message.contains('timezone')), isEmpty);
    });

    test('an unknown TZID keeps the wall clock and warns exactly once', () {
      final body = [
        _vevent(
          dtstart: 'DTSTART;TZID=Europe/Stockholm:20260420T140000',
          dtend: 'DTEND;TZID=Europe/Stockholm:20260420T160000',
        ),
        _vevent(
          dtstart: 'DTSTART;TZID=Europe/Stockholm:20260427T140000',
          dtend: 'DTEND;TZID=Europe/Stockholm:20260427T160000',
        ),
      ].join('\r\n');
      final r = parseIcs(_ics(body));
      expect(r.entries.single.startMin, 14 * 60);
      final warns =
          r.issues.where((i) => i.message.contains('Europe/Stockholm'));
      expect(warns, hasLength(1));
    });

    test('a floating time is taken as written', () {
      final r = parseIcs(_ics(_vevent(
        dtstart: 'DTSTART:20260420T140000',
        dtend: 'DTEND:20260420T160000',
      )));
      expect(r.entries.single.startMin, 14 * 60);
    });

    test('DURATION stands in for a missing DTEND', () {
      final r = parseIcs(_ics(_vevent(dtend: '', extra: 'DURATION:PT1H30M')));
      expect(r.entries.single.startMin, 14 * 60);
      expect(r.entries.single.endMin, 15 * 60 + 30);
    });

    test('an event with neither DTEND nor DURATION is skipped', () {
      final r = parseIcs(_ics(_vevent(dtend: '')));
      expect(r.entries, isEmpty);
      expect(r.skippedBlocks, 1);
    });

    test('an event that ends before it starts is skipped', () {
      final r = parseIcs(_ics(_vevent(
        dtend: 'DTEND;TZID=Asia/Kuala_Lumpur:20260420T120000',
      )));
      expect(r.entries, isEmpty);
      expect(r.skippedBlocks, 1);
    });

    test('an all-day entry is skipped but real classes survive', () {
      final body = [
        'BEGIN:VEVENT\r\nDTSTART;VALUE=DATE:20260501\r\n'
            'DTEND;VALUE=DATE:20260502\r\nSUMMARY:Labour Day\r\nEND:VEVENT',
        _weekly(['20260420', '20260427']),
      ].join('\r\n');
      final r = parseIcs(_ics(body));
      expect(r.entries, hasLength(1));
      expect(r.entries.single.occurrences, 2);
      expect(r.issues.any((i) => i.message.contains('all-day')), isTrue);
    });

    test('unknown properties are ignored', () {
      final r = parseIcs(_ics(_vevent(
        extra: 'SEQUENCE:3\r\nX-FOO:bar\r\n'
            'ORGANIZER;CN="Dept, FSKTM;KL":mailto:a@b.com\r\n'
            'ATTENDEE:mailto:c@d.com\r\nCLASS:PUBLIC',
      )));
      expect(r.entries, hasLength(1));
      expect(r.entries.single.code, 'WIG3004');
    });

    test('a nested VALARM does not leak its SUMMARY into the class', () {
      final r = parseIcs(_ics(_vevent(
        extra: 'BEGIN:VALARM\r\nACTION:DISPLAY\r\n'
            'SUMMARY:Reminder XYZ9999\r\nTRIGGER:-PT15M\r\nEND:VALARM',
      )));
      expect(r.entries, hasLength(1));
      expect(r.entries.single.code, 'WIG3004');
    });

    test('weekly occurrences collapse into one entry with exact dates', () {
      final r =
          parseIcs(_ics(_weekly(['20260420', '20260427', '20260504'])));
      expect(r.entries, hasLength(1));
      final e = r.entries.single;
      expect(e.occurrences, 3);
      expect(e.dates, ['2026-04-20', '2026-04-27', '2026-05-04']);
      expect(e.datesTruncated, isFalse);
      expect(e.needsReview, isFalse);
      expect(e.firstDate, '2026-04-20');
      expect(e.lastDate, '2026-05-04');
    });

    test('a mid-semester room change keeps the modal room and warns', () {
      final body = [
        _weekly(['20260420', '20260427']),
        _weekly(['20260504'], location: 'Dewan Kuliah 2 FSKTM (100)'),
      ].join('\r\n');
      final r = parseIcs(_ics(body));
      expect(r.entries, hasLength(1));
      expect(r.entries.single.roomRaw, 'Makmal Mikro 1 FSKTM (50)');
      expect(r.entries.single.needsReview, isTrue);
      expect(r.issues.any((i) => i.message.contains('room differs')), isTrue);
    });

    test('falls back to a Room: key when LOCATION is absent', () {
      final r = parseIcs(_ics(_vevent(location: null)));
      expect(r.entries.single.roomRaw, 'Makmal Mikro 1 FSKTM (50)');
    });

    test('recovers code and activity from SUMMARY alone', () {
      final r = parseIcs(_ics(_vevent(
        summary: 'WIG3004 Software Engineering LECTURE',
        description: null,
      )));
      final e = r.entries.single;
      expect(e.code, 'WIG3004');
      expect(e.activity, 'LECTURE');
      expect(e.title, 'Software Engineering');
    });

    test('a title is not stored when it would just repeat the code', () {
      final r = parseIcs(_ics(_vevent(summary: 'WIG3004', description: null)));
      expect(r.entries.single.title, isNull);
    });

    test('an event with nothing recoverable still imports, flagged', () {
      final r = parseIcs(_ics(_vevent(
        summary: 'Something',
        location: null,
        description: null,
      )));
      expect(r.entries, hasLength(1));
      final e = r.entries.single;
      expect(e.code, '');
      expect(e.roomRaw, '');
      expect(e.needsReview, isTrue);
      expect(r.warnings, isNotEmpty);
    });

    test('two code-less courses in the same slot do not merge', () {
      final body = [
        _vevent(summary: 'Badminton', location: 'Court 1', description: null),
        _vevent(summary: 'Chess Club', location: 'Room 2', description: null),
      ].join('\r\n');
      final r = parseIcs(_ics(body));
      expect(r.entries, hasLength(2));
    });

    test('an RRULE is flagged rather than silently ignored', () {
      final r = parseIcs(
          _ics(_vevent(extra: 'RRULE:FREQ=WEEKLY;UNTIL=20260701T000000Z')));
      expect(r.issues.any((i) => i.message.contains('repeat rules')), isTrue);
    });

    test('a calendar with no events is fatal', () {
      final r = parseIcs('BEGIN:VCALENDAR\r\nVERSION:2.0\r\nEND:VCALENDAR\r\n');
      expect(r.entries, isEmpty);
      expect(r.issues.any((i) => i.isFatal), isTrue);
    });

    test('a truncated file does not throw', () {
      final r = parseIcs('BEGIN:VCALENDAR\r\nBEGIN:VEVENT\r\n'
          'DTSTART;TZID=Asia/Kuala_Lumpur:20260420T140000');
      expect(r.entries, isEmpty);
      expect(r.issues, isNotEmpty);
    });

    test('more dates than kMaxDates truncates the list but keeps the span', () {
      final days = <String>[];
      var d = DateTime(2026, 1, 5); // a Monday
      for (var i = 0; i < 70; i++) {
        days.add('${d.year}'
            '${d.month.toString().padLeft(2, '0')}'
            '${d.day.toString().padLeft(2, '0')}');
        d = d.add(const Duration(days: 7));
      }
      final r = parseIcs(_ics(_weekly(days)));
      final e = r.entries.single;
      expect(e.occurrences, 70);
      expect(e.datesTruncated, isTrue);
      expect(e.dates, isEmpty);
      expect(e.firstDate, '2026-01-05');
    });

    test('ids are unique within one import', () {
      final body = [
        _weekly(['20260420']),
        _vevent(
          dtstart: 'DTSTART;TZID=Asia/Kuala_Lumpur:20260421T090000',
          dtend: 'DTEND;TZID=Asia/Kuala_Lumpur:20260421T110000',
        ),
      ].join('\r\n');
      final r = parseIcs(_ics(body));
      final ids = r.entries.map((e) => e.id).toSet();
      expect(ids, hasLength(r.entries.length));
    });

    test('empty and garbage input do not throw', () {
      expect(parseIcs('').entries, isEmpty);
      expect(parseIcs('garbage').entries, isEmpty);
      expect(parseIcs('BEGIN:VCALENDAR\r\n\r\n\r\n').entries, isEmpty);
    });
  });

  // Fixtures copied verbatim from a real UM TimeEdit export (142 events, 12
  // classes). UM puts every field in SUMMARY as escaped-comma values, leaves
  // DESCRIPTION as a bare `ID nnnnnn`, and writes all times as UTC with no
  // TZID and no RRULE.
  group('UM TimeEdit export', () {
    String um({
      required String dtstart,
      required String dtend,
      required String summary,
      required String location,
      String description = 'ID 147622',
    }) =>
        'BEGIN:VEVENT\r\n'
        'DTSTART:$dtstart\r\n'
        'DTEND:$dtend\r\n'
        'UID:147622--1186563199-0@timeedit.com\r\n'
        'DTSTAMP:20260811T075642Z\r\n'
        'SUMMARY:$summary\r\n'
        'LOCATION:$location\r\n'
        'DESCRIPTION:$description\r\n'
        'END:VEVENT';

    test('reads a real lecture event end to end', () {
      final r = parseIcs(_ics(um(
        dtstart: '20250317T010000Z',
        dtend: '20250317T040000Z',
        summary: r'PEMPROSESAN IMEJ DIGITAL\, WIG2001/2024/S2/1\, LECTURE',
        location: 'BILIK KULIAH 2 FSKTM',
      )));
      expect(r.entries, hasLength(1));
      final e = r.entries.single;
      expect(e.code, 'WIG2001');
      expect(e.activity, 'LECTURE');
      expect(e.title, 'PEMPROSESAN IMEJ DIGITAL');
      expect(e.semester, '2024/S2');
      expect(e.roomRaw, 'BILIK KULIAH 2 FSKTM');
      // 01:00Z is 09:00 in Malaysia; 17 March 2025 is a Monday.
      expect(e.weekday, DateTime.monday);
      expect(e.startMin, 9 * 60);
      expect(e.endMin, 12 * 60);
      expect(e.firstDate, '2025-03-17');
    });

    test('a parenthesised activity is kept whole', () {
      final r = parseIcs(_ics(um(
        dtstart: '20250707T033000Z',
        dtend: '20250707T053000Z',
        summary: r'PEMPROSESAN IMEJ DIGITAL\, WIG2001/2024/S2/1\, EXAM(PHYSICAL)',
        location: 'Exam Hold Room W',
      )));
      expect(r.entries.single.activity, 'EXAM(PHYSICAL)');
    });

    test('a cross-listed course keeps one code and one entry', () {
      final r = parseIcs(_ics(um(
        dtstart: '20250318T080000Z',
        dtend: '20250318T100000Z',
        summary: r'EKSPLORASI MATEMATIK\, EKSPLORASI MATEMATIK\, '
            r'GBS0029/2024/S2/1\, GIS1016/2024/S2/1\, LECTURE',
        location: 'BILIK TUTORIAL MATEMATIK 1 ISM FS (27)',
      )));
      expect(r.entries, hasLength(1));
      final e = r.entries.single;
      expect(e.code, 'GBS0029');
      expect(e.activity, 'LECTURE');
      // The name is printed twice — it must not come back doubled.
      expect(e.title, 'EKSPLORASI MATEMATIK');
    });

    test('a folded SUMMARY with a mirrored section reassembles', () {
      final folded = 'BEGIN:VEVENT\r\n'
          'DTSTART:20250317T060000Z\r\n'
          'DTEND:20250317T090000Z\r\n'
          r'SUMMARY:PEMBANGUNAN PERMAINAN\, WIG3005/'
          '\r\n'
          r' 2024/S2/1\, WIG3005/2024/S2/1M\, LECT'
          '\r\n'
          ' URE\r\n'
          'LOCATION:MAKMAL MIKRO 6 FSKTM\r\n'
          'DESCRIPTION:ID 147712\r\n'
          'END:VEVENT';
      final e = parseIcs(_ics(folded)).entries.single;
      expect(e.code, 'WIG3005');
      expect(e.activity, 'LECTURE');
      expect(e.title, 'PEMBANGUNAN PERMAINAN');
      expect(e.startMin, 14 * 60);
    });

    test('a bare ID description contributes no bogus fields', () {
      final e = parseIcs(_ics(um(
        dtstart: '20250317T030000Z',
        dtend: '20250317T060000Z',
        summary: r'REALITI MAYA\, WIG3004/2024/S2/1\, LECTURE',
        location: 'MAKMAL MIKRO 6 FSKTM',
        description: 'ID 147622',
      ))).entries.single;
      expect(e.code, 'WIG3004');
      expect(e.title, 'REALITI MAYA');
    });

    test('a double space inside a course name is collapsed', () {
      final e = parseIcs(_ics(um(
        dtstart: '20250318T050000Z',
        dtend: '20250318T080000Z',
        summary: r'PENGATURCARAAN  MULTIMEDIA\, WIG3003/2024/S2/1\, '
            r'WIG3003/2024/S2/1M\, LECTURE',
        location: 'MAKMAL STROUSTRUP FSKTM',
      ))).entries.single;
      expect(e.title, 'PENGATURCARAAN MULTIMEDIA');
    });

    test('two sections of one course stay separate classes', () {
      final body = [
        um(
          dtstart: '20250317T030000Z',
          dtend: '20250317T060000Z',
          summary: r'REALITI MAYA\, WIG3004/2024/S2/1\, LECTURE',
          location: 'MAKMAL MIKRO 6 FSKTM',
        ),
        um(
          dtstart: '20250321T070000Z',
          dtend: '20250321T100000Z',
          summary: r'REALITI MAYA\, WIG3004/2024/S2/2\, LECTURE',
          location: 'MAKMAL MIKRO 6 FSKTM',
        ),
      ].join('\r\n');
      final r = parseIcs(_ics(body));
      expect(r.entries, hasLength(2));
      expect(r.entries.map((e) => e.weekday),
          containsAll([DateTime.monday, DateTime.friday]));
    });

    test('a whole semester of one course collapses to one weekly class', () {
      final body = List.generate(14, (i) {
        final d = DateTime(2025, 3, 17).add(Duration(days: 7 * i));
        final stamp = '${d.year}${d.month.toString().padLeft(2, '0')}'
            '${d.day.toString().padLeft(2, '0')}';
        return um(
          dtstart: '${stamp}T010000Z',
          dtend: '${stamp}T040000Z',
          summary: r'PEMPROSESAN IMEJ DIGITAL\, WIG2001/2024/S2/1\, LECTURE',
          location: 'BILIK KULIAH 2 FSKTM',
        );
      }).join('\r\n');
      final r = parseIcs(_ics(body));
      expect(r.entries, hasLength(1));
      final e = r.entries.single;
      expect(e.occurrences, 14);
      expect(e.needsReview, isFalse);
      expect(e.dates.first, '2025-03-17');
      expect(e.dates.last, '2025-06-16');
      expect(r.skippedBlocks, 0);
    });
  });
}
