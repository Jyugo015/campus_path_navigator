import 'dart:io';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../app_theme.dart';
import '../models/location.dart';
import '../services/cloudinary_service.dart';
import '../services/location_service.dart';
import '../services/poi_service.dart';

class AddLocationScreen extends StatefulWidget {
  // When non-null, the screen is in EDIT mode and pre-fills this location.
  final CampusLocation? editLocation;
  const AddLocationScreen({super.key, this.editLocation});

  @override
  State<AddLocationScreen> createState() => _AddLocationScreenState();
}

class _AddLocationScreenState extends State<AddLocationScreen> {
  final _nameController = TextEditingController();
  final _descController = TextEditingController();
  final _buildingController = TextEditingController();
  final _floorLabelController = TextEditingController();
  final _latController = TextEditingController();
  final _lonController = TextEditingController();

  LocationCategory _category = LocationCategory.buildings;
  int _floor = 0;
  bool _isIndoor = false;
  bool _isAccessible = true;

  bool _gpsBusy = false;
  bool _saving = false;
  String? _error;

  // Image state
  String? _imageUrl;       // existing / uploaded Cloudinary URL
  XFile? _pickedImage;     // newly picked local file (not yet uploaded)
  bool _uploadingImage = false;

  bool get _isEdit => widget.editLocation != null;

  @override
  void initState() {
    super.initState();
    final e = widget.editLocation;
    if (e != null) {
      // Pre-fill from the location being edited.
      _nameController.text = e.name;
      _descController.text = e.description;
      _buildingController.text = e.building;
      _floorLabelController.text = e.floorLabel;
      _latController.text = e.latitude.toStringAsFixed(6);
      _lonController.text = e.longitude.toStringAsFixed(6);
      _category = e.category;
      _floor = e.floor;
      _isIndoor = e.isIndoor;
      _isAccessible = e.isAccessible;
      _imageUrl = e.imageUrl;
    } else {
      // New location — auto-fill coordinates from current GPS.
      _useCurrentGps();
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    _descController.dispose();
    _buildingController.dispose();
    _floorLabelController.dispose();
    _latController.dispose();
    _lonController.dispose();
    super.dispose();
  }

  Future<void> _useCurrentGps() async {
    setState(() => _gpsBusy = true);
    final pos = await LocationService.getPosition();
    if (mounted) {
      setState(() {
        if (pos != null) {
          _latController.text = pos.lat.toStringAsFixed(6);
          _lonController.text = pos.lon.toStringAsFixed(6);
        }
        _gpsBusy = false;
      });
    }
  }

  Future<void> _pickImage(ImageSource source) async {
    try {
      final picker = ImagePicker();
      final picked = await picker.pickImage(
        source: source,
        maxWidth: 1280,
        imageQuality: 80,
      );
      if (picked != null && mounted) {
        setState(() {
          _pickedImage = picked;
          _error = null;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _error = 'Could not open image picker.');
    }
  }

  void _showImageSourceSheet() {
    showModalBottomSheet(
      context: context,
      builder: (_) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: const Text('Choose from gallery'),
              onTap: () {
                Navigator.pop(context);
                _pickImage(ImageSource.gallery);
              },
            ),
            ListTile(
              leading: const Icon(Icons.camera_alt_outlined),
              title: const Text('Take a photo'),
              onTap: () {
                Navigator.pop(context);
                _pickImage(ImageSource.camera);
              },
            ),
            if (_pickedImage != null || _imageUrl != null)
              ListTile(
                leading: const Icon(Icons.delete_outline,
                    color: AppTheme.danger),
                title: const Text('Remove image',
                    style: TextStyle(color: AppTheme.danger)),
                onTap: () {
                  Navigator.pop(context);
                  setState(() {
                    _pickedImage = null;
                    _imageUrl = null;
                  });
                },
              ),
          ],
        ),
      ),
    );
  }

  Future<void> _save() async {
    final name = _nameController.text.trim();
    if (name.isEmpty) {
      setState(() => _error = 'Please enter a location name.');
      return;
    }

    final lat = double.tryParse(_latController.text.trim());
    final lon = double.tryParse(_lonController.text.trim());
    if (lat == null || lon == null) {
      setState(() => _error = 'Please enter valid latitude and longitude.');
      return;
    }

    setState(() {
      _saving = true;
      _error = null;
    });

    // Upload a newly-picked image to Cloudinary first (if any).
    var finalImageUrl = _imageUrl;
    if (_pickedImage != null) {
      if (!CloudinaryService.isConfigured) {
        setState(() {
          _saving = false;
          _error = 'Image upload not set up yet (Cloudinary config missing).';
        });
        return;
      }
      try {
        setState(() => _uploadingImage = true);
        finalImageUrl = await CloudinaryService.uploadImage(_pickedImage!.path);
      } catch (_) {
        if (mounted) {
          setState(() {
            _saving = false;
            _uploadingImage = false;
            _error = 'Image upload failed. Check your connection.';
          });
        }
        return;
      } finally {
        if (mounted) setState(() => _uploadingImage = false);
      }
    }

    // Keep the same id when editing; generate a new one when adding.
    final id = _isEdit
        ? widget.editLocation!.id
        : '${name.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), '_').replaceAll(RegExp(r'^_|_$'), '')}_${DateTime.now().millisecondsSinceEpoch}';

    final loc = CampusLocation(
      id: id,
      name: name,
      description: _descController.text.trim().isEmpty
          ? '$name — ${_category.label}'
          : _descController.text.trim(),
      category: _category,
        campusGroup: widget.editLocation?.campusGroup ?? '',
        isOffCampus: widget.editLocation?.isOffCampus ?? false,
        accessNotes: widget.editLocation?.accessNotes ?? '',
        sourceUrl: widget.editLocation?.sourceUrl ?? '',
        accessibilityVerified: widget.editLocation?.accessibilityVerified ?? true,
      building: _buildingController.text.trim().isEmpty
          ? 'UM Campus'
          : _buildingController.text.trim(),
      floorLabel: _floorLabelController.text.trim().isEmpty
          ? (_floor == 0 ? 'Ground Floor' : 'Level $_floor')
          : _floorLabelController.text.trim(),
      floor: _floor,
      distanceMeters: 0,
      walkMinutes: 0,
      isIndoor: _isIndoor,
      isAccessible: _isAccessible,
      latitude: lat,
      longitude: lon,
      imageUrl: finalImageUrl,
    );

    try {
      await PoiService.add(loc); // set() overwrites when id already exists
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('${loc.name} ${_isEdit ? 'updated' : 'saved'}!'),
            backgroundColor: AppTheme.success,
          ),
        );
        Navigator.pop(context, true);
      }
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'Save failed. Check your connection.');
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        backgroundColor: AppTheme.primaryNavy,
        foregroundColor: Colors.white,
        title: Text(_isEdit ? 'Edit Location' : 'Add Location',
            style: const TextStyle(fontWeight: FontWeight.w700)),
        elevation: 0,
        actions: [
          TextButton(
            onPressed: _saving ? null : _save,
            child: _saving
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                        color: Colors.white, strokeWidth: 2))
                : const Text('Save',
                    style: TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w700,
                        fontSize: 16)),
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Image picker
            _sectionLabel('Photo (optional)'),
            const SizedBox(height: 8),
            _ImagePickerBox(
              pickedPath: _pickedImage?.path,
              existingUrl: _imageUrl,
              uploading: _uploadingImage,
              onTap: _showImageSourceSheet,
            ),
            const SizedBox(height: 20),

            // Name
            _sectionLabel('Location Name *'),
            const SizedBox(height: 8),
            TextField(
              controller: _nameController,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(
                hintText: 'e.g. Programming Lab 3',
                prefixIcon:
                    Icon(Icons.place_outlined, color: AppTheme.textSecondary),
              ),
            ),
            const SizedBox(height: 20),

            // Description
            _sectionLabel('Description (optional)'),
            const SizedBox(height: 8),
            TextField(
              controller: _descController,
              decoration: const InputDecoration(
                hintText: 'e.g. General computing lab, Block B',
                prefixIcon:
                    Icon(Icons.notes_outlined, color: AppTheme.textSecondary),
              ),
            ),
            const SizedBox(height: 20),

            // Coordinates
            _sectionLabel('Coordinates *'),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _latController,
                    keyboardType: const TextInputType.numberWithOptions(
                        decimal: true, signed: true),
                    decoration: const InputDecoration(
                      labelText: 'Latitude',
                      hintText: '3.12842',
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: TextField(
                    controller: _lonController,
                    keyboardType: const TextInputType.numberWithOptions(
                        decimal: true, signed: true),
                    decoration: const InputDecoration(
                      labelText: 'Longitude',
                      hintText: '101.65034',
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            // Use current GPS button
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: _gpsBusy ? null : _useCurrentGps,
                icon: _gpsBusy
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2))
                    : const Icon(Icons.my_location, size: 18),
                label: Text(_gpsBusy ? 'Getting GPS…' : 'Use my current location'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppTheme.primaryNavy,
                  side: const BorderSide(color: AppTheme.primaryNavy),
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12)),
                ),
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'Tip: long-press a spot in Google Maps to copy its coordinates.',
              style: TextStyle(
                  color: AppTheme.textSecondary.withValues(alpha: 0.8),
                  fontSize: 11),
            ),
            const SizedBox(height: 20),

            // Category
            _sectionLabel('Category'),
            const SizedBox(height: 8),
            _CategoryGrid(
              selected: _category,
              onChanged: (c) => setState(() => _category = c),
            ),
            const SizedBox(height: 20),

            // Building
            _sectionLabel('Building'),
            const SizedBox(height: 8),
            TextField(
              controller: _buildingController,
              decoration: const InputDecoration(
                hintText: 'e.g. Block A, FCSIT',
                prefixIcon: Icon(Icons.apartment_outlined,
                    color: AppTheme.textSecondary),
              ),
            ),
            const SizedBox(height: 20),

            // Floor
            _sectionLabel('Floor'),
            const SizedBox(height: 8),
            Row(
              children: [
                _FloorButton(
                    label: '−',
                    onTap: () =>
                        setState(() => _floor = (_floor - 1).clamp(-2, 20))),
                const SizedBox(width: 16),
                Container(
                  width: 60,
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  decoration: BoxDecoration(
                    color: AppTheme.chipBackground,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    _floor == 0 ? 'G' : '$_floor',
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: AppTheme.primaryNavy,
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                const SizedBox(width: 16),
                _FloorButton(
                    label: '+',
                    onTap: () =>
                        setState(() => _floor = (_floor + 1).clamp(-2, 20))),
                const SizedBox(width: 20),
                Expanded(
                  child: TextField(
                    controller: _floorLabelController,
                    decoration: const InputDecoration(
                      hintText: 'Label (e.g. Level 2)',
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 20),

            // Toggles
            _sectionLabel('Options'),
            const SizedBox(height: 8),
            _ToggleTile(
              icon: Icons.home_outlined,
              label: 'Indoor location',
              value: _isIndoor,
              onChanged: (v) => setState(() => _isIndoor = v),
            ),
            _ToggleTile(
              icon: Icons.accessible_outlined,
              label: 'Wheelchair accessible',
              value: _isAccessible,
              onChanged: (v) => setState(() => _isAccessible = v),
            ),

            // Error
            if (_error != null) ...[
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppTheme.danger.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(10),
                  border:
                      Border.all(color: AppTheme.danger.withValues(alpha: 0.3)),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.error_outline,
                        color: AppTheme.danger, size: 16),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(_error!,
                          style: const TextStyle(
                              color: AppTheme.danger, fontSize: 13)),
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 32),
          ],
        ),
      ),
    );
  }

  Widget _sectionLabel(String text) => Text(
        text,
        style: const TextStyle(
          color: AppTheme.textPrimary,
          fontSize: 13,
          fontWeight: FontWeight.w700,
        ),
      );
}

// ── Sub-widgets ───────────────────────────────────────────────────────────────

class _ImagePickerBox extends StatelessWidget {
  final String? pickedPath;   // local file path of a freshly picked image
  final String? existingUrl;  // already-uploaded Cloudinary URL
  final bool uploading;
  final VoidCallback onTap;

  const _ImagePickerBox({
    required this.pickedPath,
    required this.existingUrl,
    required this.uploading,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final hasImage = pickedPath != null || existingUrl != null;
    return GestureDetector(
      onTap: uploading ? null : onTap,
      child: Container(
        height: 170,
        width: double.infinity,
        decoration: BoxDecoration(
          color: AppTheme.chipBackground,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
              color: const Color(0xFFEEF2FF), width: 1.5),
        ),
        clipBehavior: Clip.antiAlias,
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (pickedPath != null)
              Image(
                image: _fileImage(pickedPath!),
                fit: BoxFit.cover,
              )
            else if (existingUrl != null)
              Image.network(existingUrl!, fit: BoxFit.cover,
                  errorBuilder: (_, e, s) => _placeholder())
            else
              _placeholder(),

            if (uploading)
              Container(
                color: Colors.black.withValues(alpha: 0.4),
                child: const Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      CircularProgressIndicator(color: Colors.white),
                      SizedBox(height: 10),
                      Text('Uploading…',
                          style: TextStyle(color: Colors.white)),
                    ],
                  ),
                ),
              ),

            // Edit overlay icon when an image exists
            if (hasImage && !uploading)
              Positioned(
                right: 10,
                bottom: 10,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                      horizontal: 10, vertical: 6),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.55),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.edit, color: Colors.white, size: 14),
                      SizedBox(width: 4),
                      Text('Change',
                          style: TextStyle(
                              color: Colors.white, fontSize: 12)),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  ImageProvider _fileImage(String path) {
    // Avoid importing dart:io at top-level; FileImage works on mobile.
    return FileImage(File(path));
  }

  Widget _placeholder() => Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.add_a_photo_outlined,
                size: 36, color: AppTheme.textSecondary.withValues(alpha: 0.6)),
            const SizedBox(height: 8),
            Text('Tap to add a photo',
                style: TextStyle(
                    color: AppTheme.textSecondary.withValues(alpha: 0.8),
                    fontSize: 13)),
          ],
        ),
      );
}

class _CategoryGrid extends StatelessWidget {
  final LocationCategory selected;
  final ValueChanged<LocationCategory> onChanged;
  const _CategoryGrid({required this.selected, required this.onChanged});

  static const _items = [
    (LocationCategory.buildings, Icons.apartment_outlined),
    (LocationCategory.fsktm, Icons.science_outlined),
    (LocationCategory.cafeterias, Icons.restaurant_outlined),
    (LocationCategory.facilities, Icons.local_library_outlined),
    (LocationCategory.accommodation, Icons.hotel_outlined),
    (LocationCategory.parking, Icons.local_parking_outlined),
  ];

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: _items.map((item) {
        final isSelected = selected == item.$1;
        return GestureDetector(
          onTap: () => onChanged(item.$1),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color:
                  isSelected ? AppTheme.primaryNavy : AppTheme.chipBackground,
              borderRadius: BorderRadius.circular(20),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(item.$2,
                    size: 14,
                    color:
                        isSelected ? Colors.white : AppTheme.textSecondary),
                const SizedBox(width: 6),
                Text(
                  item.$1.label,
                  style: TextStyle(
                    color: isSelected ? Colors.white : AppTheme.textPrimary,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
        );
      }).toList(),
    );
  }
}

class _FloorButton extends StatelessWidget {
  final String label;
  final VoidCallback onTap;
  const _FloorButton({required this.label, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 44,
        height: 44,
        decoration: BoxDecoration(
          color: AppTheme.primaryNavy,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Center(
          child: Text(label,
              style: const TextStyle(
                  color: Colors.white,
                  fontSize: 22,
                  fontWeight: FontWeight.w700)),
        ),
      ),
    );
  }
}

class _ToggleTile extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool value;
  final ValueChanged<bool> onChanged;
  const _ToggleTile(
      {required this.icon,
      required this.label,
      required this.value,
      required this.onChanged});

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
      decoration: BoxDecoration(
        color: AppTheme.chipBackground,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          Icon(icon, color: AppTheme.textSecondary, size: 18),
          const SizedBox(width: 12),
          Expanded(
            child: Text(label,
                style: const TextStyle(
                    color: AppTheme.textPrimary, fontSize: 14)),
          ),
          Switch(
            value: value,
            onChanged: onChanged,
            activeThumbColor: AppTheme.primaryNavy,
          ),
        ],
      ),
    );
  }
}
