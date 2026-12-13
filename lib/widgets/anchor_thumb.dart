import 'package:flutter/material.dart';

import '../app_theme.dart';
import '../data/anchor_photos.dart';
import '../models/indoor_graph.dart';

/// Leading widget for a start-point row: the anchor's photo when one has been
/// taken, otherwise the type icon.
///
/// Tapping the photo opens it full screen — deliberately a separate gesture
/// from tapping the row, which selects the anchor. Users need to inspect the
/// picture before committing, because a wrong pick starts the route on the
/// wrong floor.
class AnchorThumb extends StatelessWidget {
  final IndoorNode node;
  final Color tint;

  /// Overrides the [kAnchorPhotos] lookup. Tests use this to exercise the
  /// photo branch without depending on which photos have been shot yet.
  final String? photoAsset;

  const AnchorThumb({
    super.key,
    required this.node,
    this.tint = AppTheme.primaryNavy,
    this.photoAsset,
  });

  IconData get _icon => switch (node.type) {
        NodeType.entrance => Icons.door_front_door_outlined,
        NodeType.stairs => Icons.stairs_outlined,
        NodeType.elevator => Icons.elevator_outlined,
        _ => Icons.qr_code_2,
      };

  @override
  Widget build(BuildContext context) {
    final photo = photoAsset ?? anchorPhotoFor(node);
    if (photo == null) return Icon(_icon, color: tint);

    return GestureDetector(
      onTap: () => Navigator.of(context).push(MaterialPageRoute(
        builder: (_) =>
            _AnchorPhotoScreen(asset: photo, title: node.name ?? node.id),
      )),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(8),
        child: SizedBox(
          width: 56,
          height: 56,
          child: Image.asset(
            photo,
            fit: BoxFit.cover,
            // The table may name a photo that hasn't been shot yet; degrade to
            // the icon rather than showing a broken box.
            errorBuilder: (context, error, stack) => Container(
              color: AppTheme.chipBackground,
              child: Icon(_icon, color: tint),
            ),
          ),
        ),
      ),
    );
  }
}

/// Full-screen, pinch-zoomable view of one anchor photo.
class _AnchorPhotoScreen extends StatelessWidget {
  final String asset;
  final String title;

  const _AnchorPhotoScreen({required this.asset, required this.title});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        // Pinned rather than inherited: this viewer is black whatever the
        // app bar theme happens to be.
        title: Text(title,
            style: const TextStyle(fontSize: 15, color: Colors.white)),
      ),
      body: Center(
        child: InteractiveViewer(
          minScale: 1,
          maxScale: 4,
          child: Image.asset(asset, fit: BoxFit.contain),
        ),
      ),
    );
  }
}
