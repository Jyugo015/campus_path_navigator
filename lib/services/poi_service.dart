import 'package:cloud_firestore/cloud_firestore.dart';

import '../models/location.dart';

class PoiService {
  static final _db = FirebaseFirestore.instance;
  static CollectionReference<Map<String, dynamic>> get _col =>
      _db.collection('pois');

  // Stream of all user-added POIs from Firestore.
  static Stream<List<CampusLocation>> get stream => _col
      .orderBy('name')
      .snapshots()
      .map((snap) => snap.docs
          .map((d) => CampusLocation.fromMap(d.id, d.data()))
          .toList());

  // Save / overwrite a location in Firestore (same id = update).
  static Future<void> add(CampusLocation loc) =>
      _col.doc(loc.id).set(loc.toMap());

  // Delete a location from Firestore.
  static Future<void> delete(String id) => _col.doc(id).delete();

  // Built-in POIs renamed in campus_data.dart AFTER they were already synced
  // to Firestore. importBuiltIns skips ids that exist, and Firestore docs
  // override the built-in list, so without this the old name is what users
  // keep seeing. Keyed by doc id -> the stale name to replace.
  static const _renamedBuiltIns = <String, String>{
    'fcsit_main': 'FCSIT Main Entrance',
    'micro_lab_1': 'Micro Lab 1',
    'lecture_hall_1': 'Lecture Hall 1',
    'ba_surau_l1': 'Surau, Block A Level 1',
    'ba_surau_l2': 'Surau, Block A Level 2',
  };

  /// Re-points already-synced built-in docs at their current local definition.
  /// Only touches a doc whose name is still the exact stale string, so a POI
  /// the user renamed by hand in Manage Locations is left alone. No-op once
  /// migrated. Returns how many docs were updated.
  static Future<int> syncRenamedBuiltIns(List<CampusLocation> builtIns) async {
    final byId = {for (final l in builtIns) l.id: l};
    var updated = 0;
    for (final entry in _renamedBuiltIns.entries) {
      final local = byId[entry.key];
      if (local == null || local.name == entry.value) continue;
      final doc = _col.doc(entry.key);
      final snap = await doc.get();
      if (!snap.exists || snap.data()?['name'] != entry.value) continue;
      await doc.update({
        'name': local.name,
        'description': local.description,
        'keywords': local.keywords,
      });
      updated++;
    }
    return updated;
  }

  /// Full built-in sync: create the missing docs, then refresh any that were
  /// renamed locally after an earlier sync. Returns (created, renamed).
  ///
  /// Writes to Firestore, so this only works once a user is SIGNED IN —
  /// security rules reject anonymous writes, and a cold-start call silently
  /// did nothing. Call it from an auth-state listener, not from main().
  static Future<(int, int)> syncBuiltIns(List<CampusLocation> builtIns) async {
    final created = await importBuiltIns(builtIns);
    final renamed = await syncRenamedBuiltIns(builtIns);
    final kk10 = _col.doc('kk10');
    await _db.runTransaction((transaction) async {
      final snapshot = await transaction.get(kk10);
      final data = snapshot.data();
      if (data?['latitude'] == 3.1296020 && data?['longitude'] == 101.6504024) {
        transaction.update(kk10, {
          'latitude': 3.1311840, 'longitude': 101.6505740,
          'category': 'accommodation',
          'sourceUrl': 'https://www.openstreetmap.org/way/1031055118',
        });
      }
    });
    return (created, renamed);
  }

  // Bulk-import built-in locations into Firestore so they become editable.
  // Skips ids that already exist as custom docs.
  static Future<int> importBuiltIns(List<CampusLocation> builtIns) async {
    final existing = await _col.get();
    final existingIds = existing.docs.map((d) => d.id).toSet();
    final batch = _db.batch();
    var count = 0;
    for (final loc in builtIns) {
      if (existingIds.contains(loc.id)) continue;
      batch.set(_col.doc(loc.id), loc.toMap());
      count++;
    }
    if (count > 0) await batch.commit();
    return count;
  }
}
