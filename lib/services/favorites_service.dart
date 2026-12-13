import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../models/location.dart';

/// Favourites, backed by users/{uid}/favorites.
///
/// The public streams are SINGLE CACHED BROADCAST STREAMS, not a fresh
/// `snapshots()` per read. A getter that built a new stream on every call made
/// every `StreamBuilder` resubscribe on each rebuild, and a resubscribed
/// StreamBuilder has `snapshot.data == null` for a frame — which flipped the
/// bookmark icon from "saved" to "not saved" and back. That was the flicker.
///
/// Because a broadcast stream replays nothing to late listeners, always pair a
/// StreamBuilder with `initialData: FavoritesService.currentIds` (or
/// [currentFavorites]).
class FavoritesService {
  static final _db = FirebaseFirestore.instance;

  static String? get _uid => FirebaseAuth.instance.currentUser?.uid;

  static final _idsCtrl = StreamController<List<String>>.broadcast();
  static final _locsCtrl = StreamController<List<CampusLocation>>.broadcast();

  static StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? _sub;
  static String? _watchedUid;
  static var _ids = const <String>[];
  static var _locs = const <CampusLocation>[];
  static var _loaded = false;

  /// True once the first snapshot has arrived, so screens can tell "still
  /// loading" apart from "genuinely has no favourites".
  static bool get hasLoaded {
    _ensureWatching();
    return _loaded;
  }

  static CollectionReference<Map<String, dynamic>>? get _col {
    final uid = _uid;
    if (uid == null) return null;
    return _db.collection('users').doc(uid).collection('favorites');
  }

  /// (Re)points the single Firestore listener at the current user.
  static void _ensureWatching() {
    final uid = _uid;
    // `_loaded` is part of the guard: at startup _watchedUid is already null,
    // so a signed-out/guest session used to match on the very first call and
    // return before publishing the empty state — leaving hasLoaded false
    // forever and the bookmarks list spinning.
    if (uid == _watchedUid && (_sub != null || (uid == null && _loaded))) {
      return;
    }
    _watchedUid = uid;
    _sub?.cancel();
    _sub = null;
    _ids = const [];
    _locs = const [];
    _loaded = false;
    if (uid == null) {
      // Signed out / guest: publish the empty state so stale data can't linger.
      _loaded = true;
      _idsCtrl.add(_ids);
      _locsCtrl.add(_locs);
      return;
    }
    _sub = _db
        .collection('users')
        .doc(uid)
        .collection('favorites')
        .snapshots()
        .listen((snap) {
      _ids = snap.docs.map((d) => d.id).toList();
      _locs = snap.docs
          .map((d) => CampusLocation.fromMap(d.id, d.data()))
          .toList();
      _loaded = true;
      _idsCtrl.add(_ids);
      _locsCtrl.add(_locs);
    }, onError: (Object _) {
      // Offline or rules denied — keep the last known lists, but stop
      // pretending we're still loading. Without this the very first read
      // failure leaves the UI spinning forever with nothing to explain it.
      _loaded = true;
      _idsCtrl.add(_ids);
      _locsCtrl.add(_locs);
    });
  }

  /// Favorited location IDs (for on/off button state).
  static Stream<List<String>> get favoritedIds {
    _ensureWatching();
    return _idsCtrl.stream;
  }

  /// Full favorited locations, rebuilt from the stored snapshot so favourites
  /// work regardless of source (built-in, custom POI, or OSM place).
  static Stream<List<CampusLocation>> get favorites {
    _ensureWatching();
    return _locsCtrl.stream;
  }

  /// Last known value — use as `initialData` so a fresh listener isn't blank.
  static List<String> get currentIds {
    _ensureWatching();
    return _ids;
  }

  static List<CampusLocation> get currentFavorites {
    _ensureWatching();
    return _locs;
  }

  static bool isSaved(String locationId) => currentIds.contains(locationId);

  // Stores the FULL location so it can be rebuilt without allLocations.
  static Map<String, dynamic> _payload(CampusLocation loc) => {
        ...loc.toMap(),
        'savedAt': FieldValue.serverTimestamp(),
      };

  static Future<void> add(CampusLocation loc) async {
    final col = _col;
    if (col == null) return;
    await col.doc(loc.id).set(_payload(loc));
  }

  static Future<void> remove(String locationId) async {
    final col = _col;
    if (col == null) return;
    await col.doc(locationId).delete();
  }

  /// Returns true when the location ended up saved.
  static Future<bool> toggle(CampusLocation loc) async {
    final col = _col;
    if (col == null) return false;
    final doc = await col.doc(loc.id).get();
    if (doc.exists) {
      await col.doc(loc.id).delete();
      return false;
    }
    await col.doc(loc.id).set(_payload(loc));
    return true;
  }
}
