import 'dart:io';

import 'package:firebase_auth/firebase_auth.dart' show FirebaseAuthException;
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../app_theme.dart';
import '../services/auth_service.dart';
import '../services/cloudinary_service.dart';

// UM faculties offered in the faculty dropdown.
const List<String> _faculties = [
  'Faculty of Computer Science & IT',
  'Faculty of Engineering',
  'Faculty of Science',
  'Faculty of Business & Economics',
  'Faculty of Arts & Social Sciences',
  'Faculty of Languages & Linguistics',
  'Faculty of Medicine',
  'Faculty of Education',
  'Faculty of Law',
  'Faculty of Built Environment',
  'Faculty of Dentistry',
  'Faculty of Pharmacy',
];

class EditProfileScreen extends StatefulWidget {
  final AppUser profile;

  const EditProfileScreen({super.key, required this.profile});

  @override
  State<EditProfileScreen> createState() => _EditProfileScreenState();
}

class _EditProfileScreenState extends State<EditProfileScreen> {
  late final TextEditingController _nameController;
  final _currentPwController = TextEditingController();
  final _newPwController = TextEditingController();
  final _confirmPwController = TextEditingController();

  String? _faculty;
  XFile? _pickedImage;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _nameController =
        TextEditingController(text: widget.profile.displayName ?? '');
    _faculty = _faculties.contains(widget.profile.faculty)
        ? widget.profile.faculty
        : null;
  }

  @override
  void dispose() {
    _nameController.dispose();
    _currentPwController.dispose();
    _newPwController.dispose();
    _confirmPwController.dispose();
    super.dispose();
  }

  Future<void> _pickImage(ImageSource source) async {
    try {
      final picked = await ImagePicker().pickImage(
        source: source,
        maxWidth: 1280,
        imageQuality: 80,
      );
      if (picked != null && mounted) {
        setState(() => _pickedImage = picked);
      }
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'Could not open the image picker.');
      }
    }
  }

  void _showImageSourceSheet() {
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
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
              leading: const Icon(Icons.photo_camera_outlined),
              title: const Text('Take a photo'),
              onTap: () {
                Navigator.pop(context);
                _pickImage(ImageSource.camera);
              },
            ),
          ],
        ),
      ),
    );
  }

  // Validates the optional password section. Returns an error string, or null.
  String? _validatePasswordFields() {
    final current = _currentPwController.text;
    final next = _newPwController.text;
    final confirm = _confirmPwController.text;
    final anyFilled =
        current.isNotEmpty || next.isNotEmpty || confirm.isNotEmpty;
    if (!anyFilled) return null; // password change not requested
    if (current.isEmpty) return 'Enter your current password.';
    if (next.length < 6) {
      return 'New password must be at least 6 characters.';
    }
    if (next != confirm) return 'New passwords do not match.';
    return null;
  }

  bool get _wantsPasswordChange =>
      _currentPwController.text.isNotEmpty ||
      _newPwController.text.isNotEmpty ||
      _confirmPwController.text.isNotEmpty;

  Future<void> _save() async {
    final pwError = _validatePasswordFields();
    if (pwError != null) {
      setState(() => _error = pwError);
      return;
    }

    setState(() {
      _saving = true;
      _error = null;
    });

    // Upload a newly-picked photo to Cloudinary first (if any).
    String? photoUrl;
    if (_pickedImage != null) {
      try {
        photoUrl = await CloudinaryService.uploadImage(_pickedImage!.path);
      } catch (_) {
        if (mounted) {
          setState(() {
            _saving = false;
            _error = 'Photo upload failed. Check your connection.';
          });
        }
        return;
      }
    }

    // Save profile fields.
    try {
      await AuthService.updateProfile(
        displayName: _nameController.text,
        faculty: _faculty,
        photoUrl: photoUrl,
      );
    } catch (_) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = 'Could not save profile. Try again.';
        });
      }
      return;
    }

    // Optionally change the password.
    if (_wantsPasswordChange) {
      try {
        await AuthService.changePassword(
          _currentPwController.text,
          _newPwController.text,
        );
      } on FirebaseAuthException catch (e) {
        if (mounted) {
          setState(() {
            _saving = false;
            _error = (e.code == 'wrong-password' ||
                    e.code == 'invalid-credential')
                ? 'Profile saved, but the current password is incorrect.'
                : 'Profile saved, but password change failed (${e.code}).';
          });
        }
        return;
      }
    }

    if (mounted) {
      Navigator.pop(context);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Profile updated'),
          backgroundColor: AppTheme.success,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final profile = widget.profile;

    return Scaffold(
      backgroundColor: AppTheme.backgroundLight,
      appBar: AppBar(
        backgroundColor: AppTheme.backgroundLight,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: AppTheme.textPrimary),
          onPressed: () => Navigator.pop(context),
        ),
        title: const Text(
          'Edit Profile',
          style: TextStyle(
            color: AppTheme.primaryNavy,
            fontSize: 18,
            fontWeight: FontWeight.w800,
          ),
        ),
        centerTitle: true,
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // ── Avatar with camera badge ─────────────────────────────────
              Center(
                child: GestureDetector(
                  onTap: _showImageSourceSheet,
                  child: Stack(
                    children: [
                      CircleAvatar(
                        radius: 48,
                        backgroundColor: AppTheme.chipBackground,
                        backgroundImage: _pickedImage != null
                            ? FileImage(File(_pickedImage!.path))
                            : (profile.photoUrl != null
                                ? NetworkImage(profile.photoUrl!)
                                : null) as ImageProvider?,
                        child:
                            (_pickedImage == null && profile.photoUrl == null)
                                ? const Icon(Icons.person,
                                    size: 52, color: AppTheme.primaryNavy)
                                : null,
                      ),
                      Positioned(
                        bottom: 0,
                        right: 0,
                        child: Container(
                          width: 30,
                          height: 30,
                          decoration: BoxDecoration(
                            color: AppTheme.primaryNavy,
                            shape: BoxShape.circle,
                            border: Border.all(color: Colors.white, width: 2),
                          ),
                          child: const Icon(Icons.photo_camera,
                              color: Colors.white, size: 15),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 24),

              // ── Read-only account info ───────────────────────────────────
              _sectionLabel('ACCOUNT (READ-ONLY)'),
              const SizedBox(height: 8),
              _readOnlyField(label: 'UM ID', value: profile.umId),
              const SizedBox(height: 10),
              _readOnlyField(label: 'Role', value: profile.role),
              const SizedBox(height: 24),

              // ── Editable fields ──────────────────────────────────────────
              _sectionLabel('PROFILE'),
              const SizedBox(height: 8),
              TextField(
                controller: _nameController,
                textCapitalization: TextCapitalization.words,
                decoration: _inputDecoration(
                  label: 'Display Name',
                  icon: Icons.badge_outlined,
                ),
              ),
              const SizedBox(height: 14),
              DropdownButtonFormField<String>(
                initialValue: _faculty,
                isExpanded: true,
                decoration: _inputDecoration(
                  label: 'Faculty',
                  icon: Icons.school_outlined,
                ),
                items: _faculties
                    .map((f) => DropdownMenuItem(
                          value: f,
                          child: Text(f,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 14)),
                        ))
                    .toList(),
                onChanged: (v) => setState(() => _faculty = v),
              ),
              const SizedBox(height: 24),

              // ── Change password (optional) ───────────────────────────────
              _sectionLabel('CHANGE PASSWORD (OPTIONAL)'),
              const SizedBox(height: 8),
              TextField(
                controller: _currentPwController,
                obscureText: true,
                decoration: _inputDecoration(
                  label: 'Current Password',
                  icon: Icons.lock_outline,
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _newPwController,
                obscureText: true,
                decoration: _inputDecoration(
                  label: 'New Password (min 6 characters)',
                  icon: Icons.lock_reset_outlined,
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _confirmPwController,
                obscureText: true,
                decoration: _inputDecoration(
                  label: 'Confirm New Password',
                  icon: Icons.lock_reset_outlined,
                ),
              ),

              // ── Error message ────────────────────────────────────────────
              if (_error != null) ...[
                const SizedBox(height: 14),
                Container(
                  width: double.infinity,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  decoration: BoxDecoration(
                    color: AppTheme.danger.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    _error!,
                    style: const TextStyle(
                        color: AppTheme.danger, fontSize: 13),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),

      // ── Save button (fixed bottom) ─────────────────────────────────────────
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
          child: ElevatedButton(
            onPressed: _saving ? null : _save,
            style: ElevatedButton.styleFrom(
              backgroundColor: AppTheme.primaryNavy,
              foregroundColor: Colors.white,
              minimumSize: const Size(double.infinity, 54),
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16)),
            ),
            child: _saving
                ? const SizedBox(
                    width: 22,
                    height: 22,
                    child: CircularProgressIndicator(
                        color: Colors.white, strokeWidth: 2.5),
                  )
                : const Text(
                    'Save Changes',
                    style:
                        TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                  ),
          ),
        ),
      ),
    );
  }

  // ── Small builders ───────────────────────────────────────────────────────

  Widget _sectionLabel(String text) => Text(
        text,
        style: const TextStyle(
          color: AppTheme.textSecondary,
          fontSize: 11,
          fontWeight: FontWeight.w700,
          letterSpacing: 1.2,
        ),
      );

  InputDecoration _inputDecoration(
          {required String label, required IconData icon}) =>
      InputDecoration(
        labelText: label,
        prefixIcon: Icon(icon, size: 20, color: AppTheme.textSecondary),
        filled: true,
        fillColor: Colors.white,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide.none,
        ),
      );

  Widget _readOnlyField({required String label, required String value}) =>
      Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        decoration: BoxDecoration(
          color: const Color(0xFFF1F5F9),
          borderRadius: BorderRadius.circular(14),
        ),
        child: Row(
          children: [
            const Icon(Icons.lock, size: 16, color: AppTheme.textSecondary),
            const SizedBox(width: 12),
            Text('$label: ',
                style: const TextStyle(
                    color: AppTheme.textSecondary, fontSize: 14)),
            Expanded(
              child: Text(
                value,
                style: const TextStyle(
                  color: AppTheme.textPrimary,
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                ),
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
      );
}
