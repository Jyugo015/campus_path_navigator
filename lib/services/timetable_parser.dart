import '../models/timetable_entry.dart';
import 'timetable_common.dart';

/// Re-exported so callers that only know about `parseTimetable` keep getting
/// `TimetableParseResult`, `ParseIssue` and the date helpers from one import.
export 'timetable_common.dart';

/// Parses a UM Syllabus Plus timetable copy-paste into weekly [TimetableEntry]s.
///
/// This is the TEXT format — the table students can copy off the timetable page,
/// and what TimeEdit's "Text" download contains. A block looks like:
///
///     Mon 20/Apr/2026 14:00 - 16:00Occurrence: 1
///     Code: WIG3004
///     Semester: SEMESTER 2
///     Activity: LECTURE
///     Campus: UNIVERSITI MALAYA KUALA LUMPUR
///     Room: Makmal Mikro 1 FSKTM (50)
///
/// Two quirks drive the design: `Occurrence: N` is glued to the end of the
/// header line with no separator, and a full semester pastes as MANY dated
/// blocks per course which must collapse into one weekly slot each.
///
/// Only the block-reading half lives here. Everything downstream — folding
/// occurrences into weekly entries, modal room, the `dates` list — is shared
/// with the other formats in [timetable_common.dart].
///
/// Pure Dart on purpose — no Flutter imports, and no campus-data coupling
/// (room strings come out raw; `matchRoom` is applied by the caller). That
/// keeps it unit-testable against text fixtures with no widget binding.
///
/// [parseTimetable] never throws.

// ── Regexes ───────────────────────────────────────────────────────────────

/// `Mon 20/Apr/2026 14:00 - 16:00`
///
/// Deliberately NOT anchored at the end: `Occurrence: 1` is glued on. The day
/// token is optional because it may be localised or missing.
final RegExp kHeaderRe = RegExp(
  r'(?:^|\n)[ \t]*'
  r'(?:([A-Za-z]{2,9})[,.]?[ \t]+)?' // 1 day name (optional)
  r'(\d{1,2})[/\-. ]([A-Za-z]{3,9}|\d{1,2})[/\-. ](\d{2,4})' // 2 d 3 mon 4 yr
  r'[ \t]+(\d{1,2})[:.](\d{2})' // 5 6 start
  r'[ \t]*(?:-|–|—|to)[ \t]*'
  r'(\d{1,2})[:.](\d{2})', // 7 8 end
  caseSensitive: false,
);

// ── Parsing ───────────────────────────────────────────────────────────────

TimetableParseResult parseTimetable(String raw) {
  try {
    return _parse(raw);
  } catch (e) {
    return TimetableParseResult(entries: const [], issues: [
      ParseIssue(ParseSeverity.fatal, "Couldn't read that text ($e)."),
    ]);
  }
}

TimetableParseResult _parse(String raw) {
  final text = raw.replaceAll('\r\n', '\n').replaceAll('\r', '\n');
  final heads = kHeaderRe.allMatches(text).toList();
  final issues = <ParseIssue>[];

  if (heads.isEmpty) {
    return TimetableParseResult(entries: const [], issues: [
      const ParseIssue(
        ParseSeverity.fatal,
        'No class blocks found. Copy the whole timetable table, including the '
        'date and time lines (e.g. "Mon 20/Apr/2026 14:00 - 16:00").',
      ),
    ]);
  }

  if (text.substring(0, heads.first.start).trim().length > 40) {
    issues.add(const ParseIssue(
        ParseSeverity.info, 'Ignored the text before the first class block.'));
  }

  final slots = <RawOccurrence>[];
  for (var i = 0; i < heads.length; i++) {
    final head = heads[i];
    final end = i + 1 < heads.length ? heads[i + 1].start : text.length;
    final body = text.substring(head.end, end);
    final snippet = _snippet(text, head.start, end);
    try {
      final slot = _parseBlock(head, body, i, issues);
      if (slot != null) {
        slots.add(slot);
      } else {
        issues.add(ParseIssue(ParseSeverity.fatal, "Couldn't read this block.",
            blockIndex: i, snippet: snippet));
      }
    } catch (e) {
      issues.add(ParseIssue(ParseSeverity.fatal, "Couldn't read this block ($e).",
          blockIndex: i, snippet: snippet));
    }
  }

  return TimetableParseResult(
      entries: collapseOccurrences(slots, issues), issues: issues);
}

String _snippet(String text, int start, int end) {
  final s = text.substring(start, end).trim().replaceAll('\n', ' / ');
  return s.length <= 80 ? s : '${s.substring(0, 80)}…';
}

RawOccurrence? _parseBlock(
    RegExpMatch head, String body, int index, List<ParseIssue> issues) {
  final date = dateFromParts(head.group(2)!, head.group(3)!, head.group(4)!);
  if (date == null) return null;

  final sh = int.tryParse(head.group(5)!);
  final sm = int.tryParse(head.group(6)!);
  final eh = int.tryParse(head.group(7)!);
  final em = int.tryParse(head.group(8)!);
  if (sh == null || sm == null || eh == null || em == null) return null;
  if (sh > 23 || eh > 24 || sm > 59 || em > 59) return null;
  final startMin = sh * 60 + sm;
  final endMin = eh * 60 + em;
  if (endMin <= startMin) return null;

  // The weekday comes from the DATE, not the 'Mon' token: the date is
  // machine-generated and unambiguous, the token may be localised or absent.
  // A mismatch means the d/m order was misread — worth surfacing.
  final dayToken = head.group(1);
  if (dayToken != null) {
    final tokenDay = weekdayFromToken(dayToken);
    if (tokenDay != null && tokenDay != date.weekday) {
      issues.add(ParseIssue(
        ParseSeverity.warning,
        'Block ${index + 1}: the date ${isoDate(date)} is a '
        '${weekdayLong(date.weekday)}, but the text says "$dayToken". '
        'Using ${weekdayLong(date.weekday)}.',
        blockIndex: index,
      ));
    }
  }

  final kv = keyValuesFrom(body);

  final code = (kv['code'] ?? kv['module code'] ?? kv['module'] ?? '').trim();
  final activity =
      (kv['activity'] ?? kv['type'] ?? '').trim().toUpperCase();
  final room = (kv['room'] ?? kv['venue'] ?? kv['location'] ?? '').trim();

  return RawOccurrence(
    date: date,
    weekday: date.weekday,
    startMin: startMin,
    endMin: endMin,
    code: code,
    activity: activity,
    // The text export has no separate course-name field.
    title: null,
    semester: kv['semester'],
    roomRaw: room,
  );
}
