import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';

import '../domain/profile_models.dart';

/// Functional Profile, Preferences & Referrals screen.
/// Keeps server preferences separate from local privacy/theme toggles.
class ProfileScreen extends StatefulWidget {
  const ProfileScreen({
    required this.profile,
    required this.preferences,
    required this.referral,
    required this.onSaveDisplayName,
    required this.onSavePreferences,
    this.hideAmounts = false,
    this.onToggleHideAmounts,
    super.key,
  });

  final UserProfile profile;
  final UserPreferences preferences;
  final ReferralInfo referral;
  final Future<void> Function(String displayName) onSaveDisplayName;
  final Future<void> Function(UserPreferences prefs) onSavePreferences;
  final bool hideAmounts;
  final ValueChanged<bool>? onToggleHideAmounts;

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  late final TextEditingController _nameCtrl;
  late String _currency;
  late String _language;
  late String _timezone;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _nameCtrl = TextEditingController(text: widget.profile.displayName);
    _currency = widget.preferences.preferredCurrency;
    _language = widget.preferences.preferredLanguage;
    _timezone = widget.preferences.timezone;
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    super.dispose();
  }

  Future<void> _saveProfile() async {
    setState(() => _saving = true);
    try {
      await widget.onSaveDisplayName(_nameCtrl.text.trim());
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('Profile saved.')));
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Unable to save profile.')),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _copyReferral() async {
    await Clipboard.setData(ClipboardData(text: widget.referral.code));
    if (mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Referral code copied.')));
    }
  }

  Future<void> _shareReferral() async {
    await SharePlus.instance.share(
      ShareParams(text: 'Join me on ValuFi using code ${widget.referral.code}'),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Profile & Preferences')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          ListTile(
            title: Text(widget.profile.email),
            subtitle: Text(
              widget.profile.emailVerified
                  ? 'Verified email'
                  : 'Email unverified',
            ),
            trailing: Text('${widget.profile.completionPercent}% complete'),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _nameCtrl,
            decoration: const InputDecoration(labelText: 'Display name'),
          ),
          const SizedBox(height: 8),
          FilledButton(
            onPressed: _saving ? null : _saveProfile,
            child: const Text('Save Profile'),
          ),
          const Divider(height: 32),
          Text(
            'Server Preferences',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          DropdownButtonFormField<String>(
            initialValue: _currency,
            decoration: const InputDecoration(labelText: 'Currency'),
            items: const [
              DropdownMenuItem(value: 'INR', child: Text('INR')),
              DropdownMenuItem(value: 'USD', child: Text('USD')),
            ],
            onChanged: (v) {
              if (v == null) return;
              setState(() => _currency = v);
              widget.onSavePreferences(
                UserPreferences(
                  preferredLanguage: _language,
                  preferredCurrency: _currency,
                  timezone: _timezone,
                ),
              );
            },
          ),
          SwitchListTile(
            title: const Text('Hide amounts (local privacy)'),
            value: widget.hideAmounts,
            onChanged: widget.onToggleHideAmounts,
          ),
          const Divider(height: 32),
          Text('Referral', style: Theme.of(context).textTheme.titleMedium),
          ListTile(
            title: Text(widget.referral.code),
            subtitle: Text('Referrals: ${widget.referral.referralCount}'),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                IconButton(
                  tooltip: 'Copy referral code',
                  icon: const Icon(Icons.copy_outlined),
                  onPressed: _copyReferral,
                ),
                IconButton(
                  tooltip: 'Share referral code',
                  icon: const Icon(Icons.share_outlined),
                  onPressed: _shareReferral,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
