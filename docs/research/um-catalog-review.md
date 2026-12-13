# UM catalog review — 29 October 2026

119 new places: 15 buildings, 12 accommodation sites, 23 cafeterias, 69 parking areas.
Existing KK1/KK8/KK10 and FSKTM parking remain under their original IDs.

## Sources
- https://www.um.edu.my/faculties
- https://www.um.edu.my/campus-map
- https://hep.um.edu.my/accommodation
- https://study.um.edu.my/doc/brochures/PG%202024.pdf (off-campus accommodation)
- https://sustainability.um.edu.my/healthy-and-sustainable-food-um (cafeteria locations; vendor lease dates are historical, not proof of current opening hours)
- https://fsktm.um.edu.my/facilities-a (student parking behind Block A; front parking reserved for staff/visitors)
- https://inpuma.um.edu.my/contact-us (INPUMA Level 5, KPPI; one building destination with search alias)
- https://www.openstreetmap.org/copyright (map data © OpenStreetMap contributors, Open Database License)

The per-place OSM URLs and coordinates are in um-poi-manifest.json. Points are named map nodes or averaged polygon vertices, NOT verified entrances. Parking polygons were selected inside OSM's UM boundary (relation 4046604); adjacent hotel/commercial parking was excluded. This is coverage of mapped parking, not an assertion that every campus parking area is surveyed. Unnamed parking has a descriptive nearest-building label and a stable ID suffix; this does not imply ownership by that building.

## Pending verification
- KK6 and KK13 Nurich Cafe coordinates were supplied by the user on 29 October 2026 and applied exactly.
- Other new destinations need on-site entrance verification. Food outlets may have changed operators. No opening hours or current occupancy is asserted.
- Parking marked private/permit/designated retains an explicit restriction; missing user eligibility stays unconfirmed. These tags do not establish that students can park there.
- New wheelchair accessibility is unknown, not asserted inaccessible.
- Buildings are outdoor destinations. No invented indoor navigation graph was added.
- KK13, International House and Japan Apartment are marked off-campus.
- KK10 previously used a bus-stop coordinate (3.1296020, 101.6504024); corrected to mapped college centre (3.1311840, 101.6505740). Cloud correction is conditional on the exact old coordinate pair so manual edits survive.

## Classification
Building / FSKTM / Cafeteria / Parking / Facilities / Accommodation, plus All.
FSKTM parking and food places match both their functional filter and FSKTM. All merges on stable ID. Legacy Firestore category strings remain readable. Original indoor IDs are preserved.

## Validation
- Catalog, startup, room matcher and indoor graph tests passed (40 tests, including the final user-confirmed cafe coordinates).
- Analyzer: no errors; two existing style hints in building_detail_screen.dart and one existing unused test import.
- Android debug APK build blocked by Gradle `Unable to establish loopback connection`, including with IPv4 forced. Native launch changes require a device build check; iOS cannot be built on this Windows host.
