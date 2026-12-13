enum LocationCategory {
  buildings,
  fsktm,
  cafeterias,
  parking,
  facilities,
  accommodation,
}

extension LocationCategoryExt on LocationCategory {
  String get label {
    switch (this) {
      case LocationCategory.buildings:
        return 'Building';
      case LocationCategory.fsktm:
        return 'FSKTM';
      case LocationCategory.cafeterias:
        return 'Cafeteria';
      case LocationCategory.accommodation:
        return 'Accommodation';
      case LocationCategory.facilities:
        return 'Facilities';
      case LocationCategory.parking:
        return 'Parking';
    }
  }

  static LocationCategory fromString(String value) {
    if (value == 'laboratories') return LocationCategory.fsktm;
    if (value == 'administrative') return LocationCategory.buildings;
    return LocationCategory.values.firstWhere(
      (e) => e.name == value,
      orElse: () => LocationCategory.buildings,
    );
  }
}

class CampusLocation {
  final String id;
  final String name;
  final String description;
  final LocationCategory _category;
  final String campusGroup;
  final bool isOffCampus;
  final String _accessNotes;
  String get accessNotes => _accessNotes.isNotEmpty ? _accessNotes :
      (id == 'parking_fcsit' ? 'Student parking is provided behind Block A. Front spaces are reserved for staff and visitors; follow posted signs.' : '');
  final String sourceUrl;

  bool get belongsToFsktm =>
      campusGroup == 'fsktm' ||
      const ['FCSIT', 'FSKTM'].contains(building) ||
      id.startsWith('ba_') ||
      id.startsWith('bb_') ||
      const [
        'fcsit_main',
        'block_a',
        'block_b',
        'micro_lab_1',
        'lecture_hall_1',
        'admin_office',
      ].contains(id);

  LocationCategory get category {
    if (_category == LocationCategory.parking ||
        _category == LocationCategory.cafeterias) {
      return _category;
    }
    if (belongsToFsktm) return LocationCategory.fsktm;
    if (RegExp(r'^kk\d+$').hasMatch(id)) return LocationCategory.accommodation;
    return _category;
  }

  bool matchesCategory(LocationCategory? filter) =>
      filter == null ||
      category == filter ||
      (filter == LocationCategory.fsktm && belongsToFsktm);
  final String building;
  final String floorLabel;
  final int floor;
  final int distanceMeters;
  final int walkMinutes;
  final bool isIndoor;
  final bool isAccessible;
  final bool accessibilityVerified;
  final double latitude;
  final double longitude;
  final String? imageUrl; // Cloudinary image link (nullable)
  final List<String> keywords; // Alternate names / spellings for search

  const CampusLocation({
    required this.id,
    required this.name,
    required this.description,
    required LocationCategory category,
    required this.building,
    required this.floorLabel,
    required this.floor,
    required this.distanceMeters,
    required this.walkMinutes,
    required this.isIndoor,
    required this.isAccessible,
    required this.latitude,
    required this.longitude,
    this.imageUrl,
    this.keywords = const [],
    this.campusGroup = '',
    this.isOffCampus = false,
    String accessNotes = '',
    this.sourceUrl = '',
    this.accessibilityVerified = true,
  }) : _category = category, _accessNotes = accessNotes;

  // ── Firestore serialization ─────────────────────────────────────────────────

  Map<String, dynamic> toMap() => {
    'name': name,
    'description': description,
    'category': category.name,
    'building': building,
    'floorLabel': floorLabel,
    'floor': floor,
    'isIndoor': isIndoor,
    'isAccessible': isAccessible,
    'accessibilityVerified': accessibilityVerified,
    'latitude': latitude,
    'longitude': longitude,
    'imageUrl': imageUrl,
    'keywords': keywords,
    'campusGroup': campusGroup,
    'isOffCampus': isOffCampus,
    'accessNotes': accessNotes,
    'sourceUrl': sourceUrl,
  };

  factory CampusLocation.fromMap(String id, Map<String, dynamic> map) =>
      CampusLocation(
        id: id,
        name: map['name'] as String? ?? '',
        description: map['description'] as String? ?? '',
        category: LocationCategoryExt.fromString(
          map['category'] as String? ?? 'buildings',
        ),
        building: map['building'] as String? ?? '',
        floorLabel: map['floorLabel'] as String? ?? '',
        floor: (map['floor'] as num?)?.toInt() ?? 0,
        distanceMeters: 0, // always computed at runtime
        walkMinutes: 0,
        isIndoor: map['isIndoor'] as bool? ?? false,
        isAccessible: map['isAccessible'] as bool? ?? true,
        accessibilityVerified: map['accessibilityVerified'] as bool? ?? true,
        latitude: (map['latitude'] as num?)?.toDouble() ?? 0,
        longitude: (map['longitude'] as num?)?.toDouble() ?? 0,
        imageUrl: map['imageUrl'] as String?,
        campusGroup: map['campusGroup'] as String? ?? '',
        isOffCampus: map['isOffCampus'] as bool? ?? false,
        accessNotes: map['accessNotes'] as String? ?? '',
        sourceUrl: map['sourceUrl'] as String? ?? '',
        keywords:
            (map['keywords'] as List?)?.map((e) => e.toString()).toList() ??
            const [],
      );

  // Returns a copy with some fields replaced.
  CampusLocation copyWith({String? imageUrl}) => CampusLocation(
    id: id,
    name: name,
    description: description,
    category: category,
    building: building,
    floorLabel: floorLabel,
    floor: floor,
    distanceMeters: distanceMeters,
    walkMinutes: walkMinutes,
    isIndoor: isIndoor,
    isAccessible: isAccessible,
    accessibilityVerified: accessibilityVerified,
    latitude: latitude,
    longitude: longitude,
    imageUrl: imageUrl ?? this.imageUrl,
    keywords: keywords,
    campusGroup: campusGroup,
    isOffCampus: isOffCampus,
    accessNotes: accessNotes,
    sourceUrl: sourceUrl,
  );
}
