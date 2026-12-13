// Room and floor data for FCSIT Block A and Block B.
// Source: FCSIT Floor Plan PDF (Dec 2021, compiled by Leyhang).

class RoomInfo {
  final String name;
  final String nameBm;

  const RoomInfo({required this.name, this.nameBm = ''});
}

class FloorData {
  final int level;
  final String label;
  final List<RoomInfo> rooms;

  const FloorData({
    required this.level,
    required this.label,
    this.rooms = const [],
  });
}

const Map<String, List<FloorData>> buildingFloorPlans = {
  'Block A': [
    FloorData(
      level: 0,
      label: 'Ground',
      rooms: [
        RoomInfo(name: 'Office', nameBm: 'Pejabat'),
        RoomInfo(name: 'Lecture Room 1', nameBm: 'Bilik Kuliah 1'),
        RoomInfo(name: 'Foyer'),
        RoomInfo(name: 'Cubes'),
        RoomInfo(name: 'Software Engineering Lab', nameBm: 'Makmal Kejuruteraan Perisian'),
        RoomInfo(name: 'Toilet', nameBm: 'Tandas'),
      ],
    ),
    FloorData(
      level: 1,
      label: 'Level 1',
      rooms: [
        RoomInfo(name: 'CCNA Lab', nameBm: 'Makmal CCNA'),
        RoomInfo(name: 'PEKOM Room', nameBm: 'Bilik PEKOM'),
        RoomInfo(name: 'Micro Lab 2', nameBm: 'Makmal Mikro 2'),
        RoomInfo(name: 'Postgrad Lab', nameBm: 'Makmal Lanjutan'),
        RoomInfo(name: 'Discussion Room', nameBm: 'Ruang Perbincangan Pelajar'),
        RoomInfo(name: 'Micro Lab 1', nameBm: 'Makmal Mikro 1'),
        RoomInfo(name: 'Server Room', nameBm: 'Bilik Pelayan'),
        RoomInfo(name: 'Computer Technology Lab', nameBm: 'Makmal Teknologi Komputer'),
        RoomInfo(name: 'Technical Room', nameBm: 'Bilik Teknikal'),
        RoomInfo(name: 'Surau'),
        RoomInfo(name: 'Postgraduate Lounge'),
        RoomInfo(name: 'Staff Lounge'),
        RoomInfo(name: 'Toilet', nameBm: 'Tandas'),
      ],
    ),
    FloorData(
      level: 2,
      label: 'Level 2',
      rooms: [
        RoomInfo(name: 'Lecture Room', nameBm: 'Bilik Pensyarah'),
        RoomInfo(name: 'Faculty Meeting Room', nameBm: 'Bilik Mesyuarat Fakulti'),
        RoomInfo(name: 'Seminar Room 1', nameBm: 'Bilik Seminar 1'),
        RoomInfo(name: 'Seminar Room 2', nameBm: 'Bilik Seminar 2'),
        RoomInfo(name: 'Research Lab', nameBm: 'Makmal Penyelidikan'),
        RoomInfo(name: 'Surau'),
        RoomInfo(name: 'Male Toilet'),
      ],
    ),
  ],
  'Block B': [
    FloorData(
      level: 0,
      label: 'Ground',
      rooms: [
        RoomInfo(name: 'Lecture Hall 1', nameBm: 'Dewan Kuliah 1'),
        RoomInfo(name: 'Lecture Hall 2', nameBm: 'Dewan Kuliah 2'),
        RoomInfo(name: 'Micro Lab 3', nameBm: 'Makmal Mikro 3'),
        RoomInfo(name: 'Micro Lab 4', nameBm: 'Makmal Mikro 4'),
        RoomInfo(name: 'Micro Lab 5', nameBm: 'Makmal Mikro 5'),
        RoomInfo(name: 'Micro Lab 6', nameBm: 'Makmal Mikro 6'),
        RoomInfo(name: 'Lecture Room', nameBm: 'Bilik Pensyarah'),
      ],
    ),
    FloorData(
      level: 1,
      label: 'Level 1',
      rooms: [
        RoomInfo(name: 'Lecture Room', nameBm: 'Bilik Pensyarah'),
        RoomInfo(name: 'Seminar Room 3', nameBm: 'Bilik Seminar 3'),
        RoomInfo(name: 'Student Center', nameBm: 'Pusat Aktiviti Pelajar'),
        RoomInfo(name: 'Micro Lab 7', nameBm: 'Makmal Mikro 7'),
        RoomInfo(name: 'Micro Lab 8', nameBm: 'Makmal Mikro 8'),
      ],
    ),
    FloorData(
      level: 2,
      label: 'Level 2',
      rooms: [
        RoomInfo(name: 'Lecture Room', nameBm: 'Bilik Pensyarah'),
        RoomInfo(name: 'Stroustrup Lab 1', nameBm: 'Makmal Stroustrop 1'),
        RoomInfo(name: 'Stroustrup Lab 2', nameBm: 'Makmal Stroustrop 2'),
      ],
    ),
  ],
};

// Returns the floor index for a given integer floor level,
// defaulting to 0 (Ground) if not found.
int floorIndexFor(String building, int level) {
  final floors = buildingFloorPlans[building];
  if (floors == null) return 0;
  final idx = floors.indexWhere((f) => f.level == level);
  return idx < 0 ? 0 : idx;
}
