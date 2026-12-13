import '../models/indoor_graph.dart';
import '../models/location.dart';
import 'campus_data.dart';
import 'indoor_graph_data.dart';
import 'room_short_names.dart';

/// Resolves a timetable's raw room string (e.g. 'Makmal Mikro 1 FSKTM (50)')
/// to a navigable `CampusLocation.id`.
///
/// This lives here rather than in campus_data.dart because it needs the indoor
/// graph, and campus_data has no graph dependency today — adding one would
/// invert the existing data -> graph direction and drag the graph into every
/// search call site.
///
/// It works because the indoor graph already authors BILINGUAL room names
/// alongside the location id:
///
///   name: 'Makmal Mikro 1 (Micro Lab 1)', locationId: 'micro_lab_1'
///   name: 'Dewan Kuliah 1 (Lecture Hall 1)', locationId: 'lecture_hall_1'
///
/// so the Malay string UM prints on a timetable already appears verbatim in
/// our data. Pure Dart (only campus data + graph data), so it is unit-testable
/// without a widget binding.
enum RoomMatchConfidence {
  /// A room alias matched exactly. Safe to auto-assign.
  exact,

  /// Matched via the whitespace-insensitive form or a uniquely-guarded
  /// containment. Safe to auto-assign.
  strong,

  /// Several plausible rooms, or only a fuzzy hit. The user must choose.
  weak,

  /// Nothing plausible.
  none,
}

class RoomMatch {
  /// Only set for [RoomMatchConfidence.exact] / [RoomMatchConfidence.strong].
  final String? locationId;
  final RoomMatchConfidence confidence;

  /// Ranked candidates to pre-fill the manual room picker with.
  final List<String> candidateLocationIds;

  /// The normalized query, useful as the picker's initial search text.
  final String normalized;

  const RoomMatch({
    this.locationId,
    required this.confidence,
    this.candidateLocationIds = const [],
    this.normalized = '',
  });

  bool get needsReview =>
      confidence == RoomMatchConfidence.weak ||
      confidence == RoomMatchConfidence.none;
}

// ── Normalization ─────────────────────────────────────────────────────────

/// Trailing capacity only — '(50)', '(200 pax)'.
///
/// Deliberately NOT the general `\([^)]*\)`: that would eat the English half
/// of every bilingual name ('Makmal Mikro 1 (Micro Lab 1)' -> 'Makmal Mikro 1')
/// and destroy the index this matcher is built on.
final RegExp _kCapacityRe = RegExp(r'\(\s*\d+\s*(?:pax|seats?|orang)?\s*\)');

/// Faculty / campus noise that Syllabus Plus appends to every room.
///
/// MUST be stripped before falling back to [searchLocations]: its Malay-alias
/// table maps 'fsktm' onto 'block a' / 'block b', and results come back in
/// unranked declaration order — so the raw string would return every FCSIT
/// room and a first-wins pick would silently choose the wrong one.
final RegExp _kFacultyRe = RegExp(
    r'\b(fsktm|fcsit|fkom|um|umkl|universiti malaya|university of malaya|'
    r'kuala lumpur|kampus)\b');

String normalizeRoom(String raw) {
  var s = raw.toLowerCase();
  s = s.replaceAll(_kCapacityRe, ' ');
  s = s.replaceAll(_kFacultyRe, ' ');
  s = s.replaceAll(RegExp(r'[^a-z0-9 ]'), ' ');
  return s.replaceAll(RegExp(r'\s+'), ' ').trim();
}

String _compact(String s) => s.replaceAll(' ', '');

/// The trailing room number, used as a hard guard so 'Micro Lab 1' can never
/// be matched by containment against 'Micro Lab 10'.
int? _trailingNum(String s) {
  final m = RegExp(r'(\d+)\s*$').firstMatch(s.trim());
  return m == null ? null : int.tryParse(m.group(1)!);
}

/// Malay <-> English room nouns.
///
/// Needed because our own keyword lists are inconsistent: `micro_lab_1` has
/// both 'makmal mikro 1' and 'micro lab 1', but `ba_seminar_room_1` only has
/// 'seminar room 1' — a timetable printing 'Bilik Seminar 1' would miss.
/// Longest phrases first: 'makmal mikro' must win over 'makmal'.
const Map<String, String> _kMalayNoun = {
  'dewan kuliah': 'lecture hall',
  'bilik kuliah': 'lecture room',
  'bilik seminar': 'seminar room',
  'bilik mesyuarat': 'meeting room',
  'bilik perbincangan': 'discussion room',
  'makmal mikro': 'micro lab',
  'makmal komputer': 'computer lab',
  // Named labs invert word order between the languages, so the generic
  // 'makmal' -> 'lab' rule produces "lab stroustrup" and misses. TimeEdit
  // writes "MAKMAL STROUSTRUP FSKTM"; our data says "Stroustrup Lab 1".
  'makmal stroustrup': 'stroustrup lab',
  'makmal': 'lab',
  'bilik': 'room',
  'pejabat': 'office',
  'dewan': 'hall',
};

/// Both-language forms of a normalized string, original included.
List<String> roomVariants(String normalized) {
  final out = <String>{normalized};
  _kMalayNoun.forEach((my, en) {
    if (normalized.contains(my)) out.add(normalized.replaceAll(my, en));
    if (normalized.contains(en)) out.add(normalized.replaceAll(en, my));
  });
  return out.toList();
}

/// Keywords shared by a dozen locations. Indexing them would collapse every
/// unmatched room onto one arbitrary lab.
const Set<String> _kGenericAlias = {
  'lab',
  'labs',
  'makmal',
  'mikro',
  'kuliah',
  'seminar',
  'room',
  'bilik',
  'hall',
  'dewan',
  'toilet',
  'tandas',
  'wc',
  'office',
  'pejabat',
  'surau',
  'block',
  'blok',
  'lecture',
  'class',
  'kelas',
};

// ── Alias index ───────────────────────────────────────────────────────────

final Map<String, String> _exact = {};
final Map<String, String> _compactIdx = {};
final Set<String> _ambiguous = {};
final Set<String> _navigableIds = {};
bool _indexBuilt = false;

/// 'Makmal Mikro 1 (Micro Lab 1)' ->
///   ['makmal mikro 1 micro lab 1', 'makmal mikro 1', 'micro lab 1']
///
/// Splits on the bracketed second language, keeping both halves plus the
/// whole string with the brackets flattened.
List<String> _splitBilingual(String? name) {
  if (name == null || name.trim().isEmpty) return const [];
  final out = <String>{name};
  final m = RegExp(r'^(.*?)\s*\(([^)]+)\)\s*$').firstMatch(name.trim());
  if (m != null) {
    final outer = m.group(1)!.trim();
    final inner = m.group(2)!.trim();
    // Skip a capacity-only bracket — nothing to add, and 'micro lab (50)'
    // would otherwise index '50' as an alias.
    if (int.tryParse(inner) == null) {
      if (outer.isNotEmpty) out.add(outer);
      out.add(inner);
    }
  }
  return out.toList();
}

void _addAlias(String alias, String locationId) {
  for (final v in roomVariants(normalizeRoom(alias))) {
    if (v.length < 2 || _kGenericAlias.contains(v)) continue;
    if (_ambiguous.contains(v)) continue;
    final prev = _exact[v];
    if (prev != null && prev != locationId) {
      // Claimed by two different rooms — unusable either way.
      _ambiguous.add(v);
      _exact.remove(v);
      _compactIdx.remove(_compact(v));
      continue;
    }
    _exact[v] = locationId;
    // Don't let a compact collision silently overwrite an earlier room.
    final c = _compact(v);
    final prevC = _compactIdx[c];
    if (prevC != null && prevC != locationId) {
      _compactIdx.remove(c);
    } else {
      _compactIdx[c] = locationId;
    }
  }
}

void _ensureIndex() {
  if (_indexBuilt) return;
  _indexBuilt = true;

  // Short codes are only usable when unique — kRoomShortNames repeats
  // 'STAFF', 'SURAU', 'WC(F)', 'STOR', 'DR' across several nodes.
  final shortCounts = <String, int>{};
  for (final v in kRoomShortNames.values) {
    if (v.isEmpty) continue;
    shortCounts[v] = (shortCounts[v] ?? 0) + 1;
  }

  // 1. Indoor graph nodes that are real navigation destinations.
  for (final g in indoorGraphs.values) {
    for (final n in g.nodes.values) {
      final id = n.locationId;
      // Nodes without a locationId (the many decorative `name: 'Lecture Room'`
      // entries) can't be handed to /navigate — never index them.
      if (id == null) continue;
      if (n.type != NodeType.room && n.type != NodeType.entrance) continue;
      _navigableIds.add(id);
      for (final a in _splitBilingual(n.name)) {
        _addAlias(a, id);
      }
      if (n.roomName != null) _addAlias(n.roomName!, id);
      final short = kRoomShortNames[n.id];
      if (short != null && short.isNotEmpty && shortCounts[short] == 1) {
        _addAlias(short, id);
      }
    }
  }

  // 2. Indoor locations from the POI catalogue (names + curated keywords).
  for (final l in allLocations) {
    if (!l.isIndoor && !_navigableIds.contains(l.id)) continue;
    for (final a in _splitBilingual(l.name)) {
      _addAlias(a, l.id);
    }
    for (final k in l.keywords) {
      _addAlias(k, l.id);
    }
  }
}

/// Test seam — the index is a lazily built global.
void resetRoomMatcherIndexForTest() {
  _exact.clear();
  _compactIdx.clear();
  _ambiguous.clear();
  _navigableIds.clear();
  _indexBuilt = false;
}

// ── Matching ──────────────────────────────────────────────────────────────

/// Resolves [rawRoom] to a location id.
///
/// Only [RoomMatchConfidence.exact] and [RoomMatchConfidence.strong] carry a
/// non-null `locationId`; anything less returns candidates for the picker
/// instead of guessing, because a silently wrong room is worse than no room.
RoomMatch matchRoom(String rawRoom, {List<CampusLocation> extra = const []}) {
  _ensureIndex();
  final n = normalizeRoom(rawRoom);
  if (n.isEmpty) {
    return const RoomMatch(confidence: RoomMatchConfidence.none);
  }
  if (_kGenericAlias.contains(n)) {
    // Just 'lab' or 'fsktm' with everything stripped — not a room.
    return RoomMatch(confidence: RoomMatchConfidence.none, normalized: n);
  }

  final num = _trailingNum(n);

  // 1. Exact alias, in either language.
  for (final v in roomVariants(n)) {
    final id = _exact[v];
    if (id != null) {
      return RoomMatch(
        locationId: id,
        confidence: RoomMatchConfidence.exact,
        candidateLocationIds: [id],
        normalized: n,
      );
    }
  }

  // 2. Whitespace-insensitive: 'DK 2' -> 'dk2', 'ML 3' -> 'ml3'.
  for (final v in roomVariants(n)) {
    final id = _compactIdx[_compact(v)];
    if (id != null) {
      return RoomMatch(
        locationId: id,
        confidence: RoomMatchConfidence.strong,
        candidateLocationIds: [id],
        normalized: n,
      );
    }
  }

  // 3. Containment, guarded by an equal trailing number so 'micro lab 1'
  //    cannot be swallowed by 'micro lab 10'.
  final hits = <String>{};
  for (final v in roomVariants(n)) {
    for (final e in _exact.entries) {
      if (_trailingNum(e.key) != num) continue;
      if (e.key.contains(v) || v.contains(e.key)) hits.add(e.value);
    }
  }
  if (hits.length == 1) {
    return RoomMatch(
      locationId: hits.first,
      confidence: RoomMatchConfidence.strong,
      candidateLocationIds: hits.toList(),
      normalized: n,
    );
  }
  if (hits.length > 1) {
    return RoomMatch(
      confidence: RoomMatchConfidence.weak,
      candidateLocationIds: hits.toList(),
      normalized: n,
    );
  }

  // 4. Fuzzy fallback. Faculty tokens are already stripped by normalizeRoom —
  //    see the note on _kFacultyRe for why that is not optional here.
  //
  //    Searched across BOTH languages: a timetable saying "Makmal Stroustrup"
  //    finds nothing against data that says "Stroustrup Lab", and stage 3
  //    can't rescue it because the query has no trailing number while every
  //    candidate does. Extra variants can only ADD candidates, so this never
  //    turns an ambiguous room into a silently auto-assigned one.
  final seen = <String>{};
  final ranked = <CampusLocation>[];
  for (final v in roomVariants(n)) {
    for (final l in searchLocations(v, extra: extra)) {
      if (!l.isIndoor && !_navigableIds.contains(l.id)) continue;
      if (num != null && !_locationHasNumber(l, num)) continue;
      if (!seen.add(l.id)) continue;
      ranked.add(l);
      if (ranked.length >= 5) break;
    }
    if (ranked.length >= 5) break;
  }
  if (ranked.length == 1) {
    return RoomMatch(
      locationId: ranked.first.id,
      confidence: RoomMatchConfidence.strong,
      candidateLocationIds: [ranked.first.id],
      normalized: n,
    );
  }
  return RoomMatch(
    confidence: ranked.isEmpty
        ? RoomMatchConfidence.none
        : RoomMatchConfidence.weak,
    candidateLocationIds: ranked.map((l) => l.id).toList(),
    normalized: n,
  );
}

bool _locationHasNumber(CampusLocation l, int num) {
  if (_trailingNum(normalizeRoom(l.name)) == num) return true;
  for (final k in l.keywords) {
    final norm = normalizeRoom(k);
    if (_trailingNum(norm) == num) return true;
  }
  // 'Makmal Mikro 1 (Micro Lab 1)' — the number sits mid-string.
  return RegExp(r'\b' + num.toString() + r'\b').hasMatch(normalizeRoom(l.name));
}

/// Convenience for the UI: the location behind a stored `roomLocationId`.
CampusLocation? locationForId(String? id, {List<CampusLocation> extra = const []}) {
  if (id == null) return null;
  for (final l in extra) {
    if (l.id == id) return l;
  }
  for (final l in allLocations) {
    if (l.id == id) return l;
  }
  return null;
}
