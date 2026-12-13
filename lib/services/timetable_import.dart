import 'dart:convert';
import 'dart:typed_data';

import 'ics_parser.dart';
import 'timetable_parser.dart';

/// Re-exported so a screen only needs this one import to both parse an upload
/// and name the `ParseIssue`s it gets back.
export 'timetable_common.dart';

/// Turns an uploaded file into [TimetableParseResult], whichever way the
/// student exported it.
///
/// TimeEdit offers iCal and Text (among others) and there is nothing in the
/// download to say which one they picked — the extension may be wrong or
/// missing, and Android content providers often report no MIME type at all.
/// So the format is decided by looking at the bytes, and the text parser stays
/// wired up: a "Text" download costs nothing to support and is the fallback if
/// the iCal path ever misbehaves.

enum TimetableFormat { text, ics }

TimetableFormat detectTimetableFormat(String raw) =>
    looksLikeIcs(raw) ? TimetableFormat.ics : TimetableFormat.text;

/// Single entry point for an uploaded timetable. Never throws.
TimetableParseResult parseTimetableAuto(String raw) =>
    switch (detectTimetableFormat(raw)) {
      TimetableFormat.ics => parseIcs(raw),
      TimetableFormat.text => parseTimetable(raw),
    };

/// A semester of iCal is tens of KB; anything this large isn't a timetable and
/// shouldn't be decoded into memory to find that out.
const int kMaxImportBytes = 4 * 1024 * 1024;

/// Decodes an uploaded file as text, or returns null after pushing a fatal
/// [ParseIssue] onto [into] explaining why not.
///
/// UTF-8 with `allowMalformed`, because a stray byte in one room name
/// shouldn't cost the student their whole timetable. UTF-16 is detected and
/// refused rather than decoded as UTF-8, which would produce mojibake that
/// looks like a parser bug.
String? decodeTimetableBytes(Uint8List bytes, List<ParseIssue> into) {
  if (bytes.isEmpty) {
    into.add(const ParseIssue(ParseSeverity.fatal, 'That file is empty.'));
    return null;
  }
  if (bytes.length > kMaxImportBytes) {
    into.add(const ParseIssue(ParseSeverity.fatal,
        "That file is too big to be a timetable (over 4 MB)."));
    return null;
  }
  if (bytes.length >= 2 &&
      ((bytes[0] == 0xFF && bytes[1] == 0xFE) ||
          (bytes[0] == 0xFE && bytes[1] == 0xFF))) {
    into.add(const ParseIssue(
      ParseSeverity.fatal,
      "That file isn't saved as UTF-8 text. Re-download it from TimeEdit, or "
      'open it and save a copy as UTF-8.',
    ));
    return null;
  }

  try {
    // `utf8.decode` keeps a leading BOM as ﻿; both parsers strip it.
    return utf8.decode(bytes, allowMalformed: true);
  } catch (e) {
    into.add(ParseIssue(
        ParseSeverity.fatal, "Couldn't read that file as text ($e)."));
    return null;
  }
}
