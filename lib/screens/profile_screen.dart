import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:package_info_plus/package_info_plus.dart';

import '../app_theme.dart';
import '../services/auth_service.dart';
import '../services/navigation_settings.dart';
import 'app_information_screen.dart';
import 'edit_profile_screen.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  bool _savingAr = false;
  PackageInfo? _packageInfo;
  String _versionLabel = 'Loading…';

  @override
  void initState() {
    super.initState();
    _loadAppInfo();
  }

  Future<void> _loadAppInfo() async {
    try {
      final info = await PackageInfo.fromPlatform();
      if (!mounted) return;
      setState(() {
        _packageInfo = info;
        _versionLabel = 'v${info.version}';
      });
    } catch (_) {
      if (mounted) setState(() => _versionLabel = 'Tap to retry');
    }
  }

  Future<void> _setArEnabled(bool enabled) async {
    setState(() => _savingAr = true);
    try {
      await NavigationSettings.setArEnabled(enabled);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Could not save AR Navigation. Please try again.'),
        ));
      }
    } finally {
      if (mounted) setState(() => _savingAr = false);
    }
  }

  void _openInformation(AppInformation information) {
    Navigator.push(context, MaterialPageRoute(
      builder: (_) => AppInformationScreen(information: information),
    ));
  }

  Future<void> _showAppAbout() async {
    if (_packageInfo == null) await _loadAppInfo();
    if (!mounted) return;
    final info = _packageInfo;
    if (info == null) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('Could not load app version. Please try again.'),
      ));
      return;
    }
    showAboutDialog(
      context: context,
      applicationName: 'UM Nav',
      applicationVersion: '${info.version} (build ${info.buildNumber})',
      applicationIcon: const Icon(Icons.explore_outlined,
          size: 40, color: AppTheme.primaryNavy),
      children: const [Text(
        'Find campus locations, plan your journey and use indoor AR guidance '
        'at supported destinations.',
      )],
    );
  }

  Future<void> _logout() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Log out?'),
        content: const Text('You will be returned to the welcome screen.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            style: ElevatedButton.styleFrom(
                backgroundColor: AppTheme.danger,
                foregroundColor: Colors.white),
            child: const Text('Log out'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await AuthService.signOut();
      if (mounted) {
        Navigator.pushNamedAndRemoveUntil(context, '/', (route) => false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.backgroundLight,
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Profile',
                style: TextStyle(
                  color: AppTheme.primaryNavy,
                  fontSize: 24,
                  fontWeight: FontWeight.w800,
                ),
              ).animate().fadeIn(duration: 400.ms),
              const SizedBox(height: 20),

              // User card + academic status — live data via profileStream()
              StreamBuilder<AppUser?>(
                stream: AuthService.profileStream(),
                builder: (context, snapshot) {
                  final profile = snapshot.data;
                  final isGuest = AuthService.isGuest;
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _UserCard(
                        umId: isGuest ? 'Guest' : (profile?.umId ?? '…'),
                        role: isGuest ? 'Visitor' : (profile?.role ?? '…'),
                        isGuest: isGuest,
                        displayName: profile?.displayName,
                        photoUrl: profile?.photoUrl,
                        onEdit: (isGuest || profile == null)
                            ? null
                            : () => Navigator.push(
                                  context,
                                  MaterialPageRoute(
                                    builder: (_) =>
                                        EditProfileScreen(profile: profile),
                                  ),
                                ),
                      ).animate().fadeIn(delay: 100.ms, duration: 400.ms),
                      const SizedBox(height: 20),
                      _SectionCard(
                        title: 'ACADEMIC STATUS',
                        children: [
                          _InfoTile(
                            icon: Icons.school_outlined,
                            iconColor: AppTheme.primaryBlue,
                            title: profile?.faculty ??
                                'Faculty of Computer Science & IT',
                            subtitle: 'University of Malaya',
                          ),
                        ],
                      ).animate().fadeIn(delay: 150.ms, duration: 400.ms),
                    ],
                  );
                },
              ),
              const SizedBox(height: 14),

              // Account section
              _SectionCard(
                title: 'ACCOUNT',
                children: [
                  _ActionRow(
                    icon: Icons.lock_outline,
                    label: 'Change Password',
                    showArrow: true,
                    onTap: () async {
                      final profile = await AuthService.fetchProfile();
                      if (profile != null && context.mounted) {
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) =>
                                EditProfileScreen(profile: profile),
                          ),
                        );
                      }
                    },
                  ),
                ],
              ).animate().fadeIn(delay: 200.ms, duration: 400.ms),
              const SizedBox(height: 14),

              // Navigation settings
              _SectionCard(
                title: 'NAVIGATION',
                children: [
                  ValueListenableBuilder<bool>(
                    valueListenable: NavigationSettings.arEnabled,
                    builder: (context, enabled, _) => _ToggleRow(
                      icon: Icons.view_in_ar,
                      iconColor: AppTheme.primaryBlue,
                      label: 'AR Navigation',
                      subtitle: 'Enable indoor AR guidance and nearby prompts',
                      value: enabled,
                      onChanged: _savingAr ? null : _setArEnabled,
                    ),
                  ),
                ],
              ).animate().fadeIn(delay: 250.ms, duration: 400.ms),
              const SizedBox(height: 14),

              // About
              _SectionCard(
                title: 'ABOUT',
                children: [
                  _ActionRow(
                    icon: Icons.description_outlined,
                    label: 'Terms of Service',
                    onTap: () => _openInformation(AppInformation.terms),
                    showArrow: true,
                  ),
                  const Divider(height: 1, indent: 16, endIndent: 16),
                  _ActionRow(
                    icon: Icons.privacy_tip_outlined,
                    label: 'Privacy Policy',
                    onTap: () => _openInformation(AppInformation.privacy),
                    showArrow: true,
                  ),
                  const Divider(height: 1, indent: 16, endIndent: 16),
                  _ActionRow(
                    icon: Icons.info_outline,
                    label: 'App Version',
                    onTap: _showAppAbout,
                    trailing: Text(_versionLabel,
                        style: const TextStyle(
                            color: AppTheme.textSecondary, fontSize: 13)),
                  ),
                ],
              ).animate().fadeIn(delay: 350.ms, duration: 400.ms),
              const SizedBox(height: 20),

              // Logout button
              SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  onPressed: _logout,
                  icon: const Icon(Icons.logout, size: 18),
                  label: const Text('Logout from UM Nav'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFFFFF0F0),
                    foregroundColor: AppTheme.danger,
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14)),
                  ),
                ),
              ).animate().fadeIn(delay: 400.ms, duration: 400.ms),
              const SizedBox(height: 24),
            ],
          ),
        ),
      ),
    );
  }
}

// ── Widgets ───────────────────────────────────────────────────────────────────

class _UserCard extends StatelessWidget {
  final String umId;
  final String role;
  final bool isGuest;
  final String? displayName;
  final String? photoUrl;
  final VoidCallback? onEdit;

  const _UserCard({
    required this.umId,
    required this.role,
    required this.isGuest,
    this.displayName,
    this.photoUrl,
    this.onEdit,
  });

  @override
  Widget build(BuildContext context) {
    final hasName = displayName != null && displayName!.trim().isNotEmpty;

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.05),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Stack(
        children: [
          // Edit (pencil) button — hidden for guests.
          if (onEdit != null)
            Positioned(
              top: 0,
              right: 0,
              child: GestureDetector(
                onTap: onEdit,
                child: Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: AppTheme.chipBackground,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(Icons.edit_outlined,
                      size: 18, color: AppTheme.primaryNavy),
                ),
              ),
            ),
          SizedBox(
            width: double.infinity,
            child: Column(
        children: [
          Stack(
            children: [
              CircleAvatar(
                radius: 38,
                backgroundColor: AppTheme.chipBackground,
                backgroundImage:
                    photoUrl != null ? NetworkImage(photoUrl!) : null,
                child: photoUrl == null
                    ? const Icon(Icons.person,
                        size: 44, color: AppTheme.primaryNavy)
                    : null,
              ),
              Positioned(
                bottom: 0,
                right: 0,
                child: Container(
                  width: 22,
                  height: 22,
                  decoration: BoxDecoration(
                    color: isGuest ? AppTheme.textSecondary : AppTheme.primaryBlue,
                    shape: BoxShape.circle,
                    border: Border.all(color: Colors.white, width: 2),
                  ),
                  child: Icon(
                    isGuest ? Icons.person_outline : Icons.check,
                    color: Colors.white,
                    size: 12,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            isGuest ? 'Guest User' : (hasName ? displayName! : umId),
            style: const TextStyle(
              color: AppTheme.textPrimary,
              fontSize: 18,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            isGuest
                ? 'Browsing as guest'
                : (hasName ? umId : 'University of Malaya'),
            style: const TextStyle(color: AppTheme.textSecondary, fontSize: 13),
          ),
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 5),
            decoration: BoxDecoration(
              color: (isGuest ? AppTheme.textSecondary : AppTheme.success)
                  .withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 6,
                  height: 6,
                  decoration: BoxDecoration(
                    color: isGuest ? AppTheme.textSecondary : AppTheme.success,
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 6),
                Text(
                  isGuest ? 'GUEST MODE' : 'ROLE: ${role.toUpperCase()}',
                  style: TextStyle(
                    color: isGuest ? AppTheme.textSecondary : AppTheme.success,
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.5,
                  ),
                ),
              ],
            ),
          ),
        ],
            ),
          ),
        ],
      ),
    );
  }
}

class _SectionCard extends StatelessWidget {
  final String title;
  final List<Widget> children;
  const _SectionCard({required this.title, required this.children});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: const TextStyle(
            color: AppTheme.textSecondary,
            fontSize: 11,
            fontWeight: FontWeight.w700,
            letterSpacing: 1.2,
          ),
        ),
        const SizedBox(height: 8),
        Container(
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.04),
                blurRadius: 8,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Column(children: children),
        ),
      ],
    );
  }
}

class _InfoTile extends StatelessWidget {
  final IconData icon;
  final Color iconColor;
  final String title;
  final String subtitle;
  const _InfoTile(
      {required this.icon,
      required this.iconColor,
      required this.title,
      required this.subtitle});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Row(
        children: [
          Icon(icon, color: iconColor, size: 22),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title,
                    style: const TextStyle(
                        color: AppTheme.textPrimary,
                        fontSize: 14,
                        fontWeight: FontWeight.w600)),
                Text(subtitle,
                    style: const TextStyle(
                        color: AppTheme.textSecondary, fontSize: 12)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ActionRow extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback? onTap;
  final bool showArrow;
  final Widget? trailing;
  const _ActionRow(
      {required this.icon,
      required this.label,
      required this.onTap,
      this.showArrow = false,
      this.trailing});

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        child: Row(
          children: [
            Icon(icon, color: AppTheme.textSecondary, size: 20),
            const SizedBox(width: 14),
            Expanded(
              child: Text(label,
                  style: const TextStyle(
                      color: AppTheme.textPrimary, fontSize: 14)),
            ),
            ?trailing,
            if (showArrow)
              const Icon(Icons.chevron_right,
                  color: AppTheme.textSecondary, size: 20),
          ],
        ),
      ),
    );
  }
}

class _ToggleRow extends StatelessWidget {
  final IconData icon;
  final Color iconColor;
  final String label;
  final String? subtitle;
  final bool value;
  final ValueChanged<bool>? onChanged;
  const _ToggleRow(
      {required this.icon,
      required this.iconColor,
      required this.label,
      this.subtitle,
      required this.value,
      required this.onChanged});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      child: Row(
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: iconColor.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, color: iconColor, size: 20),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label,
                    style: const TextStyle(
                        color: AppTheme.textPrimary,
                        fontSize: 14,
                        fontWeight: FontWeight.w500)),
                if (subtitle != null)
                  Text(subtitle!,
                      style: const TextStyle(
                          color: AppTheme.textSecondary, fontSize: 11)),
              ],
            ),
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
