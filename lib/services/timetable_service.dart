import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';

import '../models/timetable_entry.dart';
import 'auth_service.dart';

/// The user's class timetable, backed by users/{uid}/timetable.
///
/// Deliberately the same shape as [FavoritesService]: a SINGLE CACHED
/// BROADCAST STREAM, not a fresh `snapshots()` per getter. A getter that built
/// a new stream on every call made every StreamBuilder resubscribe on each
/// rebuild, and a resubscribed StreamBuilder has `snapshot.data == null` for a
/// frame — that was the bookmark flicker. Don't reintroduce it here.
///
/// Because a broadcast stream replays nothing to late listeners, always pair a
/// StreamBuilder with `initialData: TimetableService.currentEntries`.
class TimetableService {
  static final _db = FirebaseFirestore.instance;

  static String? get _uid =>
      AuthService.isStaff ? null : AuthService.currentUser?.uid;

  static final _ctrl = StreamController<List<TimetableEntry>>.broadcast();

  static StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? _sub;
  static String? _watchedUid;
  static var _entries = const <TimetableEntry>[];
  static var _loaded = false;

  static CollectionReference<Map<String, dynamic>>? get _col {
    final uid = _uid;
    if (uid == null) return null;
    return _db.collection('users').doc(uid).collection('timetable');
  }

  /// True once the first snapshot has arrived, so screens can tell "still
  /// loading" apart from "genuinely has no classes".
  static bool get hasLoaded {
    _ensureWatching();
    return _loaded;
  }

  static void _ensureWatching() {
    final uid = _uid;
    // `_loaded` is part of the guard: at startup _watchedUid is already null,
    // so a signed-out/guest session used to match on the very first call and
    // return before publishing the empty state — leaving hasLoaded false
    // forever and the Today's Classes card spinning.
    if (uid == _watchedUid && (_sub != null || (uid == null && _loaded))) {
      return;
    }
    _watchedUid = uid;
    _sub?.cancel();
    _sub = null;
    _entries = const [];
    _loaded = false;
    if (uid == null) {
      // Signed out / guest: publish the empty state so stale data can't linger.
      _loaded = true;
      _ctrl.add(_entries);
      return;
    }
    _sub = _db
        .collection('users')
        .doc(uid)
        .collection('timetable')
        .snapshots()
        .listen((snap) {
      final list = snap.docs
          .map((d) => TimetableEntry.fromMap(d.id, d.data()))
          .toList()
        ..sort(_byDayThenTime);
      _entries = list;
      _loaded = true;
      _ctrl.add(_entries);
    }, onError: (Object _) {
      // Offline or rules denied — keep the last known entries, but stop
      // pretending we're still loading. Without this the very first read
      // failure leaves the UI spinning forever with nothing to explain it.
      _loaded = true;
      _ctrl.add(_entries);
    });
  }

  static int _byDayThenTime(TimetableEntry a, TimetableEntry b) {
    final w = a.weekday.compareTo(b.weekday);
    if (w != 0) return w;
    final t = a.startMin.compareTo(b.startMin);
    if (t != 0) return t;
    return a.code.compareTo(b.code);
  }

  /// All classes, sorted by weekday then start time.
  static Stream<List<TimetableEntry>> get entries {
    _ensureWatching();
    return _ctrl.stream;
  }

  /// Last known value — use as `initialData` so a fresh listener isn't blank.
  static List<TimetableEntry> get currentEntries {
    _ensureWatching();
    return _entries;
  }

  static List<TimetableEntry> forWeekday(int weekday) =>
      currentEntries.where((e) => e.weekday == weekday).toList();

  /// Classes that actually happen on [day] — honours the imported occurrence
  /// dates, so semester-break and holiday weeks stay empty.
  static List<TimetableEntry> forDay(DateTime day) =>
      currentEntries.where((e) => e.occursOn(day)).toList();

  // ── Writes ──────────────────────────────────────────────────────────────

  static Future<void> add(TimetableEntry entry) async {
    final col = _col;
    if (col == null) return;
    await col.doc(entry.id).set(entry.toMap());
  }

  static Future<void> update(TimetableEntry entry) => add(entry);

  static Future<void> remove(String entryId) async {
    final col = _col;
    if (col == null) return;
    await col.doc(entryId).delete();
  }

  /// Batched write for an import. Firestore caps a batch at 500 operations.
  static Future<void> addAll(List<TimetableEntry> list) async {
    final col = _col;
    if (col == null || list.isEmpty) return;
    for (var i = 0; i < list.length; i += 400) {
      final chunk = list.skip(i).take(400);
      final batch = _db.batch();
      for (final e in chunk) {
        batch.set(col.doc(e.id), e.toMap());
      }
      await batch.commit();
    }
  }

  static Future<void> clearAll() async {
    final col = _col;
    if (col == null) return;
    final snap = await col.get();
    for (var i = 0; i < snap.docs.length; i += 400) {
      final batch = _db.batch();
      for (final d in snap.docs.skip(i).take(400)) {
        batch.delete(d.reference);
      }
      await batch.commit();
    }
  }
}
