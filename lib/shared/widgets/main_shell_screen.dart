import 'package:mynamaz_scheduler/features/support/support_actions.dart';
import 'package:mynamaz_scheduler/features/support/support_dialog.dart';
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:mynamaz_scheduler/core/notifications/notification_service.dart';
import 'package:mynamaz_scheduler/core/theme/app_theme.dart';
import 'package:mynamaz_scheduler/features/prayer/presentation/screens/home_dashboard_screen.dart';
import 'package:mynamaz_scheduler/features/prayer/presentation/screens/namaz_tracking_screen.dart';
import 'package:mynamaz_scheduler/features/prayer/presentation/providers/prayer_providers.dart';
import 'package:mynamaz_scheduler/features/prayer/domain/prayer_check_in_service.dart';
import 'package:mynamaz_scheduler/features/prayer/domain/prayer_time_change_service.dart';
import 'package:mynamaz_scheduler/features/prayer/presentation/widgets/prayer_progress_prompt_dialog.dart';
import 'package:mynamaz_scheduler/features/qibla/presentation/screens/qibla_compass_screen.dart';
import 'package:mynamaz_scheduler/features/quran/presentation/screens/quran_scheduler_screen.dart';
import 'package:mynamaz_scheduler/features/tasks/presentation/screens/task_scheduler_screen.dart';
import 'package:mynamaz_scheduler/core/ads/ad_service.dart';
import 'package:mynamaz_scheduler/core/backup/cloud_backup_service.dart';
import 'package:mynamaz_scheduler/shared/widgets/banner_ad_widget.dart';

final currentTabProvider = StateProvider<int>((ref) => 0);

class MainShellScreen extends ConsumerStatefulWidget {
  const MainShellScreen({super.key});

  @override
  ConsumerState<MainShellScreen> createState() => _MainShellScreenState();
}

class _MainShellScreenState extends ConsumerState<MainShellScreen>
    with WidgetsBindingObserver, RouteAware {
  Timer? _alarmStatusTimer;
  PageRoute<dynamic>? _supportRoute;
  bool _checkInOpen = false;
  Future<bool>? _updateCheck;
  int? _promptedUpdateVersion;
  bool _wasBackgrounded = false;
  bool _nativeAlarmRinging = false;
  final List<Widget> _screens = const [
    HomeDashboardScreen(),
    NamazTrackingScreen(),
    QuranSchedulerScreen(),
    QiblaCompassScreen(),
    TaskSchedulerScreen(),
  ];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    HardwareKeyboard.instance.addHandler(_handleHardwareKey);
    ref.read(supportPromptSessionProvider).visit(
          ref.read(currentTabProvider) == 0 ? '/dashboard' : '/tab',
        );
    _refreshAlarmStatus();
    _alarmStatusTimer = Timer.periodic(
      const Duration(seconds: 1),
      (_) => _refreshAlarmStatus(),
    );
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        AdService.instance.onDashboardVisible();
        unawaited(CloudBackupService().automaticUploadIfDue().catchError(
          (Object error) {
            debugPrint('Automatic backup skipped: $error');
            return null;
          },
        ));
        unawaited(_openPendingRecords().whenComplete(_scheduleSupportPrompt));
      }
    });
  }

  Future<void> _openPendingRecords() async {
    if (_checkInOpen) return;
    _checkInOpen = true;
    try {
      await ref.read(todayPrayerRecordsProvider.notifier).loadTodayRecords();
      await ref.read(prayerSettingsProvider.notifier).ready;
      // Do not let an unresolved location request block every startup popup.
      final location = await ref.read(locationDataProvider.future).timeout(
            const Duration(seconds: 5),
          );
      if (!mounted) return;
      await PrayerTimeChangeService.check(ref.read(prayerTimingsProvider));
      final pending = await PrayerCheckInService.load(
        repository: ref.read(prayerRepositoryProvider),
        latitude: location.latitude,
        longitude: location.longitude,
        settings: ref.read(prayerSettingsProvider),
      );
      if (!mounted) return;
      if (pending.isEmpty) return;
      await context.push<void>('/prayer-records');
    } catch (error) {
      debugPrint('Could not open prayer check-in: $error');
    } finally {
      _checkInOpen = false;
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden) {
      _wasBackgrounded = true;
    } else if (state == AppLifecycleState.resumed && _wasBackgrounded) {
      _wasBackgrounded = false;
      unawaited(_openPendingRecords().whenComplete(() {
        if (mounted) unawaited(_checkForAppUpdate());
      }));
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final route = ModalRoute.of(context);
    if (route is PageRoute<dynamic> && route != _supportRoute) {
      supportRouteObserver.unsubscribe(this);
      _supportRoute = route;
      supportRouteObserver.subscribe(this, route);
    }
  }

  @override
  void didPushNext() {
    ref.read(supportPromptSessionProvider).visit('/route');
  }

  @override
  void didPopNext() {
    if (ref.read(currentTabProvider) == 0) {
      ref.read(supportPromptSessionProvider).visit('/dashboard');
      _scheduleSupportPrompt();
    }
  }

  Future<bool> _checkForAppUpdate() => _updateCheck ??=
      _performUpdateCheck().whenComplete(() => _updateCheck = null);

  Future<bool> _performUpdateCheck() async {
    final version = await SupportActions.availableUpdate()
        .timeout(const Duration(seconds: 3), onTimeout: () => null);
    if (!mounted ||
        version == null ||
        version == _promptedUpdateVersion ||
        ModalRoute.of(context)?.isCurrent != true) {
      return false;
    }
    _promptedUpdateVersion = version;
    final accepted = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        icon: const Icon(Icons.system_update_rounded),
        title: const Text('Update available'),
        content: const Text(
            'A newer version of My Namaz Scheduler is available on Google Play.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Later')),
          FilledButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('Update')),
        ],
      ),
    );
    if (!mounted || accepted != true) return true;
    try {
      await SupportActions.openUpdate();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
              content: Text('Could not open the update. Try Google Play.')),
        );
      }
    }
    return true;
  }

  void _scheduleSupportPrompt() {
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted || ModalRoute.of(context)?.isCurrent != true) return;
      if (ref.read(currentTabProvider) != 0) return;
      final updateShown = await _checkForAppUpdate();
      if (!mounted || ModalRoute.of(context)?.isCurrent != true) return;
      if (ref.read(currentTabProvider) != 0) return;
      final action = ref.read(supportPromptSessionProvider).claim();
      if (action == null || updateShown) return;
      unawaited(showDialog<void>(
        context: context,
        builder: (_) => action == SupportAction.progress
            ? const PrayerProgressPromptDialog()
            : SupportDialog(action: action),
      ));
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  @override
  void dispose() {
    supportRouteObserver.unsubscribe(this);
    WidgetsBinding.instance.removeObserver(this);
    _alarmStatusTimer?.cancel();
    HardwareKeyboard.instance.removeHandler(_handleHardwareKey);
    super.dispose();
  }

  bool _handleHardwareKey(KeyEvent event) {
    if (event is KeyDownEvent &&
        (NotificationService.instance.isAdhanPlaying || _nativeAlarmRinging)) {
      NotificationService.instance.stopAdhanPreview();
      return true;
    }
    return false;
  }

  Future<void> _refreshAlarmStatus() async {
    final ringing = await NotificationService.instance.isAlarmRinging();
    if (mounted && ringing != _nativeAlarmRinging) {
      setState(() => _nativeAlarmRinging = ringing);
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<int>(currentTabProvider, (previous, next) {
      final session = ref.read(supportPromptSessionProvider);
      session.visit(next == 0 ? '/dashboard' : '/tab');
      if (next == 0) _scheduleSupportPrompt();
    });
    final currentIndex = ref.watch(currentTabProvider);

    return Scaffold(
      body: Stack(
        children: [
          IndexedStack(
            index: currentIndex,
            children: _screens,
          ),
          Positioned(
            left: 12,
            right: 12,
            bottom: 12,
            child: ValueListenableBuilder<bool>(
              valueListenable:
                  NotificationService.instance.isAdhanPlayingNotifier,
              builder: (context, isPlaying, _) {
                if (!isPlaying && !_nativeAlarmRinging) {
                  return const SizedBox.shrink();
                }
                return Card(
                  elevation: 12,
                  color: const Color(0xFF0C3B2E),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                    side: const BorderSide(
                        color: AppTheme.goldAccent, width: 1.5),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 14, vertical: 10),
                    child: Row(
                      children: [
                        const Icon(Icons.volume_up_rounded,
                            color: AppTheme.goldAccent, size: 26),
                        const SizedBox(width: 10),
                        const Expanded(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '🕌 Adhan Playing',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.bold,
                                  fontSize: 15,
                                ),
                              ),
                              SizedBox(height: 2),
                              Text(
                                'Tap STOP button to silence',
                                style: TextStyle(
                                  color: Colors.white70,
                                  fontSize: 11,
                                ),
                              ),
                            ],
                          ),
                        ),
                        ElevatedButton.icon(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: Colors.redAccent.shade700,
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(
                                horizontal: 14, vertical: 10),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                          icon: const Icon(Icons.stop_circle_rounded, size: 20),
                          label: const Text(
                            'STOP',
                            style: TextStyle(
                                fontWeight: FontWeight.bold, fontSize: 13),
                          ),
                          onPressed: () {
                            NotificationService.instance.stopAdhanPreview();
                          },
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
      bottomNavigationBar: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          NavigationBar(
            selectedIndex: currentIndex,
            onDestinationSelected: (index) {
              if (currentIndex != index) {
                ref.read(currentTabProvider.notifier).state = index;
                AdService.instance.registerNavigationAndMaybeShowInterstitial();
              }
            },
            indicatorColor:
                Theme.of(context).colorScheme.primary.withValues(alpha: 0.15),
            destinations: [
              NavigationDestination(
                icon: const Icon(Icons.home_outlined),
                selectedIcon: Icon(Icons.home,
                    color: Theme.of(context).colorScheme.primary),
                label: 'Home',
              ),
              NavigationDestination(
                icon: const Icon(Icons.access_time_outlined),
                selectedIcon: Icon(Icons.access_time_filled,
                    color: Theme.of(context).colorScheme.primary),
                label: 'Namaz',
              ),
              NavigationDestination(
                icon: const Icon(Icons.menu_book_outlined),
                selectedIcon: Icon(Icons.menu_book,
                    color: Theme.of(context).colorScheme.primary),
                label: 'Quran',
              ),
              NavigationDestination(
                icon: const Icon(Icons.explore_outlined),
                selectedIcon: Icon(Icons.explore,
                    color: Theme.of(context).colorScheme.primary),
                label: 'Qibla',
              ),
              NavigationDestination(
                icon: const Icon(Icons.task_alt_outlined),
                selectedIcon: Icon(Icons.task_alt,
                    color: Theme.of(context).colorScheme.primary),
                label: 'Tasks',
              ),
            ],
          ),
          ValueListenableBuilder<bool>(
            valueListenable: AdService.instance.isInitializedNotifier,
            builder: (context, isInitialized, _) => isInitialized
                ? const BannerAdWidget()
                : const SizedBox.shrink(),
          ),
        ],
      ),
    );
  }
}
