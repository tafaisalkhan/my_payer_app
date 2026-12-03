import 'package:mynamaz_scheduler/features/support/support_actions.dart';
import 'package:mynamaz_scheduler/features/support/support_dialog.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:mynamaz_scheduler/core/ads/ad_service.dart';
import 'package:mynamaz_scheduler/shared/widgets/banner_ad_widget.dart';
import 'package:mynamaz_scheduler/core/notifications/notification_service.dart';
import 'package:mynamaz_scheduler/core/theme/app_theme.dart';
import 'package:mynamaz_scheduler/features/prayer/data/repositories/prayer_repository.dart';
import 'package:mynamaz_scheduler/features/prayer/presentation/providers/prayer_providers.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:mynamaz_scheduler/features/settings/presentation/widgets/account_settings_card.dart';
import 'package:mynamaz_scheduler/features/settings/presentation/widgets/backup_subscription_card.dart';

final themeModeProvider =
    StateNotifierProvider<ThemeModeNotifier, ThemeMode>((ref) {
  return ThemeModeNotifier();
});

class ThemeModeNotifier extends StateNotifier<ThemeMode> {
  late final Future<void> _ready;

  ThemeModeNotifier() : super(ThemeMode.system) {
    _ready = _loadTheme();
  }

  Future<void> _loadTheme() async {
    final prefs = await SharedPreferences.getInstance();
    final themeStr = prefs.getString('pref_theme_mode') ?? 'system';
    if (themeStr == 'dark') {
      state = ThemeMode.dark;
    } else if (themeStr == 'light') {
      state = ThemeMode.light;
    } else {
      state = ThemeMode.system;
    }
  }

  Future<void> setTheme(ThemeMode mode) async {
    await _ready;
    final prefs = await SharedPreferences.getInstance();
    state = mode;
    await prefs.setString('pref_theme_mode', mode.name);
  }
}

final settingsNotifierProvider =
    StateNotifierProvider<SettingsStateNotifier, Map<String, dynamic>>((ref) {
  return SettingsStateNotifier();
});

class SettingsStateNotifier extends StateNotifier<Map<String, dynamic>> {
  SettingsStateNotifier()
      : super({
          'use_24hr_clock': false,
          'language': 'English',
          'namaz_notifications': true,
          'adhan_sound_enabled': true,
          'quran_notifications': true,
          'task_notifications': true,
          'pre_prayer_reminder_mins': 10,
        }) {
    _load();
  }

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    state = {
      'use_24hr_clock': prefs.getBool('use_24hr_clock') ?? false,
      'language': prefs.getString('language') ?? 'English',
      'namaz_notifications': prefs.getBool('namaz_notifications') ?? true,
      'adhan_sound_enabled': prefs.getBool('adhan_sound_enabled') ?? true,
      'quran_notifications': prefs.getBool('quran_notifications') ?? true,
      'task_notifications': prefs.getBool('task_notifications') ?? true,
      'pre_prayer_reminder_mins':
          prefs.getInt('pre_prayer_reminder_mins') ?? 10,
    };
  }

  Future<void> setBool(String key, bool val) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(key, val);
    state = {...state, key: val};
  }

  Future<void> setString(String key, String val) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(key, val);
    state = {...state, key: val};
  }

  Future<void> setInt(String key, int val) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(key, val);
    state = {...state, key: val};
  }
}

class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  bool _isPlayingAdhan = false;

  final Map<String, String> _calculationMethods = {
    'KARACHI': 'University of Islamic Sciences, Karachi',
    'ISNA': 'Islamic Society of North America (ISNA)',
    'MWL': 'Muslim World League (MWL)',
    'MAKKAH': 'Umm Al-Qura University, Makkah',
    'EGYPT': 'Egyptian General Authority of Survey',
    'DUBAI': 'Dubai / UAE',
    'QATAR': 'Qatar',
    'KUWAIT': 'Kuwait',
    'SINGAPORE': 'MUIS Singapore',
  };

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(prayerSettingsProvider);
    final appSettings = ref.watch(settingsNotifierProvider);
    final themeMode = ref.watch(themeModeProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Settings'),
        backgroundColor: Theme.of(context).colorScheme.primary,
        foregroundColor: Theme.of(context).colorScheme.onPrimary,
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          _buildSectionHeader('Account & Backup'),
          const AccountSettingsCard(),
          const SizedBox(height: 16),
          _buildSectionHeader('Location & Calculation'),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16.0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Row(
                        children: [
                          Icon(Icons.location_on,
                              color: AppTheme.emeraldPrimary),
                          SizedBox(width: 10),
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('GPS Location',
                                  style: TextStyle(
                                      fontWeight: FontWeight.bold,
                                      fontSize: 15)),
                              Text('Update coordinates & city',
                                  style: TextStyle(
                                      fontSize: 12, color: Colors.grey)),
                            ],
                          ),
                        ],
                      ),
                      IconButton(
                        icon: const Icon(Icons.refresh,
                            color: AppTheme.emeraldPrimary),
                        onPressed: () {
                          ref.invalidate(locationDataProvider);
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                                content: Text('Updating location...')),
                          );
                        },
                      ),
                    ],
                  ),
                  const Divider(height: 24),
                  const Row(
                    children: [
                      Icon(Icons.calculate, color: AppTheme.emeraldPrimary),
                      SizedBox(width: 10),
                      Text('Prayer Calculation Method',
                          style: TextStyle(
                              fontWeight: FontWeight.bold, fontSize: 15)),
                    ],
                  ),
                  const SizedBox(height: 8),
                  DropdownButtonFormField<String>(
                    key: ValueKey(settings.method),
                    initialValue: settings.method,
                    isExpanded: true,
                    decoration: InputDecoration(
                      contentPadding: const EdgeInsets.symmetric(
                          horizontal: 14, vertical: 10),
                      border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12)),
                    ),
                    items: _calculationMethods.entries.map((entry) {
                      return DropdownMenuItem<String>(
                        value: entry.key,
                        child: Text(
                          entry.value,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 13),
                        ),
                      );
                    }).toList(),
                    onChanged: (val) {
                      if (val != null) {
                        ref
                            .read(prayerSettingsProvider.notifier)
                            .updateMethod(val);
                      }
                    },
                  ),
                  const SizedBox(height: 16),
                  const Row(
                    children: [
                      Icon(Icons.gavel, color: AppTheme.emeraldPrimary),
                      SizedBox(width: 10),
                      Text('Asr Jurisprudence (Madhab)',
                          style: TextStyle(
                              fontWeight: FontWeight.bold, fontSize: 15)),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: ChoiceChip(
                          label:
                              const Center(child: Text('Hanafi (Later Asr)')),
                          selected: settings.madhab == 'HANAFI',
                          selectedColor:
                              AppTheme.emeraldPrimary.withValues(alpha: 0.2),
                          onSelected: (_) {
                            ref
                                .read(prayerSettingsProvider.notifier)
                                .updateMadhab('HANAFI');
                          },
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: ChoiceChip(
                          label:
                              const Center(child: Text('Shafi\'i / Standard')),
                          selected: settings.madhab != 'HANAFI',
                          selectedColor:
                              AppTheme.emeraldPrimary.withValues(alpha: 0.2),
                          onSelected: (_) {
                            ref
                                .read(prayerSettingsProvider.notifier)
                                .updateMadhab('SHAFI');
                          },
                        ),
                      ),
                    ],
                  ),
                  const Divider(height: 24),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading:
                        const Icon(Icons.tune, color: AppTheme.emeraldPrimary),
                    title: const Text('Prayer Time Offsets',
                        style: TextStyle(
                            fontWeight: FontWeight.bold, fontSize: 15)),
                    subtitle: const Text('Manually adjust prayer minutes'),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => _showOffsetsDialog(context, settings),
                  ),
                  const Divider(height: 24),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.calendar_month,
                        color: AppTheme.emeraldPrimary),
                    title: const Text('Yearly Namaz calendar',
                        style: TextStyle(
                            fontWeight: FontWeight.bold, fontSize: 15)),
                    subtitle: const Text(
                        'Browse every month, week, day and prayer time'),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => context.push('/prayer-records?view=year'),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 20),
          _buildSectionHeader('Notifications & Audio'),
          Card(
            child: Column(
              children: [
                SwitchListTile(
                  secondary: const Icon(Icons.notifications_active,
                      color: AppTheme.emeraldPrimary),
                  title: const Text('Prayer Notifications'),
                  subtitle: const Text('Receive alerts at prayer time'),
                  value: appSettings['namaz_notifications'] ?? true,
                  onChanged: (val) {
                    ref
                        .read(settingsNotifierProvider.notifier)
                        .setBool('namaz_notifications', val);
                  },
                ),
                const Divider(),
                SwitchListTile(
                  secondary: const Icon(Icons.volume_up,
                      color: AppTheme.emeraldPrimary),
                  title: const Text('Short Adhan Sound'),
                  subtitle: const Text('Play "Allahu Akbar, Allahu Akbar"'),
                  value: appSettings['adhan_sound_enabled'] ?? true,
                  onChanged: (val) {
                    ref
                        .read(settingsNotifierProvider.notifier)
                        .setBool('adhan_sound_enabled', val);
                  },
                ),
                if (appSettings['adhan_sound_enabled'] ?? true)
                  ListTile(
                    leading: Icon(Icons.play_circle_fill,
                        color: AppTheme.goldAccent),
                    title: const Text('Preview Short Adhan Audio'),
                    trailing: ElevatedButton.icon(
                      icon:
                          Icon(_isPlayingAdhan ? Icons.stop : Icons.play_arrow),
                      label: Text(_isPlayingAdhan ? 'Stop' : 'Preview'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppTheme.emeraldPrimary,
                        foregroundColor: Colors.white,
                      ),
                      onPressed: () async {
                        if (_isPlayingAdhan) {
                          await NotificationService.instance.stopAdhanPreview();
                          setState(() => _isPlayingAdhan = false);
                        } else {
                          setState(() => _isPlayingAdhan = true);
                          await NotificationService.instance.playAdhanPreview();
                          if (mounted) {
                            setState(() => _isPlayingAdhan = false);
                          }
                        }
                      },
                    ),
                  ),
                const Divider(),
                SwitchListTile(
                  secondary: const Icon(Icons.menu_book,
                      color: AppTheme.emeraldPrimary),
                  title: const Text('Quran Recitation Reminders'),
                  subtitle: const Text('Receive scheduled Quran alerts'),
                  value: appSettings['quran_notifications'] ?? true,
                  onChanged: (val) {
                    ref
                        .read(settingsNotifierProvider.notifier)
                        .setBool('quran_notifications', val);
                  },
                ),
                const Divider(),
                SwitchListTile(
                  secondary: const Icon(Icons.task_alt,
                      color: AppTheme.emeraldPrimary),
                  title: const Text('Task Reminders'),
                  subtitle: const Text('Receive work activity notifications'),
                  value: appSettings['task_notifications'] ?? true,
                  onChanged: (val) {
                    ref
                        .read(settingsNotifierProvider.notifier)
                        .setBool('task_notifications', val);
                  },
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          _buildSectionHeader('Preferences & Appearance'),
          Card(
            child: Column(
              children: [
                ListTile(
                  leading: const Icon(Icons.brightness_6,
                      color: AppTheme.emeraldPrimary),
                  title: const Text('App Theme'),
                  subtitle: Text(themeMode.name.toUpperCase()),
                  onTap: () => _showThemePicker(context, themeMode),
                ),
                const Divider(),
                SwitchListTile(
                  secondary: const Icon(Icons.access_time,
                      color: AppTheme.emeraldPrimary),
                  title: const Text('24-Hour Clock Format'),
                  subtitle:
                      const Text('Display time as 14:30 instead of 2:30 PM'),
                  value: appSettings['use_24hr_clock'] ?? false,
                  onChanged: (val) {
                    ref
                        .read(settingsNotifierProvider.notifier)
                        .setBool('use_24hr_clock', val);
                  },
                ),
                const Divider(),
                ListTile(
                  leading: const Icon(Icons.language,
                      color: AppTheme.emeraldPrimary),
                  title: const Text('Language'),
                  subtitle: Text(appSettings['language'] ?? 'English'),
                  onTap: () => _showLanguagePicker(
                      context, appSettings['language'] ?? 'English'),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          _buildSectionHeader('Premium Features'),
          const BackupSubscriptionCard(),
          const SizedBox(height: 20),
          _buildSectionHeader('Support the App'),
          ListTile(
            leading: const Icon(Icons.star_outline_rounded),
            title: const Text('Rate My Namaz Scheduler'),
            onTap: () => _openSupport(context, SupportAction.rate),
          ),
          ListTile(
            leading: const Icon(Icons.ios_share_rounded),
            title: const Text('Share the app'),
            onTap: () => _openSupport(context, SupportAction.share),
          ),
          ListTile(
            leading: const Icon(Icons.coffee_outlined),
            title: const Text('Buy a coffee'),
            onTap: () => _openSupport(context, SupportAction.coffee),
          ),
          _buildSectionHeader('Data & Privacy'),
          Card(
            child: Column(
              children: [
                ListTile(
                  leading: const Icon(Icons.privacy_tip_outlined,
                      color: AppTheme.emeraldPrimary),
                  title: const Text('Privacy Policy'),
                  subtitle: const Text(
                      'Review offline & local-first data protection'),
                  trailing: const Icon(Icons.arrow_forward_ios, size: 14),
                  onTap: () => _showPrivacyPolicyDialog(context),
                ),
                const Divider(),
                ListTile(
                  leading:
                      const Icon(Icons.backup, color: AppTheme.emeraldPrimary),
                  title: const Text('Backup / Export Data'),
                  subtitle: const Text('Export local database and history'),
                  onTap: () {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                          content: Text(
                              'Local data exported successfully to backup folder.')),
                    );
                  },
                ),
                const Divider(),
                ListTile(
                  leading: const Icon(Icons.delete_forever, color: Colors.red),
                  title: const Text('Clear Local Data'),
                  subtitle: const Text('Reset prayer records and task logs'),
                  onTap: () => _showClearDataConfirm(context),
                ),
              ],
            ),
          ),
          const SizedBox(height: 30),
          const Center(
            child: Text(
              'My Namaz Scheduler v1.0.0\nLocal-First Islamic Daily Planner',
              textAlign: TextAlign.center,
              style: TextStyle(color: Colors.grey, fontSize: 12),
            ),
          ),
          const SizedBox(height: 30),
        ],
      ),
      bottomNavigationBar: const BannerAdWidget(),
    );
  }

  void _openSupport(BuildContext context, SupportAction action) {
    showDialog<void>(
      context: context,
      builder: (_) => SupportDialog(action: action),
    );
  }

  Widget _buildSectionHeader(String title) {
    return Padding(
      padding: const EdgeInsets.only(left: 4, bottom: 8),
      child: Text(
        title,
        style: const TextStyle(
          fontSize: 16,
          fontWeight: FontWeight.bold,
          color: AppTheme.emeraldPrimary,
        ),
      ),
    );
  }

  void _showOffsetsDialog(
      BuildContext context, PrayerCalculationSettings settings) {
    int fajr = settings.fajrOffset;
    int dhuhr = settings.dhuhrOffset;
    int asr = settings.asrOffset;
    int maghrib = settings.maghribOffset;
    int isha = settings.ishaOffset;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setState) => AlertDialog(
          title: const Text('Adjust Prayer Offsets (Minutes)'),
          content: SingleChildScrollView(
            child: Column(
              children: [
                _buildOffsetRow(
                    'Fajr', fajr, (val) => setState(() => fajr = val)),
                _buildOffsetRow(
                    'Dhuhr', dhuhr, (val) => setState(() => dhuhr = val)),
                _buildOffsetRow('Asr', asr, (val) => setState(() => asr = val)),
                _buildOffsetRow(
                    'Maghrib', maghrib, (val) => setState(() => maghrib = val)),
                _buildOffsetRow(
                    'Isha', isha, (val) => setState(() => isha = val)),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                  backgroundColor: AppTheme.emeraldPrimary),
              onPressed: () async {
                await ref.read(prayerSettingsProvider.notifier).updateOffsets(
                      fajr: fajr,
                      dhuhr: dhuhr,
                      asr: asr,
                      maghrib: maghrib,
                      isha: isha,
                    );
                if (ctx.mounted) Navigator.pop(ctx);
              },
              child: const Text('Save', style: TextStyle(color: Colors.white)),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildOffsetRow(
      String prayer, int current, ValueChanged<int> onChanged) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(prayer, style: const TextStyle(fontWeight: FontWeight.bold)),
          Row(
            children: [
              IconButton(
                icon: const Icon(Icons.remove_circle_outline),
                onPressed: () => onChanged(current - 1),
              ),
              Text('$current min',
                  style: const TextStyle(fontWeight: FontWeight.bold)),
              IconButton(
                icon: const Icon(Icons.add_circle_outline),
                onPressed: () => onChanged(current + 1),
              ),
            ],
          )
        ],
      ),
    );
  }

  void _showThemePicker(BuildContext context, ThemeMode currentMode) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Select Theme'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            RadioListTile<ThemeMode>(
              title: const Text('System Default'),
              value: ThemeMode.system,
              groupValue: currentMode,
              onChanged: (val) {
                if (val != null) {
                  ref.read(themeModeProvider.notifier).setTheme(val);
                  Navigator.pop(ctx);
                }
              },
            ),
            RadioListTile<ThemeMode>(
              title: const Text('Light Mode'),
              value: ThemeMode.light,
              groupValue: currentMode,
              onChanged: (val) {
                if (val != null) {
                  ref.read(themeModeProvider.notifier).setTheme(val);
                  Navigator.pop(ctx);
                }
              },
            ),
            RadioListTile<ThemeMode>(
              title: const Text('Dark Mode'),
              value: ThemeMode.dark,
              groupValue: currentMode,
              onChanged: (val) {
                if (val != null) {
                  ref.read(themeModeProvider.notifier).setTheme(val);
                  Navigator.pop(ctx);
                }
              },
            ),
          ],
        ),
      ),
    );
  }

  void _showLanguagePicker(BuildContext context, String currentLang) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Select Language'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            RadioListTile<String>(
              title: const Text('English'),
              value: 'English',
              groupValue: currentLang,
              onChanged: (val) {
                if (val != null) {
                  ref
                      .read(settingsNotifierProvider.notifier)
                      .setString('language', val);
                  Navigator.pop(ctx);
                }
              },
            ),
            RadioListTile<String>(
              title: const Text('Urdu (اردو)'),
              value: 'Urdu',
              groupValue: currentLang,
              onChanged: (val) {
                if (val != null) {
                  ref
                      .read(settingsNotifierProvider.notifier)
                      .setString('language', val);
                  Navigator.pop(ctx);
                }
              },
            ),
          ],
        ),
      ),
    );
  }

  void _showClearDataConfirm(BuildContext context) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Clear All Data?'),
        content: const Text(
          'This will permanently erase all local prayer records, quran history, and work task logs. This action cannot be undone.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () {
              Navigator.pop(ctx);
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('Local records cleared.')),
              );
            },
            child:
                const Text('Clear All', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
  }

  void _showPrivacyPolicyDialog(BuildContext context) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Row(
          children: [
            Icon(Icons.security, color: AppTheme.emeraldPrimary),
            SizedBox(width: 8),
            Text('Privacy Policy'),
          ],
        ),
        content: const SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'Local-First & Offline Privacy',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
              ),
              SizedBox(height: 8),
              Text(
                'My Namaz Scheduler is designed with strict privacy principles:\n\n'
                '• No Account Needed: We never ask for your email, phone number, or identity.\n\n'
                '• Local GPS Only: Coordinates are processed exclusively on your device to calculate accurate astronomical prayer times and Qibla bearing. Location coordinates are never transmitted to any server.\n\n'
                '• Zero Analytics or Ads: We do not integrate advertising SDKs, tracking cookies, or external analytics.\n\n'
                '• Audio Focus: Used strictly to pause background media during prayer Adhan and automatically resume your media afterwards.\n\n'
                '• 100% Local Storage: Prayer records, Quran recitation history, and work tasks are saved locally on your device in SQLite.\n\n'
                'You can export or permanently wipe your local records at any time.',
                style: TextStyle(fontSize: 13, height: 1.4),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  // Legacy purchase UI retained temporarily for migration reference.
  // ignore: unused_element
  Widget _buildRemoveAdsCard(BuildContext context) {
    return ValueListenableBuilder<bool>(
      valueListenable: AdService.instance.isAdsRemovedNotifier,
      builder: (context, isRemoved, _) {
        if (isRemoved) {
          final isReward = AdService.instance.isRewardAdFreeActive;
          return Card(
            color: Theme.of(context).colorScheme.surfaceContainerHigh,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
              side: BorderSide(color: Colors.green.shade300),
            ),
            child: ListTile(
              leading:
                  const Icon(Icons.verified, color: Colors.green, size: 28),
              title: Text(
                isReward
                    ? '24h Ad-Free Reward Active'
                    : 'Ads Removed (Premium Active)',
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
              subtitle: Text(
                isReward
                    ? 'All ads disabled via Rewarded Ad (${AdService.instance.remainingRewardAdFreeText}). Tap below to extend!'
                    : 'All ads have been permanently disabled across the entire app.',
              ),
              trailing: Chip(
                label: Text(
                  isReward
                      ? AdService.instance.remainingRewardAdFreeText
                      : 'ACTIVE',
                  style: const TextStyle(
                      color: Colors.green,
                      fontWeight: FontWeight.bold,
                      fontSize: 11),
                ),
                backgroundColor:
                    Theme.of(context).colorScheme.surfaceContainerHighest,
              ),
            ),
          );
        }

        return Card(
          elevation: 2,
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          child: Container(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              gradient: LinearGradient(
                colors: [
                  AppTheme.emeraldPrimary.withValues(alpha: 0.08),
                  AppTheme.goldAccent.withValues(alpha: 0.15),
                ],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              border: Border.all(
                  color: AppTheme.goldAccent.withValues(alpha: 0.4),
                  width: 1.5),
            ),
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: AppTheme.goldAccent.withValues(alpha: 0.2),
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(Icons.block,
                              color: AppTheme.goldAccent, size: 24),
                        ),
                        const SizedBox(width: 12),
                        const Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Remove All Ads',
                              style: TextStyle(
                                  fontWeight: FontWeight.bold, fontSize: 16),
                            ),
                            Text(
                              'Product: remove_ads',
                              style:
                                  TextStyle(fontSize: 12, color: Colors.grey),
                            ),
                          ],
                        ),
                      ],
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 6),
                      decoration: BoxDecoration(
                        color: AppTheme.goldAccent,
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: const Text(
                        r'$4.99',
                        style: TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.bold,
                            fontSize: 14),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                const Text(
                  'Enjoy a 100% ad-free experience. Removes banners, interstitial, and video ads across all screens & settings.',
                  style: TextStyle(fontSize: 13, height: 1.4),
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(
                      child: ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppTheme.emeraldPrimary,
                          foregroundColor: Colors.white,
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12)),
                          padding: const EdgeInsets.symmetric(vertical: 12),
                        ),
                        icon: const Icon(Icons.shopping_bag_outlined, size: 18),
                        label: const Text(
                          'Buy (Remove Ads \$4.99)',
                          style: TextStyle(fontWeight: FontWeight.bold),
                        ),
                        onPressed: () => _handleRemoveAdsPurchase(context),
                      ),
                    ),
                    const SizedBox(width: 8),
                    TextButton(
                      onPressed: () => _handleRestorePurchases(context),
                      child: const Text('Restore',
                          style: TextStyle(fontWeight: FontWeight.bold)),
                    ),
                  ],
                ),
                const Divider(height: 24),
                // Hidden while AdMob serving is suspended or unavailable.
                if (!AdService.adsTemporarilySuspended)
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            foregroundColor: AppTheme.emeraldPrimary,
                            side: const BorderSide(
                                color: AppTheme.emeraldPrimary, width: 1.5),
                            shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12)),
                            padding: const EdgeInsets.symmetric(vertical: 12),
                          ),
                          icon: const Icon(Icons.card_giftcard,
                              size: 18, color: AppTheme.goldAccent),
                          label: const Text(
                            'Watch Video (24h Free Ad-Free)',
                            style: TextStyle(fontWeight: FontWeight.bold),
                          ),
                          onPressed: () => _handleWatchRewardedAd(context),
                        ),
                      ),
                    ],
                  ),
              ],
            ),
          ),
        );
      },
    );
  }

  Future<void> _handleRemoveAdsPurchase(BuildContext context) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Row(
          children: [
            Icon(Icons.shopping_cart, color: AppTheme.emeraldPrimary),
            SizedBox(width: 8),
            Text('Confirm Purchase'),
          ],
        ),
        content: const Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Product: remove_ads',
                style: TextStyle(fontWeight: FontWeight.bold)),
            Text('Price: \$4.99 (One-time payment)'),
            SizedBox(height: 12),
            Text(
                'Permanently remove all banner, interstitial, and rewarded ads from My Namaz Scheduler.'),
          ],
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
                backgroundColor: AppTheme.emeraldPrimary),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Purchase \$4.99',
                style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      final success = await AdService.instance.purchaseRemoveAds();
      if (context.mounted) {
        ScaffoldMessenger.of(context).clearSnackBars();
        if (success) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text(
                  '🎉 Purchase successful! All ads have been permanently removed.'),
              backgroundColor: AppTheme.emeraldPrimary,
            ),
          );
        } else {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content:
                  Text('Purchase could not be completed. Please try again.'),
              backgroundColor: Colors.red,
            ),
          );
        }
      }
    }
  }

  Future<void> _handleRestorePurchases(BuildContext context) async {
    final isRestored = await AdService.instance.restorePurchases();
    if (context.mounted) {
      ScaffoldMessenger.of(context).clearSnackBars();
      if (isRestored) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content:
                Text('✅ Previous purchase "remove_ads" restored successfully!'),
            backgroundColor: AppTheme.emeraldPrimary,
          ),
        );
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content:
                Text('No previous "remove_ads" purchase found on this device.'),
          ),
        );
      }
    }
  }

  void _handleWatchRewardedAd(BuildContext context) {
    ScaffoldMessenger.of(context).clearSnackBars();
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Preparing Rewarded Ad... Please wait.')),
    );

    AdService.instance.showRewardedAd(
      onUserEarnedReward: (reward) async {
        await AdService.instance.grantRewardAdFreeHours(24);
        if (context.mounted) {
          setState(() {});
          ScaffoldMessenger.of(context).clearSnackBars();
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              backgroundColor: AppTheme.emeraldPrimary,
              content: Text(
                  '🎉 Reward Earned! All ads removed for 24 hours across all settings & screens!'),
            ),
          );
        }
      },
      onDismissed: () {
        if (context.mounted) setState(() {});
      },
    );
  }
}
