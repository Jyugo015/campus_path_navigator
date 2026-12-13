import '../models/timetable_entry.dart';

/// Shared machinery for every timetable import format.
///
/// TimeEdit can export the same timetable as text, iCal, CSV, Excel or PDF.
/// The formats differ only in how ONE OCCURRENCE of a class is written down —
/// a dated text block, a `VEVENT`, a spreadsheet row. Everything after that is
/// identical: fold the occurrences of a course into one weekly slot, pick the
/// room it usually runs in, and remember the exact dates so a semester break
/// stays empty.
///
/// So [RawOccurrence] is the seam. A format parser's only job is to produce a
/// list of them; [collapseOccurrences] does the rest, and any new format gets
/// the collapse behaviour — and its warnings — for free.
///
/// Pure Dart on purpose: no Flutter imports, no campus-data coupling (room
/// strings stay raw; `matchRoom` is applied by the caller), no `intl`.

// ── Regexes ───────────────────────────────────────────────────────────────

/// `Room: Makmal Mikro 1 FSKTM (50)`
///
/// The key group excludes digits and colons, so `14:00 - 16:00` on a stray
/// line can never be mistaken for a key/value pair.
///
/// `multiLine`, so it works equally on a text-export block body and on an
/// unescaped iCal `DESCRIPTION` — which is why the .ics parser can reuse it.
final RegExp kKvRe = RegExp(
  r'^[ \t]*([A-Za-z][A-Za-z /&]{1,29}?)[ \t]*:[ \t]*(.*)$',
  multiLine: true,
);

/// Pulls `Key: Value` pairs out of [body].
///
/// Keys are lower-cased with runs of whitespace collapsed; empty values are
/// dropped. First value wins — a stray repeated key shouldn't clobber the real
/// one.
Map<String, String> keyValuesFrom(String body) {
  final kv = <String, String>{};
  for (final m in kKvRe.allMatches(body)) {
    final k = m.group(1)!.toLowerCase().replaceAll(RegExp(r'\s+'), ' ').trim();
    final v = m.group(2)!.trim();
    if (v.isNotEmpty) kv.putIfAbsent(k, () => v);
  }
  return kv;
}

// ── Results ───────────────────────────────────────────────────────────────

enum ParseSeverity { fatal, warning, info }

class ParseIssue {
  final ParseSeverity severity;
  final String message;

  /// Index of the offending block, when it came from one.
  final int? blockIndex;

  /// First ~80 chars of the block, so the user can find it in their paste.
  final String? snippet;

  const ParseIssue(this.severity, this.message, {this.blockIndex, this.snippet});

  bool get isFatal => severity == ParseSeverity.fatal;
}

class TimetableParseResult {
  final List<TimetableEntry> entries;
  final List<ParseIssue> issues;

  const TimetableParseResult({required this.entries, required this.issues});

  bool get isEmpty => entries.isEmpty;
  int get skippedBlocks =>
      issues.where((i) => i.blockIndex != null && i.isFatal).length;
  List<ParseIssue> get warnings =>
      issues.where((i) => i.severity != ParseSeverity.info).toList();
}

// ── Dates without `intl` ──────────────────────────────────────────────────

const Map<String, int> _kMonth3 = {
  'jan': 1, 'feb': 2, 'mar': 3, 'apr': 4, 'may': 5, 'jun': 6,
  'jul': 7, 'aug': 8, 'sep': 9, 'oct': 10, 'nov': 11, 'dec': 12,
  // Bahasa Malaysia — Syllabus Plus is sometimes localised.
  'mac': 3, 'mei': 5, 'ogo': 8, 'okt': 10, 'dis': 12,
};

const Map<String, int> _kDay3 = {
  'mon': 1, 'tue': 2, 'wed': 3, 'thu': 4, 'fri': 5, 'sat': 6, 'sun': 7,
  // Bahasa Malaysia.
  'isn': 1, 'sel': 2, 'rab': 3, 'kha': 4, 'jum': 5, 'sab': 6, 'aha': 7,
};

int? monthFromToken(String token) {
  final n = int.tryParse(token);
  if (n != null) return (n >= 1 && n <= 12) ? n : null;
  final k = token.toLowerCase();
  return k.length >= 3 ? _kMonth3[k.substring(0, 3)] : null;
}

/// 1 (Monday) .. 7 (Sunday) for an English or Malay day token, else null.
int? weekdayFromToken(String token) {
  if (token.length < 3) return null;
  return _kDay3[token.toLowerCase().substring(0, 3)];
}

DateTime? dateFromParts(String d, String mon, String yr) {
  final day = int.tryParse(d);
  final m = monthFromToken(mon);
  var y = int.tryParse(yr);
  if (day == null || m == null || y == null) return null;
  if (y < 100) y += 2000;
  if (y < 1900 || y > 2200) return null;
  final dt = DateTime(y, m, day);
  // DateTime(2026, 4, 31) silently rolls forward to 1 May — reject that.
  if (dt.month != m || dt.day != day) return null;
  return dt;
}

// ── The seam ──────────────────────────────────────────────────────────────

/// One occurrence of one class, as read out of whichever file format.
///
/// Fields a format can't supply arrive empty rather than null-checked at every
/// call site; [collapseOccurrences] turns "empty" into a warning plus
/// `needsReview` so nothing is silently guessed.
class RawOccurrence {
  final DateTime date;
  final int weekday;

  /// Minutes from midnight, local wall clock.
  final int startMin;
  final int endMin;

  /// `''` when the format didn't give one.
  final String code;

  /// Upper-cased; `''` when unknown.
  final String activity;

  /// Course name, when the format carries one separately from the code —
  /// iCal `SUMMARY` usually does, the text export doesn't.
  final String? title;

  final String? semester;

  /// Verbatim room string; `matchRoom` is the caller's job.
  final String roomRaw;

  const RawOccurrence({
    required this.date,
    required this.weekday,
    required this.startMin,
    required this.endMin,
    required this.code,
    required this.activity,
    this.title,
    this.semester,
    required this.roomRaw,
  });

  /// Room is deliberately NOT part of the key: a lecture that moves room for
  /// a few weeks must not become two cards stacked in one grid cell.
  ///
  /// [title] stands in for a missing code so two code-less courses sharing a
  /// slot can't merge into one entry — the text export always has a code, but
  /// an iCal `SUMMARY` may be all there is.
  String get key =>
      '${code.isEmpty ? (title ?? '') : code}|$activity|$weekday|$startMin|$endMin';
}

/// Collapses many dated occurrences into one recurring weekly entry each.
List<TimetableEntry> collapseOccurrences(
    List<RawOccurrence> slots, List<ParseIssue> issues) {
  final groups = <String, List<RawOccurrence>>{};
  for (final s in slots) {
    groups.putIfAbsent(s.key, () => []).add(s);
  }

  final out = <TimetableEntry>[];
  final stamp = DateTime.now().millisecondsSinceEpoch;
  var seq = 0;

  for (final group in groups.values) {
    group.sort((a, b) => a.date.compareTo(b.date));
    final first = group.first;

    // Rooms by frequency: the modal room is primary, the rest are flagged.
    final roomCounts = <String, int>{};
    for (final s in group) {
      if (s.roomRaw.isEmpty) continue;
      roomCounts[s.roomRaw] = (roomCounts[s.roomRaw] ?? 0) + 1;
    }
    final sortedRooms = roomCounts.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    final roomRaw = sortedRooms.isEmpty ? '' : sortedRooms.first.key;

    // Same treatment for the title: a formatting wobble in one week's SUMMARY
    // shouldn't decide what the course is called all semester.
    final titleCounts = <String, int>{};
    for (final s in group) {
      final t = s.title?.trim() ?? '';
      if (t.isEmpty) continue;
      titleCounts[t] = (titleCounts[t] ?? 0) + 1;
    }
    final sortedTitles = titleCounts.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    final title = sortedTitles.isEmpty ? null : sortedTitles.first.key;

    var needsReview = false;
    final label = '${first.code.isEmpty ? "Class" : first.code} '
        '${weekdayShort(first.weekday)} ${formatMinutes(first.startMin)}';

    if (sortedRooms.length > 1) {
      needsReview = true;
      final others = sortedRooms.skip(1).fold<int>(0, (a, e) => a + e.value);
      issues.add(ParseIssue(
        ParseSeverity.warning,
        '$label: the room differs on $others of ${group.length} dates. '
        'Using "$roomRaw".',
      ));
    }
    if (first.code.isEmpty) {
      needsReview = true;
      issues.add(ParseIssue(ParseSeverity.warning,
          '$label: no course code found — add one after importing.'));
    }
    if (roomRaw.isEmpty) {
      needsReview = true;
      issues.add(ParseIssue(ParseSeverity.warning,
          '$label: no room found — set one after importing.'));
    }
    if (group.length == 1) {
      // A single occurrence is a one-off (makeup class), not a weekly slot.
      // Import it, but say so rather than quietly repeating it every week.
      needsReview = true;
      issues.add(ParseIssue(
        ParseSeverity.info,
        '$label: only one date found (${isoDate(first.date)}) — imported as a '
        'weekly slot, delete it if it was a one-off.',
      ));
    }

    final dates = group.map((s) => isoDate(s.date)).toList();
    final truncated = dates.length > TimetableEntry.kMaxDates;

    out.add(TimetableEntry(
      id: makeEntryId(first, stamp, seq++),
      code: first.code,
      title: title,
      activity: first.activity,
      semester: first.semester,
      weekday: first.weekday,
      startMin: first.startMin,
      endMin: first.endMin,
      roomRaw: roomRaw,
      firstDate: isoDate(group.first.date),
      lastDate: isoDate(group.last.date),
      dates: truncated ? const [] : dates,
      datesTruncated: truncated,
      occurrences: group.length,
      needsReview: needsReview,
    ));
  }

  // Deterministic order makes golden tests possible.
  out.sort((a, b) {
    final w = a.weekday.compareTo(b.weekday);
    if (w != 0) return w;
    final t = a.startMin.compareTo(b.startMin);
    if (t != 0) return t;
    return a.code.compareTo(b.code);
  });
  return out;
}

/// Same shape as the id generation in add_location_screen.dart: a readable
/// slug plus a timestamp, with a sequence number so one import can't collide
/// with itself.
String makeEntryId(RawOccurrence s, int stamp, int seq) {
  final slug = (s.code.isEmpty ? 'class' : s.code)
      .toLowerCase()
      .replaceAll(RegExp(r'[^a-z0-9]+'), '_')
      .replaceAll(RegExp(r'^_+|_+$'), '');
  return '${slug}_${s.weekday}_${s.startMin}_${stamp}_$seq';
}
