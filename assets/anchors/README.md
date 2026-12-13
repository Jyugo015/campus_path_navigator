# Anchor photos

Photos of the places a user can pick as their starting point in AR: stairwells,
entrances and lifts.

"West Stairwell, Level 1" is meaningless to someone standing in front of an
unlabelled stairwell, and picking the wrong one starts the route on the wrong
floor. Rooms have door signs — stairwells don't, so a photo is the only
reliable way to tell them apart.

## Adding one

1. Shoot it the way you'd see it walking up, including any nearby door sign.
2. Resize to about 800 px wide, under ~150 KB.
3. Save as `<node id>.jpg` in this folder, and rebuild.

That's it — there's no list to update. The filename *is* the registration:
`lib/data/anchor_photos.dart` reads this folder from the asset manifest at
startup. `.jpeg` and `.png` work too.

Anchors without a photo just show a type icon, so add them a few at a time.

## What's left to shoot

```bash
flutter test test/anchor_photo_coverage_test.dart
```

Prints a per-building ✓/✗ checklist. It reads the graph and this folder, so
new anchors added in the map editor show up on their own — unlike the
hand-written list this replaced, which missed Block B's North/South entrances.

`flutter test` also fails if a filename here matches no anchor node id. That's
the only way to catch a typo, since a misnamed file is otherwise completely
silent — it already caught a `bb_2_n1..jpg`.

**Start with Block A's three ground-floor stairwells** (`ba_stairs_ctr_g`,
`ba_stairs_w_g`, `ba_stairs_e_g`) — those are the ones users genuinely cannot
tell apart.

This folder is registered wholesale in `pubspec.yaml`, so new files are picked
up on the next build without touching it.
