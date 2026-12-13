import 'dart:math';

import '../models/location.dart';
import 'expanded_campus_data.dart';

// ─────────────────────────────────────────────────────────────────────────────
// ALL CAMPUS LOCATIONS
// Coordinates sourced from OpenStreetMap (Nominatim) for University of Malaya.
// distanceMeters / walkMinutes are 0 — LocationService computes them live from
// the user's real GPS position.
//
// FCSIT indoor POIs are clustered around the real FCSIT building footprint
// (3.12842, 101.65034) with small offsets, since OSM has no per-room data.
// ─────────────────────────────────────────────────────────────────────────────
const List<CampusLocation> allLocations = [
  ...expandedCampusLocations,

  CampusLocation(
    id: 'seven_eleven_um',
    name: '7-Eleven UM',
    description: 'CAFé by 7-Eleven at Universiti Malaya. '
        'A campus stop for snacks, coffee and everyday essentials.',
    category: LocationCategory.cafeterias,
    building: 'Main Campus',
    floorLabel: 'Ground Level',
    floor: 0,
    distanceMeters: 0,
    walkMinutes: 0,
    isIndoor: false,
    isAccessible: false,
    accessibilityVerified: false,
    // Store pin supplied by the user via Google Maps.
    latitude: 3.122158,
    longitude: 101.655419,
    sourceUrl: 'https://maps.app.goo.gl/yv7MqzRR1EGDvjh59',
    // Photo credited to Universiti Malaya by The Vocket's opening coverage.
    imageUrl: 'https://assets.thevocket.com/sites/1/2026/10/'
        'vocket-7-eleven-dalam-universiti-malaya-header-1280x640.jpg',
    keywords: [
      '7-eleven', '7 eleven', '7-11', '711', 'seven eleven',
      'cafe', '7cafe', 'convenience store', 'snacks', 'coffee',
    ],
  ),

  CampusLocation(
    id: 'zus_coffee_um',
    name: 'ZUS Coffee - Universiti Malaya',
    description: 'Coffee and pastries at the ground-floor locker room of '
        'Bangunan Perpustakaan Utama, Universiti Malaya.',
    category: LocationCategory.cafeterias,
    building: 'Perpustakaan Utama UM',
    floorLabel: 'Ground Floor - Locker Room',
    floor: 0,
    distanceMeters: 0,
    walkMinutes: 0,
    isIndoor: false,
    isAccessible: false,
    accessibilityVerified: false,
    latitude: 3.1204906,
    longitude: 101.6544121,
    sourceUrl: 'https://zuscoffee.com/2023/06/20/zus-coffee-university-of-malaya/',
    keywords: ['zus', 'zus coffee', 'coffee', 'cafe', 'kopi', 'zus um'],
  ),

  // ── FCSIT / FSKTM ──────────────────────────────────────────────────────────

  CampusLocation(
    id: 'fcsit_main',
    name: 'Faculty of Computer Science and Information Technology',
    description: 'Fakulti Sains Komputer dan Teknologi Maklumat (FSKTM).',
    category: LocationCategory.buildings,
    building: 'FCSIT',
    floorLabel: 'Ground Level',
    floor: 0,
    distanceMeters: 0,
    walkMinutes: 0,
    isIndoor: false,
    isAccessible: true,
    latitude: 3.128105256194402,
    longitude: 101.65057587014326,
    keywords: ['fcsit', 'fsktm', 'faculty of computer science', 'computer science', 'information technology'],
  ),

  CampusLocation(
    id: 'block_a',
    name: 'Block A, FCSIT',
    description: 'Research cluster & faculty hub — administrative offices.',
    category: LocationCategory.buildings,
    building: 'Block A',
    floorLabel: 'Level 1 – 4',
    floor: 1,
    distanceMeters: 0,
    walkMinutes: 0,
    isIndoor: false,
    isAccessible: true,
    latitude: 3.128025,
    longitude: 101.650591,
  ),

  CampusLocation(
    id: 'block_b',
    name: 'Block B, FCSIT',
    description: 'Undergraduate labs and lecture rooms.',
    category: LocationCategory.buildings,
    building: 'Block B',
    floorLabel: 'Level 1 – 3',
    floor: 1,
    distanceMeters: 0,
    walkMinutes: 0,
    isIndoor: false,
    isAccessible: true,
    latitude: 3.128266,
    longitude: 101.650117,
  ),

  // ── FCSIT Indoor ───────────────────────────────────────────────────────────

  CampusLocation(
    id: 'micro_lab_1',
    name: 'Makmal Mikro 1 (Micro Lab 1)',
    description: 'High-performance computing wing for AI research.',
    category: LocationCategory.fsktm,
    // Per the FCSIT floor plan PDF: Mikro Lab 1 is on Block A, Level 1.
    building: 'Block A',
    floorLabel: 'Level 1',
    floor: 1,
    distanceMeters: 0,
    walkMinutes: 0,
    isIndoor: true,
    isAccessible: false,
    latitude: 3.1285000,
    longitude: 101.6504000,
    keywords: ['makmal mikro 1', 'micro lab 1', 'ml1', 'mikro', 'lab'],
  ),

  CampusLocation(
    id: 'lecture_hall_1',
    name: 'Dewan Kuliah 1 (Lecture Hall 1)',
    description: 'Large lecture hall with tiered seating for 200+ students.',
    category: LocationCategory.facilities,
    building: 'Block B',
    floorLabel: 'Ground',
    floor: 0,
    distanceMeters: 0,
    walkMinutes: 0,
    isIndoor: true,
    isAccessible: true,
    latitude: 3.1283500,
    longitude: 101.6502200,
    keywords: ['dewan kuliah 1', 'dk1', 'lecture hall 1', 'lecture theatre 1', 'kuliah'],
  ),


  CampusLocation(
    id: 'admin_office',
    name: 'FCSIT Admin Office',
    description: 'Faculty administrative services — student affairs.',
    category: LocationCategory.fsktm,
    // Per the FCSIT floor plan PDF: the Office is on Block A, Ground floor.
    building: 'Block A',
    floorLabel: 'Ground',
    floor: 0,
    distanceMeters: 0,
    walkMinutes: 0,
    isIndoor: true,
    isAccessible: true,
    latitude: 3.1285000,
    longitude: 101.6504000,
  ),

  // ── Faculties (OSM-verified) ────────────────────────────────────────────────

  CampusLocation(
    id: 'faculty_engineering',
    name: 'Faculty of Engineering',
    description: 'Fakulti Kejuruteraan — civil, mechanical, electrical.',
    category: LocationCategory.buildings,
    building: 'Faculty of Engineering',
    floorLabel: 'Ground Level',
    floor: 0,
    distanceMeters: 0,
    walkMinutes: 0,
    isIndoor: false,
    isAccessible: true,
    latitude: 3.1178709779686167,
    longitude: 101.65535029596526,
  ),

  CampusLocation(
    id: 'faculty_science',
    name: 'Faculty of Science',
    description: 'Fakulti Sains — physics, chemistry, maths, biology.',
    category: LocationCategory.buildings,
    building: 'Faculty of Science',
    floorLabel: 'Ground Level',
    floor: 0,
    distanceMeters: 0,
    walkMinutes: 0,
    isIndoor: false,
    isAccessible: true,
    latitude: 3.1219174532543787,
    longitude: 101.65390599393724,
  ),

  CampusLocation(
    id: 'faculty_fbe',
    name: 'Faculty of Business & Economics',
    description: 'Fakulti Perniagaan dan Ekonomi (FBE).',
    category: LocationCategory.buildings,
    building: 'FBE',
    floorLabel: 'Ground Level',
    floor: 0,
    distanceMeters: 0,
    walkMinutes: 0,
    isIndoor: false,
    isAccessible: true,
    latitude: 3.1186003926597117,
    longitude: 101.65270894759176,
  ),

  CampusLocation(
    id: 'faculty_fass',
    name: 'Faculty of Arts & Social Sciences',
    description: 'Fakulti Sastera dan Sains Sosial (FASS).',
    category: LocationCategory.buildings,
    building: 'FASS',
    floorLabel: 'Ground Level',
    floor: 0,
    distanceMeters: 0,
    walkMinutes: 0,
    isIndoor: false,
    isAccessible: true,
    latitude: 3.1211075,
    longitude: 101.6521479,
  ),

  CampusLocation(
    id: 'faculty_fll',
    name: 'Faculty of Languages & Linguistics',
    description: 'Fakulti Bahasa dan Linguistik (FLL).',
    category: LocationCategory.buildings,
    building: 'FLL',
    floorLabel: 'Ground Level',
    floor: 0,
    distanceMeters: 0,
    walkMinutes: 0,
    isIndoor: false,
    isAccessible: true,
    latitude: 3.1222936,
    longitude: 101.6509189,
  ),

  CampusLocation(
    id: 'faculty_medicine',
    name: 'Faculty of Medicine',
    description: 'Fakulti Perubatan — medical and health sciences.',
    category: LocationCategory.buildings,
    building: 'Faculty of Medicine',
    floorLabel: 'Ground Level',
    floor: 0,
    distanceMeters: 0,
    walkMinutes: 0,
    isIndoor: false,
    isAccessible: true,
    latitude: 3.1151913,
    longitude: 101.6528649,
  ),

  CampusLocation(
    id: 'faculty_education',
    name: 'Faculty of Education',
    description: 'Fakulti Pendidikan — teacher training and education studies.',
    category: LocationCategory.buildings,
    building: 'Faculty of Education',
    floorLabel: 'Ground Level',
    floor: 0,
    distanceMeters: 0,
    walkMinutes: 0,
    isIndoor: false,
    isAccessible: true,
    latitude: 3.1201602,
    longitude: 101.6524882,
  ),

  CampusLocation(
    id: 'faculty_law',
    name: 'Faculty of Law',
    description: 'Fakulti Undang-Undang — legal studies.',
    category: LocationCategory.buildings,
    building: 'Faculty of Law',
    floorLabel: 'Ground Level',
    floor: 0,
    distanceMeters: 0,
    walkMinutes: 0,
    isIndoor: false,
    isAccessible: true,
    latitude: 3.1180238,
    longitude: 101.6612325,
  ),

  // ── Landmarks & Facilities (OSM-verified) ───────────────────────────────────

  CampusLocation(
    id: 'central_library',
    name: 'Perpustakaan Utama UM',
    description: 'Main university library — Perpustakaan Utama Universiti Malaya.',
    category: LocationCategory.facilities,
    building: 'Main Campus',
    floorLabel: 'Ground – Level 5',
    floor: 0,
    distanceMeters: 0,
    walkMinutes: 0,
    isIndoor: false,
    isAccessible: true,
    latitude: 3.1203959,
    longitude: 101.6540877,
  ),

  CampusLocation(
    id: 'dtc',
    name: 'Dewan Tunku Canselor (DTC)',
    description: 'Main convocation hall — iconic landmark of UM campus.',
    category: LocationCategory.buildings,
    building: 'Main Campus',
    floorLabel: 'Ground Level',
    floor: 0,
    distanceMeters: 0,
    walkMinutes: 0,
    isIndoor: false,
    isAccessible: true,
    latitude: 3.1214914,
    longitude: 101.6565469,
  ),

  CampusLocation(
    id: 'perdanasiswa',
    name: 'Kompleks Perdanasiswa',
    description: 'Student union complex — eateries, bank, and student services.',
    category: LocationCategory.facilities,
    building: 'Main Campus',
    floorLabel: 'Ground Level',
    floor: 0,
    distanceMeters: 0,
    walkMinutes: 0,
    isIndoor: false,
    isAccessible: true,
    latitude: 3.1204210,
    longitude: 101.6557278,
    keywords: ['kps', 'student union', 'kompleks pelajar', 'food', 'bank'],
  ),

  CampusLocation(
    id: 'masjid_um',
    name: 'Masjid Ar-Rahman UM',
    description: 'University mosque — open to students, staff, and visitors.',
    category: LocationCategory.facilities,
    building: 'Main Campus',
    floorLabel: 'Ground Level',
    floor: 0,
    distanceMeters: 0,
    walkMinutes: 0,
    isIndoor: false,
    isAccessible: true,
    latitude: 3.1179226,
    longitude: 101.6627744,
  ),

  CampusLocation(
    id: 'ppum',
    name: 'UM Medical Centre (PPUM)',
    description: 'Pusat Perubatan Universiti Malaya — hospital & emergency.',
    category: LocationCategory.facilities,
    building: 'PPUM',
    floorLabel: 'Ground Level',
    floor: 0,
    distanceMeters: 0,
    walkMinutes: 0,
    isIndoor: false,
    isAccessible: true,
    latitude: 3.1126872,
    longitude: 101.6541474,
    keywords: ['ppum', 'hospital', 'medical centre', 'pusat perubatan', 'emergency'],
  ),

  CampusLocation(
    id: 'um_clinic',
    name: 'UM Student Health Clinic',
    description: 'Klinik Kesihatan Pelajar UM — student health centre.',
    category: LocationCategory.facilities,
    building: 'Main Campus',
    floorLabel: 'Ground Level',
    floor: 0,
    distanceMeters: 0,
    walkMinutes: 0,
    isIndoor: false,
    isAccessible: true,
    latitude: 3.1218203,
    longitude: 101.6525930,
    keywords: ['clinic', 'klinik', 'health', 'student health', 'kesihatan'],
  ),

  CampusLocation(
    id: 'sports_centre',
    name: 'UM Sports Centre',
    description: 'Pusat Sukan UM — courts, gym, and swimming pool.',
    category: LocationCategory.facilities,
    building: 'Sports Centre',
    floorLabel: 'Ground Level',
    floor: 0,
    distanceMeters: 0,
    walkMinutes: 0,
    isIndoor: false,
    isAccessible: true,
    latitude: 3.1301621,
    longitude: 101.6593175,
  ),

  CampusLocation(
    id: 'um_arena',
    name: 'UM Arena Stadium',
    description: 'Stadium Sains Sukan — main sports stadium and arena.',
    category: LocationCategory.facilities,
    building: 'Sports Complex',
    floorLabel: 'Ground Level',
    floor: 0,
    distanceMeters: 0,
    walkMinutes: 0,
    isIndoor: false,
    isAccessible: true,
    latitude: 3.1309216,
    longitude: 101.6594954,
  ),

  CampusLocation(
    id: 'rimba_ilmu',
    name: 'Rimba Ilmu Botanic Garden',
    description: 'Tropical botanic garden — peaceful study spot inside UM.',
    category: LocationCategory.facilities,
    building: 'Main Campus',
    floorLabel: 'Ground Level',
    floor: 0,
    distanceMeters: 0,
    walkMinutes: 0,
    isIndoor: false,
    isAccessible: false,
    latitude: 3.1292794,
    longitude: 101.6573366,
  ),

  CampusLocation(
    id: 'um_lake',
    name: 'Tasek Varsiti',
    description: 'Tasik Universiti Malaya — scenic lakeside spot for relaxing or jogging.',
    category: LocationCategory.facilities,
    building: 'Main Campus',
    floorLabel: 'Ground Level',
    floor: 0,
    distanceMeters: 0,
    walkMinutes: 0,
    isIndoor: false,
    isAccessible: true,
    latitude: 3.1192354338981647,
    longitude: 101.65789960636445,
    keywords: ['um lake', 'lake', 'tasik', 'tasek', 'tasik varsiti'],
  ),

  // ── Residential Colleges (OSM-verified) ─────────────────────────────────────

  CampusLocation(
    id: 'kk10',
    name: 'Kolej Kediaman 10 (KK10)',
    description: 'Kolej Tun Ahmad Zaidi — student residential college.',
    category: LocationCategory.accommodation,
    sourceUrl: 'https://www.openstreetmap.org/way/1031055118',
    building: 'KK10',
    floorLabel: 'Ground Level',
    floor: 0,
    distanceMeters: 0,
    walkMinutes: 0,
    isIndoor: false,
    isAccessible: true,
    latitude: 3.1311840,
    longitude: 101.6505740,
  ),

  CampusLocation(
    id: 'kk1',
    name: 'Kolej Kediaman 1 (KK1)',
    description: 'Kolej Kediaman Pertama — student residential college.',
    category: LocationCategory.buildings,
    building: 'KK1',
    floorLabel: 'Ground Level',
    floor: 0,
    distanceMeters: 0,
    walkMinutes: 0,
    isIndoor: false,
    isAccessible: true,
    latitude: 3.1174404,
    longitude: 101.6595893,
  ),

  // ── Residential Colleges (continued) ────────────────────────────────────────

  CampusLocation(
    id: 'kk8',
    name: 'Kolej Kediaman 8 (KK8)',
    description: 'Residential college 8 — student accommodation.',
    category: LocationCategory.buildings,
    building: 'KK8',
    floorLabel: 'Ground',
    floor: 0,
    distanceMeters: 0,
    walkMinutes: 0,
    isIndoor: false,
    isAccessible: true,
    latitude: 3.129929978613326,
    longitude: 101.64934943784216,
  ),

  CampusLocation(
    id: 'cafeteria_kk8',
    name: 'Cafeteria KK8',
    description: 'Cafeteria at Kolej Kediaman 8 (KK8), University of Malaya.',
    category: LocationCategory.cafeterias,
    building: 'KK8',
    floorLabel: 'Ground Floor',
    floor: 0,
    distanceMeters: 0,
    walkMinutes: 0,
    isIndoor: false,
    isAccessible: true,
    latitude: 3.1299675344228075,
    longitude: 101.64867991360508,
    keywords: ['kk8', 'kolej kediaman 8', 'cafeteria', 'food', 'makan'],
  ),

  // ── Transport ───────────────────────────────────────────────────────────────

  CampusLocation(
    id: 'bus_stop_fcsit',
    name: 'Bus Stop — FCSIT',
    description: 'BusMalaya stop nearest to FCSIT / FSKTM.',
    category: LocationCategory.facilities,
    building: 'FCSIT',
    floorLabel: 'Ground Level',
    floor: 0,
    distanceMeters: 0,
    walkMinutes: 0,
    isIndoor: false,
    isAccessible: true,
    latitude: 3.1281500,
    longitude: 101.6506000,
  ),


  CampusLocation(
    id: 'bus_stop_um_t815_kk10',
    name: 'Bus Stop T815 (KK10)',
    description: 'UM campus bus stop near Kolej Kediaman 10.',
    category: LocationCategory.facilities,
    building: '',
    floorLabel: 'Outdoor',
    floor: 0,
    distanceMeters: 0,
    walkMinutes: 0,
    isIndoor: false,
    isAccessible: true,
    latitude: 3.129862341882591,
    longitude: 101.65051848859689,
    keywords: ['bus stop', 'bas', 'perhentian', 't815', 'kk10'],
  ),

  CampusLocation(
    id: 'bus_stop_um_kk8',
    name: 'Bus Stop (KK8)',
    description: 'UM campus bus stop near Kolej Kediaman 8.',
    category: LocationCategory.facilities,
    building: '',
    floorLabel: 'Outdoor',
    floor: 0,
    distanceMeters: 0,
    walkMinutes: 0,
    isIndoor: false,
    isAccessible: true,
    latitude: 3.129792364476771,
    longitude: 101.65005803514812,
    keywords: ['bus stop', 'bas', 'perhentian', 'kk8'],
  ),

  CampusLocation(
    id: 'parking_fcsit',
    campusGroup: 'fsktm',
    accessNotes: 'Student parking is provided behind Block A. Front-of-building spaces are reserved for staff and visitors; follow posted signs.',
    name: 'Parking Lot FCSIT',
    description: 'Open-air car park beside FCSIT.',
    category: LocationCategory.parking,
    building: 'FCSIT',
    floorLabel: 'Outdoor',
    floor: 0,
    distanceMeters: 0,
    walkMinutes: 0,
    isIndoor: false,
    isAccessible: true,
    latitude: 3.129044611118132,
    longitude: 101.65084128078006,
    keywords: ['parking', 'car park', 'letak kereta', 'tempat letak kereta', 'parking fcsit'],
  ),


  // ── FCSIT indoor rooms (routable graph nodes) ───────────────────────────

  CampusLocation(
    id: 'ba_bilik_kuliah_1',
    name: 'Bilik Kuliah 1',
    description: 'Lecture room 1, Block A ground floor.',
    category: LocationCategory.facilities,
    building: 'Block A',
    floorLabel: 'Ground',
    floor: 0,
    distanceMeters: 0,
    walkMinutes: 0,
    isIndoor: true,
    isAccessible: true,
    latitude: 3.128025,
    longitude: 101.650591,
    keywords: ['bk1', 'bilik kuliah 1', 'lecture room 1', 'kuliah'],
  ),

  CampusLocation(
    id: 'ba_cubes',
    name: 'Cubes',
    description: 'Open study cubicles, Block A ground floor.',
    category: LocationCategory.facilities,
    building: 'Block A',
    floorLabel: 'Ground',
    floor: 0,
    distanceMeters: 0,
    walkMinutes: 0,
    isIndoor: true,
    isAccessible: true,
    latitude: 3.128025,
    longitude: 101.650591,
    keywords: ['cubes', 'cubicle', 'study'],
  ),

  CampusLocation(
    id: 'ba_toilet_f_g',
    name: 'Toilet (Female), Block A Ground',
    description: 'Female toilet, Block A ground floor.',
    category: LocationCategory.facilities,
    building: 'Block A',
    floorLabel: 'Ground',
    floor: 0,
    distanceMeters: 0,
    walkMinutes: 0,
    isIndoor: true,
    isAccessible: true,
    latitude: 3.128025,
    longitude: 101.650591,
    keywords: ['toilet', 'tandas', 'wc', 'female', 'perempuan'],
  ),

  CampusLocation(
    id: 'ba_toilet_m_g',
    name: 'Toilet (Male), Block A Ground',
    description: 'Male toilet, Block A ground floor.',
    category: LocationCategory.facilities,
    building: 'Block A',
    floorLabel: 'Ground',
    floor: 0,
    distanceMeters: 0,
    walkMinutes: 0,
    isIndoor: true,
    isAccessible: true,
    latitude: 3.128025,
    longitude: 101.650591,
    keywords: ['toilet', 'tandas', 'wc', 'male', 'lelaki'],
  ),

  CampusLocation(
    id: 'ba_toilet_oku_g',
    name: 'Toilet (OKU), Block A Ground',
    description: 'Accessible toilet, Block A ground floor.',
    category: LocationCategory.facilities,
    building: 'Block A',
    floorLabel: 'Ground',
    floor: 0,
    distanceMeters: 0,
    walkMinutes: 0,
    isIndoor: true,
    isAccessible: true,
    latitude: 3.128025,
    longitude: 101.650591,
    keywords: ['toilet', 'tandas', 'oku', 'accessible', 'disabled'],
  ),

  CampusLocation(
    id: 'ba_deans_office_2',
    name: 'Dean\'s Office 2',
    description: 'Dean\'s office, Block A ground floor.',
    category: LocationCategory.fsktm,
    building: 'Block A',
    floorLabel: 'Ground',
    floor: 0,
    distanceMeters: 0,
    walkMinutes: 0,
    isIndoor: true,
    isAccessible: true,
    latitude: 3.128025,
    longitude: 101.650591,
    keywords: ['dean', 'dekan', 'office', 'pejabat'],
  ),

  CampusLocation(
    id: 'ba_ccna_lab',
    name: 'CCNA Lab',
    description: 'Cisco networking lab, Block A level 1.',
    category: LocationCategory.fsktm,
    building: 'Block A',
    floorLabel: 'Level 1',
    floor: 1,
    distanceMeters: 0,
    walkMinutes: 0,
    isIndoor: true,
    isAccessible: true,
    latitude: 3.128025,
    longitude: 101.650591,
    keywords: ['ccna', 'cisco', 'network lab', 'makmal'],
  ),

  CampusLocation(
    id: 'ba_pekom_room',
    name: 'PEKOM Room',
    description: 'PEKOM student society room, Block A level 1.',
    category: LocationCategory.facilities,
    building: 'Block A',
    floorLabel: 'Level 1',
    floor: 1,
    distanceMeters: 0,
    walkMinutes: 0,
    isIndoor: true,
    isAccessible: true,
    latitude: 3.128025,
    longitude: 101.650591,
    keywords: ['pekom', 'persatuan', 'society'],
  ),

  CampusLocation(
    id: 'ba_micro_lab_2',
    name: 'Makmal Mikro 2 (Micro Lab 2)',
    description: 'Microcomputer lab 2, Block A level 1.',
    category: LocationCategory.fsktm,
    building: 'Block A',
    floorLabel: 'Level 1',
    floor: 1,
    distanceMeters: 0,
    walkMinutes: 0,
    isIndoor: true,
    isAccessible: true,
    latitude: 3.128025,
    longitude: 101.650591,
    keywords: ['makmal mikro 2', 'micro lab 2', 'makmal mikro 2', 'ml2', 'lab'],
  ),

  CampusLocation(
    id: 'ba_postgrad_lab',
    name: 'Postgrad Lab',
    description: 'Postgraduate research lab, Block A level 1.',
    category: LocationCategory.fsktm,
    building: 'Block A',
    floorLabel: 'Level 1',
    floor: 1,
    distanceMeters: 0,
    walkMinutes: 0,
    isIndoor: true,
    isAccessible: true,
    latitude: 3.128025,
    longitude: 101.650591,
    keywords: ['postgrad', 'postgraduate', 'research lab'],
  ),

  CampusLocation(
    id: 'ba_discussion_room_l1',
    name: 'Discussion Room, Block A Level 1',
    description: 'Discussion room, Block A level 1.',
    category: LocationCategory.facilities,
    building: 'Block A',
    floorLabel: 'Level 1',
    floor: 1,
    distanceMeters: 0,
    walkMinutes: 0,
    isIndoor: true,
    isAccessible: true,
    latitude: 3.128025,
    longitude: 101.650591,
    keywords: ['discussion', 'bilik perbincangan', 'meeting'],
  ),

  CampusLocation(
    id: 'ba_staff_lounge',
    name: 'Staff Lounge',
    description: 'Staff lounge, Block A level 1.',
    category: LocationCategory.facilities,
    building: 'Block A',
    floorLabel: 'Level 1',
    floor: 1,
    distanceMeters: 0,
    walkMinutes: 0,
    isIndoor: true,
    isAccessible: true,
    latitude: 3.128025,
    longitude: 101.650591,
    keywords: ['staff lounge', 'lounge', 'rehat'],
  ),

  CampusLocation(
    id: 'ba_postgrad_lounge',
    name: 'Postgraduate Lounge',
    description: 'Postgraduate lounge, Block A level 1.',
    category: LocationCategory.facilities,
    building: 'Block A',
    floorLabel: 'Level 1',
    floor: 1,
    distanceMeters: 0,
    walkMinutes: 0,
    isIndoor: true,
    isAccessible: true,
    latitude: 3.128025,
    longitude: 101.650591,
    keywords: ['postgrad lounge', 'postgraduate', 'lounge'],
  ),

  CampusLocation(
    id: 'ba_server_room',
    name: 'Server Room, Block A',
    description: 'Server room, Block A level 1.',
    category: LocationCategory.facilities,
    building: 'Block A',
    floorLabel: 'Level 1',
    floor: 1,
    distanceMeters: 0,
    walkMinutes: 0,
    isIndoor: true,
    isAccessible: true,
    latitude: 3.128025,
    longitude: 101.650591,
    keywords: ['server', 'pelayan', 'data'],
  ),

  CampusLocation(
    id: 'ba_ct_research_lab',
    name: 'Computer Technology Research Lab',
    description: 'Computer technology research lab, Block A level 1.',
    category: LocationCategory.fsktm,
    building: 'Block A',
    floorLabel: 'Level 1',
    floor: 1,
    distanceMeters: 0,
    walkMinutes: 0,
    isIndoor: true,
    isAccessible: true,
    latitude: 3.128025,
    longitude: 101.650591,
    keywords: ['computer technology', 'ct lab', 'research lab'],
  ),

  CampusLocation(
    id: 'ba_technical_room',
    name: 'Technical Room, Block A',
    description: 'Technical room, Block A level 1.',
    category: LocationCategory.facilities,
    building: 'Block A',
    floorLabel: 'Level 1',
    floor: 1,
    distanceMeters: 0,
    walkMinutes: 0,
    isIndoor: true,
    isAccessible: true,
    latitude: 3.128025,
    longitude: 101.650591,
    keywords: ['technical', 'teknikal'],
  ),

  CampusLocation(
    id: 'ba_surau_l1',
    name: 'Surau (Female), Block A Level 1',
    description: 'Female prayer room, Block A level 1.',
    category: LocationCategory.facilities,
    building: 'Block A',
    floorLabel: 'Level 1',
    floor: 1,
    distanceMeters: 0,
    walkMinutes: 0,
    isIndoor: true,
    isAccessible: true,
    latitude: 3.128025,
    longitude: 101.650591,
    keywords: ['surau', 'prayer', 'solat', 'musolla', 'female', 'perempuan'],
  ),

  CampusLocation(
    id: 'ba_toilet_f_l1',
    name: 'Toilet (Female), Block A Level 1',
    description: 'Female toilet, Block A level 1.',
    category: LocationCategory.facilities,
    building: 'Block A',
    floorLabel: 'Level 1',
    floor: 1,
    distanceMeters: 0,
    walkMinutes: 0,
    isIndoor: true,
    isAccessible: true,
    latitude: 3.128025,
    longitude: 101.650591,
    keywords: ['toilet', 'tandas', 'wc', 'female', 'perempuan'],
  ),

  CampusLocation(
    id: 'ba_faculty_meeting_room',
    name: 'Faculty Meeting Room',
    description: 'Faculty meeting room, Block A level 2.',
    category: LocationCategory.fsktm,
    building: 'Block A',
    floorLabel: 'Level 2',
    floor: 2,
    distanceMeters: 0,
    walkMinutes: 0,
    isIndoor: true,
    isAccessible: true,
    latitude: 3.128025,
    longitude: 101.650591,
    keywords: ['faculty meeting', 'mesyuarat', 'meeting room'],
  ),

  CampusLocation(
    id: 'ba_staff_room',
    name: 'Staff Room',
    description: 'Staff room, Block A level 2.',
    category: LocationCategory.fsktm,
    building: 'Block A',
    floorLabel: 'Level 2',
    floor: 2,
    distanceMeters: 0,
    walkMinutes: 0,
    isIndoor: true,
    isAccessible: true,
    latitude: 3.128025,
    longitude: 101.650591,
    keywords: ['staff room', 'bilik staf'],
  ),

  CampusLocation(
    id: 'ba_robotics_lab',
    name: 'Research Lab (Robotics)',
    description: 'Robotics research lab, Block A level 2.',
    category: LocationCategory.fsktm,
    building: 'Block A',
    floorLabel: 'Level 2',
    floor: 2,
    distanceMeters: 0,
    walkMinutes: 0,
    isIndoor: true,
    isAccessible: true,
    latitude: 3.128025,
    longitude: 101.650591,
    keywords: ['robotics', 'robotik', 'research lab'],
  ),

  CampusLocation(
    id: 'ba_seminar_room_1',
    name: 'Seminar Room 1',
    description: 'Seminar room 1, Block A level 2.',
    category: LocationCategory.facilities,
    building: 'Block A',
    floorLabel: 'Level 2',
    floor: 2,
    distanceMeters: 0,
    walkMinutes: 0,
    isIndoor: true,
    isAccessible: true,
    latitude: 3.128025,
    longitude: 101.650591,
    keywords: ['seminar room 1', 'sr1', 'seminar'],
  ),

  CampusLocation(
    id: 'ba_seminar_room_2',
    name: 'Seminar Room 2',
    description: 'Seminar room 2, Block A level 2.',
    category: LocationCategory.facilities,
    building: 'Block A',
    floorLabel: 'Level 2',
    floor: 2,
    distanceMeters: 0,
    walkMinutes: 0,
    isIndoor: true,
    isAccessible: true,
    latitude: 3.128025,
    longitude: 101.650591,
    keywords: ['seminar room 2', 'sr2', 'seminar'],
  ),

  CampusLocation(
    id: 'ba_bilik_kuliah_2',
    name: 'Bilik Kuliah 2',
    description: 'Lecture room 2, Block A level 2.',
    category: LocationCategory.facilities,
    building: 'Block A',
    floorLabel: 'Level 2',
    floor: 2,
    distanceMeters: 0,
    walkMinutes: 0,
    isIndoor: true,
    isAccessible: true,
    latitude: 3.128025,
    longitude: 101.650591,
    keywords: ['bk2', 'bilik kuliah 2', 'lecture room 2', 'kuliah'],
  ),

  CampusLocation(
    id: 'ba_toilet_m_l2',
    name: 'Toilet (Male), Block A Level 2',
    description: 'Male toilet, Block A level 2.',
    category: LocationCategory.facilities,
    building: 'Block A',
    floorLabel: 'Level 2',
    floor: 2,
    distanceMeters: 0,
    walkMinutes: 0,
    isIndoor: true,
    isAccessible: true,
    latitude: 3.128025,
    longitude: 101.650591,
    keywords: ['toilet', 'tandas', 'wc', 'male', 'lelaki'],
  ),

  CampusLocation(
    id: 'ba_surau_l2',
    name: 'Surau (Male), Block A Level 2',
    description: 'Male prayer room, Block A level 2.',
    category: LocationCategory.facilities,
    building: 'Block A',
    floorLabel: 'Level 2',
    floor: 2,
    distanceMeters: 0,
    walkMinutes: 0,
    isIndoor: true,
    isAccessible: true,
    latitude: 3.128025,
    longitude: 101.650591,
    keywords: ['surau', 'prayer', 'solat', 'musolla', 'male', 'lelaki'],
  ),

  CampusLocation(
    id: 'bb_dewan_kuliah_2',
    name: 'Dewan Kuliah 2 (Lecture Hall 2)',
    description: 'Lecture hall 2, Block B ground floor.',
    category: LocationCategory.facilities,
    building: 'Block B',
    floorLabel: 'Ground',
    floor: 0,
    distanceMeters: 0,
    walkMinutes: 0,
    isIndoor: true,
    isAccessible: true,
    latitude: 3.128266,
    longitude: 101.650117,
    keywords: ['dk2', 'dewan kuliah 2', 'lecture hall 2', 'lecture theatre 2', 'kuliah'],
  ),

  CampusLocation(
    id: 'bb_tutorial_room_1',
    name: 'Bilik Tutorial 1 (Tutorial Room 1)',
    description: 'Tutorial room 1, Block B ground floor.',
    category: LocationCategory.facilities,
    building: 'Block B',
    floorLabel: 'Ground',
    floor: 0,
    distanceMeters: 0,
    walkMinutes: 0,
    isIndoor: true,
    isAccessible: true,
    latitude: 3.128266,
    longitude: 101.650117,
    keywords: ['tr1', 'bilik tutorial 1', 'tutorial room 1'],
  ),


  CampusLocation(
    id: 'bb_tutorial_room_2',
    name: 'Bilik Tutorial 2 (Tutorial Room 2)',
    description: 'Tutorial room 2, Block B ground floor.',
    category: LocationCategory.facilities,
    building: 'Block B',
    floorLabel: 'Ground',
    floor: 0,
    distanceMeters: 0,
    walkMinutes: 0,
    isIndoor: true,
    isAccessible: true,
    latitude: 3.128266,
    longitude: 101.650117,
    keywords: ['tr2', 'bilik tutorial 2', 'tutorial room 2'],
  ),


  CampusLocation(
    id: 'bb_tutorial_room_3',
    name: 'Bilik Tutorial 3 (Tutorial Room 3)',
    description: 'Tutorial room 3, Block B ground floor.',
    category: LocationCategory.facilities,
    building: 'Block B',
    floorLabel: 'Ground',
    floor: 0,
    distanceMeters: 0,
    walkMinutes: 0,
    isIndoor: true,
    isAccessible: true,
    latitude: 3.128266,
    longitude: 101.650117,
    keywords: ['tr3', 'bilik tutorial 3', 'tutorial room 3'],
  ),


  CampusLocation(
    id: 'bb_tutorial_room_4',
    name: 'Bilik Tutorial 4 (Tutorial Room 4)',
    description: 'Tutorial room 4, Block B ground floor.',
    category: LocationCategory.facilities,
    building: 'Block B',
    floorLabel: 'Ground',
    floor: 0,
    distanceMeters: 0,
    walkMinutes: 0,
    isIndoor: true,
    isAccessible: true,
    latitude: 3.128266,
    longitude: 101.650117,
    keywords: ['tr4', 'bilik tutorial 4', 'tutorial room 4'],
  ),


  CampusLocation(
    id: 'bb_tutorial_room_5',
    name: 'Bilik Tutorial 5 (Tutorial Room 5)',
    description: 'Tutorial room 5, Block B ground floor.',
    category: LocationCategory.facilities,
    building: 'Block B',
    floorLabel: 'Ground',
    floor: 0,
    distanceMeters: 0,
    walkMinutes: 0,
    isIndoor: true,
    isAccessible: true,
    latitude: 3.128266,
    longitude: 101.650117,
    keywords: ['tr5', 'bilik tutorial 5', 'tutorial room 5'],
  ),


  CampusLocation(
    id: 'bb_micro_lab_3',
    name: 'Makmal Mikro 3 (Micro Lab 3)',
    description: 'Microcomputer lab 3, Block B ground floor.',
    category: LocationCategory.fsktm,
    building: 'Block B',
    floorLabel: 'Ground',
    floor: 0,
    distanceMeters: 0,
    walkMinutes: 0,
    isIndoor: true,
    isAccessible: true,
    latitude: 3.128266,
    longitude: 101.650117,
    keywords: ['makmal mikro 3', 'micro lab 3', 'makmal mikro 3', 'ml3', 'lab'],
  ),

  CampusLocation(
    id: 'bb_micro_lab_4',
    name: 'Makmal Mikro 4 (Micro Lab 4)',
    description: 'Microcomputer lab 4, Block B ground floor.',
    category: LocationCategory.fsktm,
    building: 'Block B',
    floorLabel: 'Ground',
    floor: 0,
    distanceMeters: 0,
    walkMinutes: 0,
    isIndoor: true,
    isAccessible: true,
    latitude: 3.128266,
    longitude: 101.650117,
    keywords: ['makmal mikro 4', 'micro lab 4', 'makmal mikro 4', 'ml4', 'lab'],
  ),

  CampusLocation(
    id: 'bb_micro_lab_5',
    name: 'Makmal Mikro 5 (Micro Lab 5)',
    description: 'Microcomputer lab 5, Block B ground floor.',
    category: LocationCategory.fsktm,
    building: 'Block B',
    floorLabel: 'Ground',
    floor: 0,
    distanceMeters: 0,
    walkMinutes: 0,
    isIndoor: true,
    isAccessible: true,
    latitude: 3.128266,
    longitude: 101.650117,
    keywords: ['makmal mikro 5', 'micro lab 5', 'makmal mikro 5', 'ml5', 'lab'],
  ),

  CampusLocation(
    id: 'bb_micro_lab_6',
    name: 'Makmal Mikro 6 (Micro Lab 6)',
    description: 'Microcomputer lab 6, Block B ground floor.',
    category: LocationCategory.fsktm,
    building: 'Block B',
    floorLabel: 'Ground',
    floor: 0,
    distanceMeters: 0,
    walkMinutes: 0,
    isIndoor: true,
    isAccessible: true,
    latitude: 3.128266,
    longitude: 101.650117,
    keywords: ['makmal mikro 6', 'micro lab 6', 'makmal mikro 6', 'ml6', 'lab'],
  ),

  CampusLocation(
    id: 'bb_toilet_m_g',
    name: 'Toilet (Male), Block B Ground',
    description: 'Male toilet, Block B ground floor.',
    category: LocationCategory.facilities,
    building: 'Block B',
    floorLabel: 'Ground',
    floor: 0,
    distanceMeters: 0,
    walkMinutes: 0,
    isIndoor: true,
    isAccessible: true,
    latitude: 3.128266,
    longitude: 101.650117,
    keywords: ['toilet', 'tandas', 'wc', 'male', 'lelaki'],
  ),

  CampusLocation(
    id: 'bb_toilet_f_g',
    name: 'Toilet (Female), Block B Ground',
    description: 'Female toilet, Block B ground floor.',
    category: LocationCategory.facilities,
    building: 'Block B',
    floorLabel: 'Ground',
    floor: 0,
    distanceMeters: 0,
    walkMinutes: 0,
    isIndoor: true,
    isAccessible: true,
    latitude: 3.128266,
    longitude: 101.650117,
    keywords: ['toilet', 'tandas', 'wc', 'female', 'perempuan'],
  ),

  CampusLocation(
    id: 'bb_toilet_oku_g',
    name: 'Toilet (OKU), Block B Ground',
    description: 'Accessible toilet, Block B ground floor.',
    category: LocationCategory.facilities,
    building: 'Block B',
    floorLabel: 'Ground',
    floor: 0,
    distanceMeters: 0,
    walkMinutes: 0,
    isIndoor: true,
    isAccessible: true,
    latitude: 3.128266,
    longitude: 101.650117,
    keywords: ['toilet', 'tandas', 'oku', 'accessible', 'disabled'],
  ),

  CampusLocation(
    id: 'bb_seminar_room_3',
    name: 'Seminar Room 3',
    description: 'Seminar room 3, Block B level 1.',
    category: LocationCategory.facilities,
    building: 'Block B',
    floorLabel: 'Level 1',
    floor: 1,
    distanceMeters: 0,
    walkMinutes: 0,
    isIndoor: true,
    isAccessible: true,
    latitude: 3.128266,
    longitude: 101.650117,
    keywords: ['seminar room 3', 'sr3', 'seminar'],
  ),

  CampusLocation(
    id: 'bb_student_center',
    name: 'Student Center',
    description: 'Student centre, Block B level 1.',
    category: LocationCategory.facilities,
    building: 'Block B',
    floorLabel: 'Level 1',
    floor: 1,
    distanceMeters: 0,
    walkMinutes: 0,
    isIndoor: true,
    isAccessible: true,
    latitude: 3.128266,
    longitude: 101.650117,
    keywords: ['student center', 'student centre', 'pusat pelajar'],
  ),

  CampusLocation(
    id: 'bb_micro_lab_7',
    name: 'Makmal Mikro 7 (Micro Lab 7)',
    description: 'Microcomputer lab 7, Block B level 1.',
    category: LocationCategory.fsktm,
    building: 'Block B',
    floorLabel: 'Level 1',
    floor: 1,
    distanceMeters: 0,
    walkMinutes: 0,
    isIndoor: true,
    isAccessible: true,
    latitude: 3.128266,
    longitude: 101.650117,
    keywords: ['makmal mikro 7', 'micro lab 7', 'makmal 7', 'ml7', 'lab'],
  ),

  CampusLocation(
    id: 'bb_micro_lab_8',
    name: 'Makmal Mikro 8 (Micro Lab 8)',
    description: 'Microcomputer lab 8, Block B level 1.',
    category: LocationCategory.fsktm,
    building: 'Block B',
    floorLabel: 'Level 1',
    floor: 1,
    distanceMeters: 0,
    walkMinutes: 0,
    isIndoor: true,
    isAccessible: true,
    latitude: 3.128266,
    longitude: 101.650117,
    keywords: ['makmal mikro 8', 'micro lab 8', 'makmal 8', 'ml8', 'lab'],
  ),

  CampusLocation(
    id: 'bb_toilet_m_l1',
    name: 'Toilet (Male), Block B Level 1',
    description: 'Male toilet, Block B level 1.',
    category: LocationCategory.facilities,
    building: 'Block B',
    floorLabel: 'Level 1',
    floor: 1,
    distanceMeters: 0,
    walkMinutes: 0,
    isIndoor: true,
    isAccessible: true,
    latitude: 3.128266,
    longitude: 101.650117,
    keywords: ['toilet', 'tandas', 'wc', 'male', 'lelaki'],
  ),

  CampusLocation(
    id: 'bb_toilet_f_l1',
    name: 'Toilet (Female), Block B Level 1',
    description: 'Female toilet, Block B level 1.',
    category: LocationCategory.facilities,
    building: 'Block B',
    floorLabel: 'Level 1',
    floor: 1,
    distanceMeters: 0,
    walkMinutes: 0,
    isIndoor: true,
    isAccessible: true,
    latitude: 3.128266,
    longitude: 101.650117,
    keywords: ['toilet', 'tandas', 'wc', 'female', 'perempuan'],
  ),

  CampusLocation(
    id: 'bb_stroustrup_lab_1',
    name: 'Stroustrup Lab 1',
    description: 'Stroustrup programming lab 1, Block B level 2.',
    category: LocationCategory.fsktm,
    building: 'Block B',
    floorLabel: 'Level 2',
    floor: 2,
    distanceMeters: 0,
    walkMinutes: 0,
    isIndoor: true,
    isAccessible: true,
    latitude: 3.128266,
    longitude: 101.650117,
    keywords: ['stroustrup 1', 'stroustrup lab 1', 'lab'],
  ),

  CampusLocation(
    id: 'bb_stroustrup_lab_2',
    name: 'Stroustrup Lab 2',
    description: 'Stroustrup programming lab 2, Block B level 2.',
    category: LocationCategory.fsktm,
    building: 'Block B',
    floorLabel: 'Level 2',
    floor: 2,
    distanceMeters: 0,
    walkMinutes: 0,
    isIndoor: true,
    isAccessible: true,
    latitude: 3.128266,
    longitude: 101.650117,
    keywords: ['stroustrup 2', 'stroustrup lab 2', 'lab'],
  ),

  CampusLocation(
    id: 'bb_toilet_m_l2',
    name: 'Toilet (Male), Block B Level 2',
    description: 'Male toilet, Block B level 2.',
    category: LocationCategory.facilities,
    building: 'Block B',
    floorLabel: 'Level 2',
    floor: 2,
    distanceMeters: 0,
    walkMinutes: 0,
    isIndoor: true,
    isAccessible: true,
    latitude: 3.128266,
    longitude: 101.650117,
    keywords: ['toilet', 'tandas', 'wc', 'male', 'lelaki'],
  ),

  CampusLocation(
    id: 'bb_toilet_f_l2',
    name: 'Toilet (Female), Block B Level 2',
    description: 'Female toilet, Block B level 2.',
    category: LocationCategory.facilities,
    building: 'Block B',
    floorLabel: 'Level 2',
    floor: 2,
    distanceMeters: 0,
    walkMinutes: 0,
    isIndoor: true,
    isAccessible: true,
    latitude: 3.128266,
    longitude: 101.650117,
    keywords: ['toilet', 'tandas', 'wc', 'female', 'perempuan'],
  ),

];

// ─────────────────────────────────────────────────────────────────────────────
// SEARCH
// ─────────────────────────────────────────────────────────────────────────────

List<CampusLocation> searchLocations(String query,
    {LocationCategory? category, List<CampusLocation> extra = const []}) {
  final q = query.toLowerCase().trim();
  // Merge hardcoded + Firestore locations, Firestore overrides on same id.
  final combined = <String, CampusLocation>{
    for (final loc in allLocations) loc.id: loc,
    for (final loc in extra) loc.id: loc,
  }.values.toList();

  // Normal substring + alias matching.
  final results = combined.where((loc) {
    final matchesQuery = q.isEmpty ||
        loc.name.toLowerCase().contains(q) ||
        loc.description.toLowerCase().contains(q) ||
        loc.building.toLowerCase().contains(q) ||
        loc.category.label.toLowerCase().contains(q) ||
        loc.keywords.any((k) => k.toLowerCase().contains(q)) ||
        _matchesMalayAlias(q, loc);
    final matchesCategory = loc.matchesCategory(category);
    return matchesQuery && matchesCategory;
  }).toList();

  if (results.isNotEmpty) return results;

  // Fuzzy fallback: activate only when the query is ≥3 chars and no normal
  // match was found — catches typos like "perputakaan" → "perpustakaan".
  if (q.length < 3) return [];
  final threshold = (q.length / 3).ceil().clamp(1, 3);
  final candidates = combined
      .where((l) => l.matchesCategory(category))
      .map((l) => (loc: l, dist: _fuzzyScore(q, l)))
      .where((e) => e.dist <= threshold)
      .toList()
    ..sort((a, b) => a.dist.compareTo(b.dist));
  if (candidates.isNotEmpty) return candidates.map((e) => e.loc).take(8).toList();

  // Word-level fuzzy for multi-word queries (e.g. "kolje kedaiman 8" → "Kolej Kediaman 8").
  // Allows up to 2 edits per query word, so typos in individual words still match.
  if (q.contains(' ')) {
    final qWords = q.split(RegExp(r'\s+')).where((w) => w.length >= 2).toList();
    final wordThreshold = qWords.length * 2;
    final candidates2 = combined
        .where((l) => l.matchesCategory(category))
        .map((l) => (loc: l, dist: _wordFuzzyScore(q, l)))
        .where((e) => e.dist <= wordThreshold)
        .toList()
      ..sort((a, b) => a.dist.compareTo(b.dist));
    return candidates2.map((e) => e.loc).take(8).toList();
  }
  return [];
}

// Levenshtein edit distance between two strings (pure Dart, no packages).
int _editDistance(String a, String b) {
  final m = a.length, n = b.length;
  final dp = List.generate(m + 1, (i) => List.filled(n + 1, 0));
  for (var i = 0; i <= m; i++) { dp[i][0] = i; }
  for (var j = 0; j <= n; j++) { dp[0][j] = j; }
  for (var i = 1; i <= m; i++) {
    for (var j = 1; j <= n; j++) {
      dp[i][j] = a[i - 1] == b[j - 1]
          ? dp[i - 1][j - 1]
          : 1 + [dp[i - 1][j], dp[i][j - 1], dp[i - 1][j - 1]].reduce(min);
    }
  }
  return dp[m][n];
}

// Minimum edit distance from query to any searchable token of a location.
int _fuzzyScore(String query, CampusLocation loc) {
  final fullTargets = [
    loc.name.toLowerCase(),
    loc.building.toLowerCase(),
    ...loc.keywords.map((k) => k.toLowerCase()),
  ].where((t) => t.isNotEmpty).toList();

  // Also check individual word tokens so a short query like "cafetria"
  // matches the word "cafeteria" inside "FCSIT Cafeteria" (distance 1),
  // not the full 15-char string (distance 7).
  final wordTokens = fullTargets
      .expand((t) => t.split(' '))
      .where((t) => t.length >= 3)
      .toList();

  final allTargets = {...fullTargets, ...wordTokens}.toList();
  if (allTargets.isEmpty) return query.length;
  return allTargets.map((t) => _editDistance(query, t)).reduce(min);
}

// Word-level fuzzy score: splits query and location text into words, then sums
// the minimum edit distance from each query word to the closest location word.
// Handles multi-word queries where each word may have independent typos.
int _wordFuzzyScore(String query, CampusLocation loc) {
  final qWords = query.split(RegExp(r'\s+')).where((w) => w.length >= 2).toList();
  if (qWords.isEmpty) return 999;
  final locText = [
    loc.name.toLowerCase(),
    loc.building.toLowerCase(),
    ...loc.keywords.map((k) => k.toLowerCase()),
  ].join(' ');
  final lWords = locText
      .split(RegExp(r'\s+'))
      .where((w) => w.length >= 2)
      .toSet()
      .toList();
  if (lWords.isEmpty) return 999;
  int total = 0;
  for (final qw in qWords) {
    total += lWords.map((lw) => _editDistance(qw, lw)).reduce(min);
  }
  return total;
}

bool _matchesMalayAlias(String query, CampusLocation loc) {
  const aliases = {
    // Faculty shortcuts
    'fsktm':        ['fcsit', 'block a', 'block b', 'block c', 'computer science', 'it','fsktm'],
    'fcsit':        ['fcsit', 'computer science', 'information technology', 'block','fsktm'],
    'fbe':          ['economics', 'business', 'fbe'],
    'fll':          ['language', 'linguistics', 'fll'],
    'fass':         ['arts', 'social science', 'fass'],
    'kejuruteraan': ['engineering'],
    'perubatan':    ['medicine', 'medical', 'ppum'],
    'sains':        ['science'],
    'pendidikan':   ['education'],
    'undang':       ['law'],
    // Facilities
    'surau':        ['surau', 'prayer', 'solat', 'musolla'],
    'masjid':       ['mosque', 'masjid', 'prayer', 'solat'],
    'kafeteria':    ['cafeteria', 'makan', 'food', 'cafe'],
    'perpustakaan': ['library', 'perpustakaan'],
    'klinik':       ['clinic', 'doctor', 'health'],
    'hospital':     ['hospital', 'ppum', 'medical centre', 'emergency'],
    'bas':          ['bus', 'bas', 'transport', 'stop'],
    'sukan':        ['sports', 'stadium', 'arena', 'swim', 'court', 'gym'],
    // Colleges
    'kolej':        ['college', 'residential', 'kolej', 'kk'],
    'kk10':         ['kk10', 'kolej 10'],
    'kk8':          ['kk8', 'kolej kediaman 8', 'kolej 8'],
    'kk1':          ['kk1', 'kolej 1'],
    // Landmarks
    'dtc':          ['dtc', 'dewan', 'convocation', 'chancellor','hall'],
    'rimba':        ['rimba', 'botanic', 'garden', 'taman'],
    'perdanasiswa': ['perdanasiswa', 'student union'],
    'tasik':        ['um lake', 'lake', 'tasik'],
    'parking':      ['parking', 'park', 'tempat letak kereta', 'letak kereta'],
  };
  for (final entry in aliases.entries) {
    if (query.contains(entry.key)) {
      return entry.value.any((v) =>
          loc.name.toLowerCase().contains(v) ||
          loc.description.toLowerCase().contains(v) ||
          loc.building.toLowerCase().contains(v));
    }
  }
  return false;
}
