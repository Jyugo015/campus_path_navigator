import '../models/indoor_graph.dart';

/// Short codes shown inside room boxes on the indoor maps.
///
/// EDIT THIS FILE to change what a room is called on the map. The full name
/// (`IndoorNode.name`, in indoor_graph_data.dart) is what still shows in
/// search, the route panel, and the magnified map view — this map only
/// controls the tiny label painted inside the room.
///
/// Key = node id. An empty string ('') hides the label entirely.
/// Anything not listed here is abbreviated automatically by [shortRoomLabel]
/// ("Lecture Room" -> LR, "Micro Lab 3" -> ML3).
const Map<String, String> kRoomShortNames = {
  // ── Block A ──────────────────────────────────────────────────────────
  'ba_g_office': 'OFFICE',
  'ba_g_bk1': 'BK1',
  'ba_g_cubes': 'CUBES',
  'ba_g_toilet': 'WC(F)',
  'ba_0_n1': 'WC(M)',
  'ba_0_n2': 'WC(OKU)',
  'ba_0_n15': 'DEAN2',
  'ba_1_ccna': 'CCNA',
  'ba_1_pekom': 'PEKOM',
  'ba_1_mlab1': 'MM1',
  'ba_1_mlab2': 'MM2',
  'ba_1_postgrad_lab': 'PG LAB',
  'ba_1_discussion': 'DR',
  'ba_1_staff_lounge': 'STAFF',
  'ba_1_postgrad_lounge': 'PG LNG',
  'ba_1_server': 'SERVER',
  'ba_1_ctlab': 'CT LAB',
  'ba_1_technical': 'TECH',
  'ba_1_surau': 'SURAU',
  'ba_1_n1': 'WC(F)',
  'ba_2_faculty_mtg': 'FMR',
  'ba_2_staff_room': 'STAFF',
  'ba_2_robotic': 'ROBOT',
  'ba_2_sem1': 'SR1',
  'ba_2_sem2': 'SR2',
  'ba_2_bk2': 'BK2',
  'ba_2_toilet_m': 'WC(M)',
  'ba_2_surau': 'SURAU',
  'ba_2_n46': 'STOR',

  // ── Block B ──────────────────────────────────────────────────────────
  'bb_g_dk1': 'DK1',
  'bb_g_dk2': 'DK2',
  'bb_g_mlab3': 'MM3',
  'bb_g_mlab4': 'MM4',
  'bb_g_mlab5': 'MM5',
  'bb_g_mlab6': 'MM6',
  'bb_0_n20': 'WC(M)',
  'bb_0_n21': 'WC(F)',
  'bb_0_n22': 'WC(OKU)',
  'bb_0_n24': 'STOR',
  'bb_0_n25': 'SV LAB',
  'bb_0_n26': 'TR5',
  'bb_0_n27': 'TR4',
  'bb_0_n28': 'TR3',
  'bb_0_n29': 'TR2',
  'bb_0_n30': 'TR1',
  'bb_0_n33': 'CLEANER',
  'bb_0_n37': 'PABX',
  'bb_0_n38': 'DR',
  'bb_0_n39': 'SWITCH',
  'bb_0_n40': 'STOR',
  'bb_0_n41': 'SERVER',
  'bb_0_n42': 'TECH',
  'bb_0_n43': 'SETOR',
  'bb_1_sem3': 'SR3',
  'bb_1_student_center': 'SC',
  'bb_1_mlab7': 'MM7',
  'bb_1_mlab8': 'MM8',
  'bb_1_n9': 'WC(M)',
  'bb_1_n10': 'WC(F)',
  'bb_1_n18': 'PANTRY',
  'bb_1_n19': 'DR3',
  'bb_1_n20': 'DR1',
  'bb_1_n21': 'VLSI',
  'bb_1_n22': 'CSN LAB',
  'bb_1_n25': 'VPS',
  'bb_1_n45': 'STOR',
  // Decorative wall polygons — never label these.
  'bb_1_n43': '',
  'bb_1_n44': '',
  'bb_2_stroustrup1': 'STR1',
  'bb_2_stroustrup2': 'STR2',
  'bb_2_n14': 'WC(M)',
  'bb_2_n15': 'WC(F)',
  'bb_2_n19': 'MSB',
  'bb_2_n32': 'MSB',
};

/// The label painted inside [node]'s room box: the [kRoomShortNames] override
/// when one exists, otherwise an automatic abbreviation of the full name.
String shortRoomLabel(IndoorNode node) {
  final override = kRoomShortNames[node.id];
  if (override != null) return override;
  return autoShortLabel(node.name ?? node.roomName ?? '');
}

/// Initials + trailing number: "Lecture Room" -> LR, "Micro Lab 3" -> ML3.
/// Parenthesised parts and anything after a comma are dropped; a single short
/// word is kept whole ("Cubes" -> CUBES).
String autoShortLabel(String name) {
  var s = name.replaceAll(RegExp(r'\([^)]*\)'), ' ');
  final comma = s.indexOf(',');
  if (comma >= 0) s = s.substring(0, comma);
  final words =
      s.split(RegExp(r'[\s/&-]+')).where((w) => w.isNotEmpty).toList();
  if (words.isEmpty) return '';
  if (words.length == 1 && words.first.length <= 7) {
    return words.first.toUpperCase();
  }
  final initials = StringBuffer();
  var trailing = '';
  for (final w in words) {
    if (RegExp(r'^\d+$').hasMatch(w)) {
      trailing = w;
      continue;
    }
    final c = w[0];
    if (RegExp(r'[A-Za-z]').hasMatch(c)) initials.write(c.toUpperCase());
  }
  return '$initials$trailing';
}
