/// A recurring weekly class slot.
///
/// Pure Dart on purpose — no Flutter, no cloud_firestore imports — so the
/// parser and the matcher that produce these can be unit-tested without a
/// widget binding. Serialization mirrors [CampusLocation]: `toMap()` /
/// `fromMap(id, map)`, with the document id kept outside the map.
///
/// Times are stored as minutes-from-midnight ints rather than `TimeOfDay`
/// (a Flutter type) or formatted strings: sortable, comparable, and
/// formattable without the `intl` package.
class TimetableEntry {
  final String id;

  /// Course code, e.g. 'WIG3004'. May be empty if the paste omitted it.
  final String code;

  /// Friendly name the user can type in; the code is used when this is null.
  final String? title;

  /// 'LECTURE', 'TUTORIAL', 'LAB', ... — free text, upper-cased.
  final String activity;

  final String? semester;

  /// DateTime.monday (1) .. DateTime.sunday (7).
  final int weekday;

  /// Minutes from midnight.
  final int startMin;
  final int endMin;

  /// The room label shown on the card, verbatim.
  ///
  /// Starts as whatever the timetable said — 'MAKMAL MIKRO 6 FSKTM' — and an
  /// automatic match never touches it, so a wrong guess stays visible and
  /// correctable. Choosing a room by hand DOES replace it with that location's
  /// name, because a deliberate choice the card ignored would look broken.
  final String roomRaw;

  /// Resolved CampusLocation.id, or null when the room couldn't be matched
  /// (or the match was too weak to trust). Null means "no Navigate button".
  final String? roomLocationId;

  /// ISO yyyy-MM-dd bounds of the imported occurrences.
  final String? firstDate;
  final String? lastDate;

  /// The actual occurrence dates (ISO yyyy-MM-dd), capped at [kMaxDates].
  ///
  /// Worth storing: mid-semester breaks and public holidays are simply absent
  /// from a Syllabus Plus paste, so a "this week" view without this list shows
  /// phantom classes on weeks that were cancelled.
  final List<String> dates;

  /// True when [dates] hit the cap and was dropped — consumers must fall back
  /// to the [firstDate]..[lastDate] span.
  final bool datesTruncated;

  /// How many source blocks collapsed into this entry. `1` means a one-off
  /// (a makeup class), not a weekly slot.
  final int occurrences;

  /// Set by the importer when something about this entry deserves a look:
  /// the room changed mid-semester, the room couldn't be matched, the code
  /// was missing, or occurrences == 1.
  final bool needsReview;

  /// Marked by the user: this class has no place to walk to.
  ///
  /// Set by hand rather than sniffed from the timetable, because there is no
  /// reliable marker — TimeEdit may leave the room blank, or write anything
  /// from 'ONLINE' to the name of whichever platform the lecturer chose. A
  /// wrong guess here is expensive: it either nags forever for a room that
  /// doesn't exist, or hides the Navigate button on a class that has a room.
  final bool isOnline;

  static const int kMaxDates = 60;

  const TimetableEntry({
    required this.id,
    required this.code,
    this.title,
    required this.activity,
    this.semester,
    required this.weekday,
    required this.startMin,
    required this.endMin,
    required this.roomRaw,
    this.roomLocationId,
    this.firstDate,
    this.lastDate,
    this.dates = const [],
    this.datesTruncated = false,
    this.occurrences = 1,
    this.needsReview = false,
    this.isOnline = false,
  });

  /// What to show as the card headline.
  String get displayTitle {
    final t = title?.trim();
    if (t != null && t.isNotEmpty) return t;
    return code.isNotEmpty ? code : 'Class';
  }

  /// 'WIG3004 · LECTURE' — the subtitle, skipping empty parts.
  String get subtitle {
    final parts = <String>[];
    if (code.isNotEmpty && code != displayTitle) parts.add(code);
    if (activity.isNotEmpty) parts.add(_titleCase(activity));
    return parts.join('  ·  ');
  }

  String get startLabel => formatMinutes(startMin);
  String get endLabel => formatMinutes(endMin);
  String get timeLabel => '$startLabel – $endLabel';

  /// True when [now]'s clock time falls inside this slot (weekday ignored).
  bool coversTime(DateTime now) {
    final m = now.hour * 60 + now.minute;
    return m >= startMin && m < endMin;
  }

  /// Whether this slot actually occurs on [day].
  ///
  /// Uses the explicit [dates] list when it survived import (so cancelled and
  /// break weeks are respected), otherwise the first..last span, otherwise
  /// falls back to the weekday alone for hand-entered classes.
  bool occursOn(DateTime day) {
    if (day.weekday != weekday) return false;
    final iso = isoDate(day);
    if (dates.isNotEmpty && !datesTruncated) return dates.contains(iso);
    if (firstDate != null && iso.compareTo(firstDate!) < 0) return false;
    if (lastDate != null && iso.compareTo(lastDate!) > 0) return false;
    return true;
  }

  // ── Serialization ──────────────────────────────────────────────────────

  Map<String, dynamic> toMap() => {
        'code': code,
        'title': title,
        'activity': activity,
        'semester': semester,
        'weekday': weekday,
        'startMin': startMin,
        'endMin': endMin,
        'roomRaw': roomRaw,
        'roomLocationId': roomLocationId,
        'firstDate': firstDate,
        'lastDate': lastDate,
        'dates': dates,
        'datesTruncated': datesTruncated,
        'occurrences': occurrences,
        'needsReview': needsReview,
        'isOnline': isOnline,
      };

  factory TimetableEntry.fromMap(String id, Map<String, dynamic> map) =>
      TimetableEntry(
        id: id,
        code: map['code'] as String? ?? '',
        title: map['title'] as String?,
        activity: map['activity'] as String? ?? '',
        semester: map['semester'] as String?,
        weekday: ((map['weekday'] as num?)?.toInt() ?? 1).clamp(1, 7),
        startMin: (map['startMin'] as num?)?.toInt() ?? 0,
        endMin: (map['endMin'] as num?)?.toInt() ?? 0,
        roomRaw: map['roomRaw'] as String? ?? '',
        roomLocationId: map['roomLocationId'] as String?,
        firstDate: map['firstDate'] as String?,
        lastDate: map['lastDate'] as String?,
        dates:
            (map['dates'] as List?)?.map((e) => e.toString()).toList() ?? const [],
        datesTruncated: map['datesTruncated'] as bool? ?? false,
        occurrences: (map['occurrences'] as num?)?.toInt() ?? 1,
        needsReview: map['needsReview'] as bool? ?? false,
        isOnline: map['isOnline'] as bool? ?? false,
      );

  TimetableEntry copyWith({
    String? id,
    String? code,
    String? title,
    String? activity,
    String? semester,
    int? weekday,
    int? startMin,
    int? endMin,
    String? roomRaw,
    String? roomLocationId,
    bool clearRoomLocationId = false,
    bool? needsReview,
    bool? isOnline,
  }) =>
      TimetableEntry(
        id: id ?? this.id,
        code: code ?? this.code,
        title: title ?? this.title,
        activity: activity ?? this.activity,
        semester: semester ?? this.semester,
        weekday: weekday ?? this.weekday,
        startMin: startMin ?? this.startMin,
        endMin: endMin ?? this.endMin,
        roomRaw: roomRaw ?? this.roomRaw,
        roomLocationId: clearRoomLocationId
            ? null
            : (roomLocationId ?? this.roomLocationId),
        firstDate: firstDate,
        lastDate: lastDate,
        dates: dates,
        datesTruncated: datesTruncated,
        occurrences: occurrences,
        needsReview: needsReview ?? this.needsReview,
        isOnline: isOnline ?? this.isOnline,
      );
}

// ── Shared helpers ────────────────────────────────────────────────────────

/// 'HH:mm' from minutes-from-midnight. Avoids a dependency on `intl`.
String formatMinutes(int minutes) {
  final m = minutes.clamp(0, 24 * 60);
  return '${(m ~/ 60).toString().padLeft(2, '0')}:'
      '${(m % 60).toString().padLeft(2, '0')}';
}

/// ISO yyyy-MM-dd. Same reason as [formatMinutes] — no `intl`.
String isoDate(DateTime d) => '${d.year.toString().padLeft(4, '0')}-'
    '${d.month.toString().padLeft(2, '0')}-'
    '${d.day.toString().padLeft(2, '0')}';

const List<String> kWeekdayShort = [
  'Mon',
  'Tue',
  'Wed',
  'Thu',
  'Fri',
  'Sat',
  'Sun'
];

const List<String> kWeekdayLong = [
  'Monday',
  'Tuesday',
  'Wednesday',
  'Thursday',
  'Friday',
  'Saturday',
  'Sunday'
];

/// [weekday] is DateTime.monday..DateTime.sunday.
String weekdayShort(int weekday) => kWeekdayShort[(weekday - 1).clamp(0, 6)];
String weekdayLong(int weekday) => kWeekdayLong[(weekday - 1).clamp(0, 6)];

String _titleCase(String s) => s
    .toLowerCase()
    .split(RegExp(r'\s+'))
    .where((w) => w.isNotEmpty)
    .map((w) => w[0].toUpperCase() + w.substring(1))
    .join(' ');
