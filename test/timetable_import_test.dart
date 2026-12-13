import 'dart:convert';
import 'dart:typed_data';

import 'package:campus_path_navigator/services/timetable_import.dart';
import 'package:flutter_test/flutter_test.dart';

// The same fixture the text parser's tests use, so a routing regression shows
// up as "the text export stopped importing" rather than a subtle diff.
const _text = '''Mon 20/Apr/2026 14:00 - 16:00Occurrence: 1
Code: WIG3004
Semester: SEMESTER 2
Activity: LECTURE
Campus: UNIVERSITI MALAYA KUALA LUMPUR
Room: Makmal Mikro 1 FSKTM (50)''';

const _icsFile = 'BEGIN:VCALENDAR\r\n'
    'VERSION:2.0\r\n'
    'PRODID:-//TimeEdit//EN\r\n'
    'BEGIN:VEVENT\r\n'
    'DTSTART;TZID=Asia/Kuala_Lumpur:20260420T140000\r\n'
    'DTEND;TZID=Asia/Kuala_Lumpur:20260420T160000\r\n'
    'SUMMARY:WIG3004 LECTURE\r\n'
    'LOCATION:Makmal Mikro 1 FSKTM (50)\r\n'
    'END:VEVENT\r\n'
    'END:VCALENDAR\r\n';

void main() {
  group('detectTimetableFormat', () {
    test('recognises an .ics file', () {
      expect(detectTimetableFormat(_icsFile), TimetableFormat.ics);
    });

    test('recognises one with a BOM', () {
      expect(detectTimetableFormat('﻿$_icsFile'), TimetableFormat.ics);
    });

    test('anything else is treated as the text export', () {
      expect(detectTimetableFormat(_text), TimetableFormat.text);
      expect(detectTimetableFormat(''), TimetableFormat.text);
    });
  });

  group('parseTimetableAuto', () {
    test('routes an .ics through the calendar parser', () {
      final r = parseTimetableAuto(_icsFile);
      expect(r.entries, hasLength(1));
      expect(r.entries.single.code, 'WIG3004');
      expect(r.entries.single.startMin, 14 * 60);
    });

    test('routes the text export through the text parser', () {
      final r = parseTimetableAuto(_text);
      expect(r.entries, hasLength(1));
      expect(r.entries.single.code, 'WIG3004');
      expect(r.entries.single.roomRaw, 'Makmal Mikro 1 FSKTM (50)');
    });

    test('both formats yield the same class from the same timetable', () {
      final a = parseTimetableAuto(_icsFile).entries.single;
      final b = parseTimetableAuto(_text).entries.single;
      expect(a.code, b.code);
      expect(a.activity, b.activity);
      expect(a.weekday, b.weekday);
      expect(a.startMin, b.startMin);
      expect(a.endMin, b.endMin);
      expect(a.roomRaw, b.roomRaw);
      expect(a.firstDate, b.firstDate);
    });

    test('garbage produces a fatal issue, not an exception', () {
      final r = parseTimetableAuto('just some notes I typed');
      expect(r.entries, isEmpty);
      expect(r.issues.any((i) => i.isFatal), isTrue);
    });
  });

  group('decodeTimetableBytes', () {
    test('decodes UTF-8', () {
      final issues = <ParseIssue>[];
      final s = decodeTimetableBytes(
          Uint8List.fromList(utf8.encode(_icsFile)), issues);
      expect(issues, isEmpty);
      expect(detectTimetableFormat(s!), TimetableFormat.ics);
    });

    test('decodes UTF-8 with a BOM', () {
      final issues = <ParseIssue>[];
      final s = decodeTimetableBytes(
          Uint8List.fromList(utf8.encode('﻿$_icsFile')), issues);
      expect(issues, isEmpty);
      expect(detectTimetableFormat(s!), TimetableFormat.ics);
      expect(parseTimetableAuto(s).entries, hasLength(1));
    });

    test('keeps a malformed byte from costing the whole timetable', () {
      final bytes = <int>[...utf8.encode(_icsFile), 0xC3];
      final issues = <ParseIssue>[];
      final s = decodeTimetableBytes(Uint8List.fromList(bytes), issues);
      expect(s, isNotNull);
      expect(parseTimetableAuto(s!).entries, hasLength(1));
    });

    test('refuses UTF-16 rather than producing mojibake', () {
      final issues = <ParseIssue>[];
      final s = decodeTimetableBytes(
          Uint8List.fromList([0xFF, 0xFE, 0x42, 0x00]), issues);
      expect(s, isNull);
      expect(issues.single.isFatal, isTrue);
      expect(issues.single.message, contains('UTF-8'));
    });

    test('refuses an empty file', () {
      final issues = <ParseIssue>[];
      expect(decodeTimetableBytes(Uint8List(0), issues), isNull);
      expect(issues.single.isFatal, isTrue);
    });

    test('refuses a file too big to be a timetable', () {
      final issues = <ParseIssue>[];
      final s =
          decodeTimetableBytes(Uint8List(kMaxImportBytes + 1), issues);
      expect(s, isNull);
      expect(issues.single.message, contains('too big'));
    });
  });
}
