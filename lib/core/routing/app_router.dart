import 'package:flutter/widgets.dart';
import 'package:go_router/go_router.dart';
import 'package:mynamaz_scheduler/core/ads/ad_service.dart';
import 'package:mynamaz_scheduler/features/onboarding/presentation/screens/onboarding_screen.dart';
import 'package:mynamaz_scheduler/features/onboarding/presentation/screens/splash_screen.dart';
import 'package:mynamaz_scheduler/features/settings/presentation/screens/settings_screen.dart';
import 'package:mynamaz_scheduler/features/prayer/presentation/screens/prayer_records_screen.dart';
import 'package:mynamaz_scheduler/features/support/support_actions.dart';
import 'package:mynamaz_scheduler/shared/widgets/main_shell_screen.dart';

class AdNavigationObserver extends NavigatorObserver {
  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    super.didPush(route, previousRoute);
    final name = route.settings.name;
    if (previousRoute != null &&
        route is PageRoute &&
        name != '/splash' &&
        name != '/settings') {
      AdService.instance.registerNavigationAndMaybeShowInterstitial();
    }
  }

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) {
    super.didPop(route, previousRoute);
    // Do not trigger interstitials on back navigation / closing dialogs
  }
}

class AppRouter {
  static Future<GoRouter> createRouter() async {
    return GoRouter(
      initialLocation: '/splash',
      observers: [AdNavigationObserver(), supportRouteObserver],
      routes: [
        GoRoute(
          path: '/splash',
          builder: (context, state) => const SplashScreen(),
        ),
        GoRoute(
          path: '/onboarding',
          builder: (context, state) => const OnboardingScreen(),
        ),
        GoRoute(
          path: '/',
          builder: (context, state) => const MainShellScreen(),
        ),
        GoRoute(
          path: '/settings',
          builder: (context, state) => const SettingsScreen(),
        ),
        GoRoute(
          path: '/prayer-records',
          builder: (context, state) => PrayerRecordsScreen(
            initialPrayer: state.uri.queryParameters['prayer'],
            initialView: state.uri.queryParameters['view'] == 'year'
                ? PrayerRecordsView.year
                : state.uri.queryParameters['view'] == 'day'
                    ? PrayerRecordsView.day
                    : PrayerRecordsView.pending,
          ),
        ),
      ],
    );
  }
}
