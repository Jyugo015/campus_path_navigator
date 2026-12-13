import 'timetable_common.dart';

/// Parses an iCalendar (`.ics`) export into weekly [TimetableEntry]s.
///
/// This is the preferred import format. Unlike CSV or Excel — whose columns
/// change with whatever the student ticked in TimeEdit's export dialog — the
/// structure of an `.ics` is fixed by RFC 5545, and it carries one `VEVENT`
/// per actual class occurrence. That is exactly the shape
/// [collapseOccurrences] wants, so folding a semester into weekly slots is
/// shared verbatim with the text parser.
///
/// Only the reading of one `VEVENT` lives here. Pure Dart, no `intl`, no
/// iCalendar package: the subset that matters is small, and hand-rolling it
/// keeps the dependency list honest.
///
/// [parseIcs] never throws.

/// Malaysia is UTC+8 with no DST.
///
/// A FIXED offset, deliberately not `toLocal()`: the phone running this may
/// be in another timezone (a student testing at home overseas, an emulator on
/// UTC), and a timetable must not shift with it.
const Duration kMalaysiaOffset = Duration(hours: 8);

/// Zones that are UTC+8 year-round. A `TZID` outside this set can't be
/// resolved — no tz database ships with the app — so its wall clock is taken
/// at face value and the user is told.
const Set<String> _kPlus8Zones = {
  'asia/kuala_lumpur',
  'asia/singapore',
  'asia/kuching',
  'asia/brunei',
  'etc/gmt-8',
};

/// Guards against reading a whole file to decide it wasn't a calendar.
bool looksLikeIcs(String raw) {
  final head = raw.length <= 4096 ? raw : raw.substring(0, 4096);
  return head
      .replaceAll('﻿', '')
      .toUpperCase()
      .contains('BEGIN:VCALENDAR');
}

// ── Lexing (RFC 5545 §3.1) ────────────────────────────────────────────────

/// Splits [raw] into logical lines, undoing the 75-octet line folding.
///
/// A continuation line starts with a space or tab, and the rest of it joins
/// the previous line with NO separator. This has to happen before anything
/// scans for `BEGIN:`/`END:`, or a folded `DESCRIPTION` would be read as a
/// stray property.
List<String> unfoldIcsLines(String raw) {
  final text = raw
      .replaceAll('﻿', '')
      .replaceAll('\r\n', '\n')
      .replaceAll('\r', '\n');
  final out = <String>[];
  for (final line in text.split('\n')) {
    if (line.isNotEmpty && (line[0] == ' ' || line[0] == '\t')) {
      if (out.isNotEmpty) {
        out[out.length - 1] = out.last + line.substring(1);
        continue;
      }
      // A continuation with nothing to continue — treat as its own line
      // rather than dropping content.
      out.add(line.trimLeft());
      continue;
    }
    out.add(line);
  }
  return out;
}

/// One `NAME;PARAM=VALUE:value` line.
class IcsProperty {
  /// Upper-cased, e.g. `DTSTART`.
  final String name;

  /// Upper-cased keys, surrounding quotes stripped from values.
  final Map<String, String> params;

  /// Still escaped — use [text] for anything human-facing.
  final String rawValue;

  const IcsProperty(this.name, this.params, this.rawValue);

  String get text => unescapeIcsText(rawValue);

  String? param(String key) => params[key.toUpperCase()];
}

/// Parses one unfolded line, or null when it isn't a property.
///
/// The split points are found quote-aware: `ORGANIZER;CN="Lim, A;B":mailto:x`
/// has both a `;` and a `:` inside the parameter value.
IcsProperty? parseIcsPropertyLine(String line) {
  if (line.trim().isEmpty) return null;

  var inQuote = false;
  var colon = -1;
  for (var i = 0; i < line.length; i++) {
    final c = line[i];
    if (c == '"') {
      inQuote = !inQuote;
    } else if (c == ':' && !inQuote) {
      colon = i;
      break;
    }
  }
  if (colon < 0) return null;

  final left = line.substring(0, colon);
  final value = line.substring(colon + 1);

  final parts = _splitUnquoted(left, ';');
  final name = parts.first.trim().toUpperCase();
  if (name.isEmpty) return null;

  final params = <String, String>{};
  for (final p in parts.skip(1)) {
    final eq = p.indexOf('=');
    if (eq <= 0) continue;
    var v = p.substring(eq + 1).trim();
    if (v.length >= 2 && v.startsWith('"') && v.endsWith('"')) {
      v = v.substring(1, v.length - 1);
    }
    params[p.substring(0, eq).trim().toUpperCase()] = v;
  }
  return IcsProperty(name, params, value);
}

List<String> _splitUnquoted(String s, String sep) {
  final out = <String>[];
  final buf = StringBuffer();
  var inQuote = false;
  for (var i = 0; i < s.length; i++) {
    final c = s[i];
    if (c == '"') {
      inQuote = !inQuote;
      buf.write(c);
    } else if (c == sep && !inQuote) {
      out.add(buf.toString());
      buf.clear();
    } else {
      buf.write(c);
    }
  }
  out.add(buf.toString());
  return out;
}

/// Undoes RFC 5545 text escaping.
///
/// ONE left-to-right scan, not chained `replaceAll`s: chaining would turn a
/// literal backslash-then-n (written `\\n` in the file) into a newline, because
/// the `\\`→`\` pass leaves behind a `\n` for the next pass to eat.
String unescapeIcsText(String value) {
  if (!value.contains('\\')) return value;
  final buf = StringBuffer();
  for (var i = 0; i < value.length; i++) {
    final c = value[i];
    if (c != '\\' || i + 1 >= value.length) {
      buf.write(c);
      continue;
    }
    final next = value[++i];
    switch (next) {
      case 'n':
      case 'N':
        buf.write('\n');
      default:
        // `\,` `\;` `\\` and, forgivingly, any other escaped character.
        buf.write(next);
    }
  }
  return buf.toString();
}

// ── Dates and times ───────────────────────────────────────────────────────

/// A moment as Malaysia wall clock.
class IcsMoment {
  /// Local wall clock. Never a UTC [DateTime] — the conversion is already done.
  final DateTime wall;

  /// True for `VALUE=DATE`, which carries no time of day.
  final bool dateOnly;

  const IcsMoment(this.wall, {this.dateOnly = false});

  int get minutes => wall.hour * 60 + wall.minute;
}

final RegExp _kDateTimeRe =
    RegExp(r'^(\d{4})(\d{2})(\d{2})(?:T(\d{2})(\d{2})(\d{2})?(Z)?)?$');

/// Reads `DTSTART` / `DTEND` in any of the three forms RFC 5545 allows.
///
/// `onWarn` fires at most once per unresolvable `TZID`; the caller dedupes.
IcsMoment? parseIcsMoment(IcsProperty p, {void Function(String)? onWarn}) {
  final raw = p.rawValue.trim();
  final m = _kDateTimeRe.firstMatch(raw);
  if (m == null) return null;

  final y = int.parse(m.group(1)!);
  final mo = int.parse(m.group(2)!);
  final d = int.parse(m.group(3)!);
  if (mo < 1 || mo > 12 || d < 1 || d > 31) return null;

  final hasTime = m.group(4) != null;
  final isDateValue = (p.param('VALUE') ?? '').toUpperCase() == 'DATE';
  if (!hasTime || isDateValue) {
    final dt = DateTime(y, mo, d);
    if (dt.month != mo || dt.day != d) return null;
    return IcsMoment(dt, dateOnly: true);
  }

  final h = int.parse(m.group(4)!);
  final mi = int.parse(m.group(5)!);
  if (h > 23 || mi > 59) return null;
  final isUtc = m.group(7) == 'Z';

  if (isUtc) {
    // DateTime.utc(2026, 4, 31) silently rolls forward to 1 May — reject the
    // impossible date before shifting, or the rollover hides it.
    final utc = DateTime.utc(y, mo, d, h, mi);
    if (utc.month != mo || utc.day != d) return null;
    // Shift by a fixed +08:00 and read the fields back off the still-UTC
    // value. `.toLocal()` would use the DEVICE timezone instead.
    final shifted = utc.add(kMalaysiaOffset);
    return IcsMoment(DateTime(shifted.year, shifted.month, shifted.day,
        shifted.hour, shifted.minute));
  }

  final tzid = p.param('TZID');
  if (tzid != null &&
      tzid.isNotEmpty &&
      !_kPlus8Zones.contains(tzid.toLowerCase())) {
    onWarn?.call(tzid);
  }

  // TZID inside the +08 set, an unknown TZID, or a floating time: the written
  // wall clock is the best available answer in every case.
  final dt = DateTime(y, mo, d, h, mi);
  if (dt.month != mo || dt.day != d) return null;
  return IcsMoment(dt);
}

final RegExp _kDurationRe = RegExp(
  r'^[+-]?P(?:(\d+)W)?(?:(\d+)D)?(?:T(?:(\d+)H)?(?:(\d+)M)?(?:(\d+)S)?)?$',
  caseSensitive: false,
);

/// `PT2H`, `PT1H30M`, `P1DT2H`, `P1W` — used when a `VEVENT` has `DURATION`
/// instead of `DTEND`.
Duration? parseIcsDuration(String value) {
  final v = value.trim();
  if (v.isEmpty) return null;
  final m = _kDurationRe.firstMatch(v);
  if (m == null) return null;
  int g(int i) => int.tryParse(m.group(i) ?? '') ?? 0;
  final weeks = g(1), days = g(2), hours = g(3), mins = g(4), secs = g(5);
  if (weeks == 0 && days == 0 && hours == 0 && mins == 0 && secs == 0) {
    return null;
  }
  final dur = Duration(
      days: weeks * 7 + days, hours: hours, minutes: mins, seconds: secs);
  return v.startsWith('-') ? -dur : dur;
}

// ── Field extraction ──────────────────────────────────────────────────────
//
// UM's TimeEdit puts EVERYTHING in SUMMARY as comma-separated fields, and
// leaves DESCRIPTION as a bare `ID 145620`:
//
//     SUMMARY:PEMPROSESAN IMEJ DIGITAL\, WIG2001/2024/S2/1\, LECTURE
//     LOCATION:MAKMAL MIKRO 6 FSKTM
//     DESCRIPTION:ID 147622
//
// The shape is: one or more course-name fields, then one or more
// `CODE/YEAR/SEM/GROUP` fields (several when a course is cross-listed or has a
// mirrored section), then the activity LAST. The name is sometimes repeated
// verbatim, and the activity can be parenthesised — `EXAM(PHYSICAL)` — which
// is why the last field is taken whole rather than keyword-matched.
//
// Other institutions configure TimeEdit differently, so the `Key: Value`
// lookups and the loose regexes below stay as fallbacks. Anything still
// unresolved becomes a warning plus `needsReview` in collapseOccurrences,
// never a wrong guess.

/// A whole SUMMARY field that is a course code: `WIG2001/2024/S2/1`,
/// `GBS0029/2024/S2/1`, or a bare `WIG2001`.
final RegExp _kCourseFieldRe = RegExp(r'^([A-Z]{2,4}\d{4}[A-Z]?)(?:/(.*))?$');

/// What a TimeEdit SUMMARY yields once its comma fields are sorted out.
class _SummaryFields {
  final String code;
  final String activity;
  final String? title;
  final String? semester;

  const _SummaryFields(
      {this.code = '', this.activity = '', this.title, this.semester});
}

_SummaryFields _readSummaryFields(String summary) {
  final fields = summary
      .split(',')
      .map((s) => s.replaceAll(RegExp(r'\s+'), ' ').trim())
      .where((s) => s.isNotEmpty)
      .toList();
  if (fields.length < 2) return const _SummaryFields();

  var code = '';
  String? semester;
  final codeIndexes = <int>{};
  for (var i = 0; i < fields.length; i++) {
    final m = _kCourseFieldRe.firstMatch(fields[i]);
    if (m == null) continue;
    codeIndexes.add(i);
    if (code.isNotEmpty) continue;
    // First code wins; a cross-listed second code (GIS1016 beside GBS0029) is
    // the same class at the same time, so it would only split the group key.
    code = m.group(1)!;
    final rest = m.group(2)?.split('/') ?? const [];
    // `2024/S2/1` — year and semester, ignoring the section number.
    if (rest.length >= 2) semester = '${rest[0]}/${rest[1]}';
  }
  // Without a code field this isn't the TimeEdit layout; let the fallbacks run.
  if (codeIndexes.isEmpty) return const _SummaryFields();

  // The activity is always last, taken whole so `EXAM(PHYSICAL)` survives.
  var activity = '';
  final last = fields.length - 1;
  if (!codeIndexes.contains(last)) {
    activity = fields[last];
    codeIndexes.add(last);
  }

  // Whatever is left is the course name, deduplicated — TimeEdit repeats it.
  final names = <String>[];
  for (var i = 0; i < fields.length; i++) {
    if (codeIndexes.contains(i)) continue;
    if (!names.contains(fields[i])) names.add(fields[i]);
  }

  return _SummaryFields(
    code: code,
    activity: activity,
    title: names.isEmpty ? null : names.join(', '),
    semester: semester,
  );
}

const List<String> _kCodeKeys = [
  'code', 'module code', 'module', 'course', 'course code', 'subject',
  'kod', 'kod kursus',
];
const List<String> _kActivityKeys = ['activity', 'type', 'activity type', 'aktiviti'];
const List<String> _kRoomKeys = ['room', 'venue', 'location', 'bilik', 'ruang'];
const List<String> _kTitleKeys = [
  'module name', 'course name', 'title', 'name', 'nama kursus',
];

/// `WIG3004`, `WIA2005`, `CSA1001A`.
final RegExp _kCodeRe = RegExp(r'\b[A-Z]{2,4}\d{4}[A-Z]?\b');

final RegExp _kActivityRe = RegExp(
  r'\b(LECTURE|TUTORIAL|LABORATORY|LAB|PRACTICAL|SEMINAR|WORKSHOP|EXAM|TEST|'
  r'KULIAH|TUTORAN|MAKMAL|AMALI)\b',
  caseSensitive: false,
);

String _firstOf(Map<String, String> kv, List<String> keys) {
  for (final k in keys) {
    final v = kv[k]?.trim();
    if (v != null && v.isNotEmpty) return v;
  }
  return '';
}

// ── Parsing ───────────────────────────────────────────────────────────────

TimetableParseResult parseIcs(String raw) {
  try {
    return _parseIcs(raw);
  } catch (e) {
    return TimetableParseResult(entries: const [], issues: [
      ParseIssue(ParseSeverity.fatal, "Couldn't read that calendar file ($e)."),
    ]);
  }
}

TimetableParseResult _parseIcs(String raw) {
  final issues = <ParseIssue>[];
  final events = _collectEvents(unfoldIcsLines(raw), issues);

  if (events.isEmpty) {
    issues.insert(
      0,
      const ParseIssue(
        ParseSeverity.fatal,
        'No classes found in that file. In TimeEdit, choose Export → iCal and '
        'upload the file it downloads.',
      ),
    );
    return TimetableParseResult(entries: const [], issues: issues);
  }

  final slots = <RawOccurrence>[];
  final warnedZones = <String>{};
  var codeless = 0;
  var sawRrule = false;

  for (var i = 0; i < events.length; i++) {
    final ev = events[i];
    final snippet = _snippet(ev);
    try {
      if (_find(ev, 'RRULE') != null) sawRrule = true;
      final slot = _readEvent(ev, i, issues, warnedZones);
      if (slot == null) continue; // _readEvent already explained why
      if (slot.code.isEmpty) codeless++;
      slots.add(slot);
    } catch (e) {
      issues.add(ParseIssue(
          ParseSeverity.fatal, "Couldn't read this event ($e).",
          blockIndex: i, snippet: snippet));
    }
  }

  if (sawRrule) {
    issues.add(const ParseIssue(
      ParseSeverity.info,
      'This calendar uses repeat rules. Only the dates written out in the file '
      'were imported — check the weeks look right before you rely on it.',
    ));
  }
  if (slots.isNotEmpty && codeless * 2 > slots.length) {
    issues.add(const ParseIssue(
      ParseSeverity.info,
      "Most events had no course code — if this wasn't a timetable export, the "
      'result will look odd.',
    ));
  }

  return TimetableParseResult(
      entries: collapseOccurrences(slots, issues), issues: issues);
}

/// Walks the component tree and returns the properties of each `VEVENT`.
///
/// Nesting depth is tracked so a `VALARM` inside an event is skipped whole —
/// otherwise its own `SUMMARY` would overwrite the class's.
List<List<IcsProperty>> _collectEvents(
    List<String> lines, List<ParseIssue> issues) {
  final events = <List<IcsProperty>>[];
  List<IcsProperty>? current;
  var nested = 0;

  for (final line in lines) {
    final p = parseIcsPropertyLine(line);
    if (p == null) continue;

    if (p.name == 'BEGIN') {
      final comp = p.rawValue.trim().toUpperCase();
      if (current != null) {
        nested++;
      } else if (comp == 'VEVENT') {
        current = [];
      }
      // Anything else at top level (VCALENDAR, VTIMEZONE) is not collected,
      // so its properties can never be mistaken for an event's.
      continue;
    }

    if (p.name == 'END') {
      if (current == null) continue;
      if (nested > 0) {
        nested--;
        continue;
      }
      if (p.rawValue.trim().toUpperCase() == 'VEVENT') {
        events.add(current);
        current = null;
      }
      continue;
    }

    if (current != null && nested == 0) current.add(p);
  }

  if (current != null) {
    issues.add(const ParseIssue(ParseSeverity.warning,
        'The file ends in the middle of an event — that one was skipped.'));
  }
  return events;
}

IcsProperty? _find(List<IcsProperty> ev, String name) {
  for (final p in ev) {
    if (p.name == name) return p;
  }
  return null;
}

String _snippet(List<IcsProperty> ev) {
  final s = (_find(ev, 'SUMMARY')?.text ?? _find(ev, 'UID')?.text ?? '')
      .trim()
      .replaceAll('\n', ' / ');
  if (s.isEmpty) return '(event with no summary)';
  return s.length <= 80 ? s : '${s.substring(0, 80)}…';
}

RawOccurrence? _readEvent(List<IcsProperty> ev, int index,
    List<ParseIssue> issues, Set<String> warnedZones) {
  final snippet = _snippet(ev);

  void warnZone(String tzid) {
    if (!warnedZones.add(tzid)) return;
    issues.add(ParseIssue(
      ParseSeverity.warning,
      'Unknown timezone "$tzid" in the calendar — times were used exactly as '
      'written. Check them against your timetable.',
    ));
  }

  final startProp = _find(ev, 'DTSTART');
  if (startProp == null) {
    issues.add(ParseIssue(ParseSeverity.fatal, 'This event has no start time.',
        blockIndex: index, snippet: snippet));
    return null;
  }
  final start = parseIcsMoment(startProp, onWarn: warnZone);
  if (start == null) {
    issues.add(ParseIssue(
        ParseSeverity.fatal, "Couldn't read this event's start time.",
        blockIndex: index, snippet: snippet));
    return null;
  }
  if (start.dateOnly) {
    // An all-day entry in a timetable feed is a public holiday or a break
    // marker, not a class.
    issues.add(ParseIssue(
      ParseSeverity.info,
      'Skipped an all-day entry ("$snippet") — it has no class time.',
    ));
    return null;
  }

  IcsMoment? end;
  final endProp = _find(ev, 'DTEND');
  if (endProp != null) {
    end = parseIcsMoment(endProp, onWarn: warnZone);
  } else {
    final dur = parseIcsDuration(_find(ev, 'DURATION')?.rawValue ?? '');
    if (dur != null) end = IcsMoment(start.wall.add(dur));
  }
  if (end == null) {
    issues.add(ParseIssue(
        ParseSeverity.fatal, 'This event has no end time or duration.',
        blockIndex: index, snippet: snippet));
    return null;
  }

  final startMin = start.minutes;
  final endMin = end.minutes;
  final sameDay = end.wall.year == start.wall.year &&
      end.wall.month == start.wall.month &&
      end.wall.day == start.wall.day;
  if (!sameDay || endMin <= startMin) {
    issues.add(ParseIssue(
      ParseSeverity.fatal,
      'This event ends before it starts, or runs past midnight.',
      blockIndex: index,
      snippet: snippet,
    ));
    return null;
  }

  final summary = _find(ev, 'SUMMARY')?.text ?? '';
  final description = _find(ev, 'DESCRIPTION')?.text ?? '';
  final locationRaw = _find(ev, 'LOCATION')?.text.trim() ?? '';

  // UM's TimeEdit leaves DESCRIPTION as a bare `ID 147622` — no colon, so no
  // pairs come out of it — but other institutions do put `Key: Value` lines
  // there, and kKvRe handles both.
  final kv = {
    ...keyValuesFrom(summary),
    ...keyValuesFrom(description),
  };
  final sf = _readSummaryFields(summary);

  var code = _firstOf(kv, _kCodeKeys);
  if (code.isEmpty) code = sf.code;
  if (code.isEmpty) {
    code = _kCodeRe.firstMatch(summary)?.group(0) ??
        _kCodeRe.firstMatch(description)?.group(0) ??
        '';
  }

  var activity = _firstOf(kv, _kActivityKeys);
  if (activity.isEmpty) activity = sf.activity;
  if (activity.isEmpty) {
    activity = _kActivityRe.firstMatch(summary)?.group(0) ??
        _kActivityRe.firstMatch(description)?.group(0) ??
        '';
  }

  // LOCATION is the field iCal reserves for exactly this, so it wins.
  final room = locationRaw.isNotEmpty ? locationRaw : _firstOf(kv, _kRoomKeys);

  return RawOccurrence(
    date: DateTime(start.wall.year, start.wall.month, start.wall.day),
    weekday: start.wall.weekday,
    startMin: startMin,
    endMin: endMin,
    code: code.trim(),
    activity: activity.trim().toUpperCase(),
    title: sf.title ?? _titleFrom(kv, summary, code, activity),
    semester: kv['semester'] ?? sf.semester,
    roomRaw: room,
  );
}

/// The course name, when there is one worth keeping.
///
/// Falls back to the SUMMARY with the code and activity tokens stripped —
/// `WIG3004 LECTURE Software Engineering` still yields a usable name — and
/// gives up rather than storing debris.
String? _titleFrom(
    Map<String, String> kv, String summary, String code, String activity) {
  final explicit = _firstOf(kv, _kTitleKeys);
  if (explicit.isNotEmpty) return explicit;

  var s = summary.split('\n').first;
  if (code.isNotEmpty) s = s.replaceAll(code, ' ');
  if (activity.isNotEmpty) {
    s = s.replaceAll(RegExp(RegExp.escape(activity), caseSensitive: false), ' ');
  }
  s = s.replaceAll(RegExp(r'^[\s\-–—,;:/|]+|[\s\-–—,;:/|]+$'), '');
  s = s.replaceAll(RegExp(r'\s+'), ' ').trim();
  if (s.isEmpty || s.toUpperCase() == code.toUpperCase()) return null;
  return s;
}
