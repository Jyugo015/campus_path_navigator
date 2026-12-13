enum TravelMode {
  walk('Walk', 'walking', 25, 5),
  drive('Drive', 'driving-traffic', 100, 15);

  final String label;
  final String profile;
  final double refreshDistance;
  final int refreshSeconds;
  const TravelMode(
    this.label,
    this.profile,
    this.refreshDistance,
    this.refreshSeconds,
  );
}
