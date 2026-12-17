import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';
import 'package:shared_preferences/shared_preferences.dart';

class AdService {
  AdService._();
  static final AdService instance = AdService._();

  static const String productIdRemoveAds = 'remove_ads';
  static const String priceRemoveAds = r'$4.99';
  static const String _prefKeyRemoveAds = 'is_ads_removed';
  static const String _prefKeyRewardAdFreeUntil = 'reward_ad_free_until';
  static const String _prefAppRated = 'support_app_rated';
  static const String _prefCoffeePurchased = 'support_coffee_purchased';
  static const String _prefStreakDays = 'open_streak_days';
  static const String _prefLastOpenDate = 'last_open_date';
  static const String _prefPendingStreakNotice = 'pending_streak_ad_free_notice';
  static const int streakRewardDays = 4;
  static const bool adsTemporarilySuspended = false;

  bool _appRated = false;
  bool _coffeePurchased = false;
  int _streakDays = 0;
  String _lastOpenDate = '';
  bool _pendingStreakNotice = false;
  final ValueNotifier<bool> privacyOptionsRequiredNotifier =
      ValueNotifier<bool>(false);

  bool get appRated => _appRated;
  bool get coffeePurchased => _coffeePurchased;
  int get streakDays => _streakDays;

  bool _isInitialized = false;
  final ValueNotifier<bool> isInitializedNotifier = ValueNotifier<bool>(false);
  bool _dashboardVisible = false;
  InterstitialAd? _interstitialAd;
  bool _isInterstitialLoading = false;

  RewardedAd? _rewardedAd;
  bool _isRewardedLoading = false;

  DateTime? _rewardAdFreeUntil;
  DateTime? get rewardAdFreeUntil => _rewardAdFreeUntil;

  final ValueNotifier<bool> isAdsRemovedNotifier = ValueNotifier<bool>(false);
  bool _subscriptionEntitled = false;
  DateTime? _lastInterstitialShownAt;
  final List<DateTime> _interstitialsShown = [];
  static const Duration _minimumInterstitialInterval = Duration(seconds: 120);
  static const int _maximumInterstitialsPerHour = 10;

  /// Checks if either lifetime purchase is active OR temporary rewarded ad-free is active
  bool get isAdsRemoved {
    if (_subscriptionEntitled) return true;
    if (isAdsRemovedNotifier.value) return true;
    if (isRewardAdFreeActive) return true;
    return false;
  }

  void setSubscriptionEntitled(bool entitled) {
    _subscriptionEntitled = entitled;
    isAdsRemovedNotifier.value = entitled || isRewardAdFreeActive;
    if (entitled) {
      _interstitialAd?.dispose();
      _interstitialAd = null;
      _rewardedAd?.dispose();
      _rewardedAd = null;
    }
  }

  bool get isRewardAdFreeActive {
    return _rewardAdFreeUntil != null &&
        DateTime.now().isBefore(_rewardAdFreeUntil!);
  }

  String get remainingRewardAdFreeText {
    if (!isRewardAdFreeActive) return '';
    final diff = _rewardAdFreeUntil!.difference(DateTime.now());
    final hours = diff.inHours;
    final minutes = diff.inMinutes % 60;
    if (hours > 0) {
      return '${hours}h ${minutes}m left';
    }
    return '${minutes}m left';
  }

  /// Production IDs must be supplied by excluded build configuration.
  static const String appId = String.fromEnvironment('ADMOB_APP_ID');
  static const String bannerId = String.fromEnvironment('ADMOB_BANNER_ID');
  static const String interstitialId =
      String.fromEnvironment('ADMOB_INTERSTITIAL_ID');
  static const String rewardId = String.fromEnvironment('ADMOB_REWARDED_ID');
  static bool get hasProductionAdIds =>
      appId.isNotEmpty &&
      bannerId.isNotEmpty &&
      interstitialId.isNotEmpty &&
      rewardId.isNotEmpty;

  static const String _androidTestBannerId =
      'ca-app-pub-3940256099942544/6300978111';
  static const String _androidTestInterstitialId =
      'ca-app-pub-3940256099942544/1033173712';
  static const String _androidTestRewardedId =
      'ca-app-pub-3940256099942544/5224354917';

  static bool get hasUsableAdIds => kDebugMode || hasProductionAdIds;

  bool get isRewardedReady =>
      !adsTemporarilySuspended && hasUsableAdIds && _rewardedAd != null;

  static String get bannerAdUnitId {
    if (kIsWeb) return '';
    return kDebugMode ? _androidTestBannerId : bannerId;
  }

  static String get interstitialAdUnitId {
    if (kIsWeb) return '';
    return kDebugMode ? _androidTestInterstitialId : interstitialId;
  }

  static String get rewardedAdUnitId {
    if (kIsWeb) return '';
    return kDebugMode ? _androidTestRewardedId : rewardId;
  }

  int _navigationCount = 0;
  bool _canShowInterstitial = false;
  static const int _interstitialNavigationFrequency = 3;

  /// Start loading ads after the first dashboard frame, and defer interstitials.
  void onDashboardVisible() {
    if (adsTemporarilySuspended || !hasUsableAdIds) return;
    if (_dashboardVisible) return;
    _dashboardVisible = true;
    initialize();
    Future.delayed(const Duration(seconds: 60), () {
      _canShowInterstitial = true;
    });
  }

  /// Tracks screen or tab navigation and shows interstitial every 4 to 5 navigations
  void registerNavigationAndMaybeShowInterstitial() {
    if (adsTemporarilySuspended || !hasUsableAdIds) return;
    if (!_canShowInterstitial) return;
    if (isAdsRemoved) return;
    _navigationCount++;
    debugPrint(
        'AdService: Navigation count = $_navigationCount / $_interstitialNavigationFrequency');
    if (_navigationCount >= _interstitialNavigationFrequency) {
      _navigationCount = 0;
      showInterstitialAd();
    }
  }

  Future<void> initialize() async {
    if (_isInitialized) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      final untilMs = prefs.getInt(_prefKeyRewardAdFreeUntil);
      if (untilMs != null) {
        _rewardAdFreeUntil = DateTime.fromMillisecondsSinceEpoch(untilMs);
      }
      _appRated = prefs.getBool(_prefAppRated) ?? false;
      _coffeePurchased = prefs.getBool(_prefCoffeePurchased) ?? false;
      _streakDays = prefs.getInt(_prefStreakDays) ?? 0;
      _lastOpenDate = prefs.getString(_prefLastOpenDate) ?? '';
      _pendingStreakNotice = prefs.getBool(_prefPendingStreakNotice) ?? false;
      await recordAppOpenStreak();
      final isLifetime = prefs.getBool(_prefKeyRemoveAds) ?? false;
      isAdsRemovedNotifier.value = isLifetime || isRewardAdFreeActive;

      if (adsTemporarilySuspended || !hasUsableAdIds) {
        debugPrint(
            'AdService disabled: suspension active or production IDs unavailable.');
        return;
      }

      if (!kIsWeb && (Platform.isAndroid || Platform.isIOS)) {
        _requestUmpAndInitialize();
      }
    } catch (e) {
      debugPrint('AdService initialization error: $e');
    }
  }

  static String _dateKey(DateTime dt) {
    final m = dt.month.toString().padLeft(2, '0');
    final d = dt.day.toString().padLeft(2, '0');
    return '${dt.year}-$m-$d';
  }

  Future<bool> recordAppOpenStreak() async {
    final prefs = await SharedPreferences.getInstance();
    final today = _dateKey(DateTime.now());
    if (_lastOpenDate == today) return false;
    final yesterday = _dateKey(DateTime.now().subtract(const Duration(days: 1)));
    _streakDays = (_lastOpenDate == yesterday) ? _streakDays + 1 : 1;
    _lastOpenDate = today;
    if (_streakDays >= streakRewardDays) {
      _streakDays = 0;
      _pendingStreakNotice = true;
      await prefs.setBool(_prefPendingStreakNotice, true);
      await grantRewardAdFreeHours(24);
    }
    await prefs.setString(_prefLastOpenDate, _lastOpenDate);
    await prefs.setInt(_prefStreakDays, _streakDays);
    return true;
  }

  Future<bool> consumeStreakAdFreeNotice() async {
    if (!_pendingStreakNotice) return false;
    _pendingStreakNotice = false;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_prefPendingStreakNotice, false);
    return true;
  }

  Future<void> markAppRated() async {
    if (_appRated) return;
    _appRated = true;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_prefAppRated, true);
  }

  Future<void> markCoffeePurchased() async {
    if (_coffeePurchased) return;
    _coffeePurchased = true;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_prefCoffeePurchased, true);
  }

  void _requestUmpAndInitialize() {
    final params = ConsentRequestParameters();
    ConsentInformation.instance.requestConsentInfoUpdate(
      params,
      () async {
        await _syncPrivacyOptionsStatus();
        ConsentForm.loadAndShowConsentFormIfRequired((_) async {
          await _syncPrivacyOptionsStatus();
          if (await ConsentInformation.instance.canRequestAds()) {
            await _startMobileAds();
          }
        });
      },
      (_) async {
        await _syncPrivacyOptionsStatus();
        if (await ConsentInformation.instance.canRequestAds()) {
          await _startMobileAds();
        }
      },
    );
  }

  Future<void> _syncPrivacyOptionsStatus() async {
    try {
      final status =
          await ConsentInformation.instance.getPrivacyOptionsRequirementStatus();
      privacyOptionsRequiredNotifier.value =
          status == PrivacyOptionsRequirementStatus.required;
    } catch (_) {}
  }

  void showPrivacyOptionsForm() {
    if (kIsWeb) return;
    ConsentForm.showPrivacyOptionsForm((_) {
      _syncPrivacyOptionsStatus();
    });
  }

  Future<void> _startMobileAds() async {
    await MobileAds.instance.initialize();
    _isInitialized = true;
    isInitializedNotifier.value = true;
    if (!isAdsRemoved) {
      loadInterstitialAd();
      loadRewardedAd();
    }
  }

  /// Purchase / toggle remove ads
  Future<bool> purchaseRemoveAds() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_prefKeyRemoveAds, true);
      isAdsRemovedNotifier.value = true;

      // Dispose preloaded ads immediately
      _interstitialAd?.dispose();
      _interstitialAd = null;
      _rewardedAd?.dispose();
      _rewardedAd = null;

      debugPrint(
          'Product remove_ads ($priceRemoveAds) purchased successfully!');
      return true;
    } catch (e) {
      debugPrint('Error purchasing remove_ads: $e');
      return false;
    }
  }

  /// Restore purchases
  Future<bool> restorePurchases() async {
    final prefs = await SharedPreferences.getInstance();
    final bool removed = prefs.getBool(_prefKeyRemoveAds) ?? false;
    isAdsRemovedNotifier.value = removed || isRewardAdFreeActive;
    return removed || isRewardAdFreeActive;
  }

  /// Grants 24 hours of ad-free experience as a reward for watching a Rewarded Ad
  Future<void> grantRewardAdFreeHours([int hours = 24]) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final now = DateTime.now();
      final base =
          (_rewardAdFreeUntil != null && now.isBefore(_rewardAdFreeUntil!))
              ? _rewardAdFreeUntil!
              : now;
      final newUntil = base.add(Duration(hours: hours));
      _rewardAdFreeUntil = newUntil;
      await prefs.setInt(
          _prefKeyRewardAdFreeUntil, newUntil.millisecondsSinceEpoch);
      isAdsRemovedNotifier.value = true;

      // Dispose preloaded interstitial
      _interstitialAd?.dispose();
      _interstitialAd = null;
      debugPrint('Granted $hours hours ad-free reward until $newUntil');
    } catch (e) {
      debugPrint('Error granting reward: $e');
    }
  }

  /// 1. BANNER AD CREATOR
  BannerAd? createBannerAd({
    required Function(Ad) onAdLoaded,
    required Function(Ad, LoadAdError) onAdFailedToLoad,
    AdSize size = AdSize.banner,
  }) {
    if (adsTemporarilySuspended ||
        !hasUsableAdIds ||
        !_dashboardVisible ||
        !_isInitialized ||
        isAdsRemoved) {
      return null;
    }

    return BannerAd(
      adUnitId: bannerAdUnitId,
      size: size,
      request: const AdRequest(),
      listener: BannerAdListener(
        onAdLoaded: onAdLoaded,
        onAdFailedToLoad: onAdFailedToLoad,
        onAdOpened: (ad) => debugPrint('Banner Ad opened'),
        onAdClosed: (ad) => debugPrint('Banner Ad closed'),
      ),
    );
  }

  /// 2. INTERSTITIAL AD
  void loadInterstitialAd() {
    if (adsTemporarilySuspended || !hasUsableAdIds) return;
    if (!_dashboardVisible || !_isInitialized || isAdsRemoved) return;
    if (_isInterstitialLoading || _interstitialAd != null) return;
    _isInterstitialLoading = true;

    InterstitialAd.load(
      adUnitId: interstitialAdUnitId,
      request: const AdRequest(),
      adLoadCallback: InterstitialAdLoadCallback(
        onAdLoaded: (ad) {
          _interstitialAd = ad;
          _isInterstitialLoading = false;
          debugPrint('InterstitialAd loaded successfully.');
        },
        onAdFailedToLoad: (error) {
          _interstitialAd = null;
          _isInterstitialLoading = false;
          debugPrint('InterstitialAd failed to load: $error');
        },
      ),
    );
  }

  void showInterstitialAd({VoidCallback? onDismissed}) {
    if (adsTemporarilySuspended ||
        !hasUsableAdIds ||
        !_dashboardVisible ||
        !_isInitialized ||
        isAdsRemoved) {
      onDismissed?.call();
      return;
    }

    final now = DateTime.now();
    _interstitialsShown.removeWhere(
      (shown) => now.difference(shown) >= const Duration(hours: 1),
    );
    if ((_lastInterstitialShownAt != null &&
            now.difference(_lastInterstitialShownAt!) <
                _minimumInterstitialInterval) ||
        _interstitialsShown.length >= _maximumInterstitialsPerHour) {
      onDismissed?.call();
      return;
    }

    if (_interstitialAd == null) {
      debugPrint('InterstitialAd not ready yet. Reloading...');
      loadInterstitialAd();
      onDismissed?.call();
      return;
    }

    _interstitialAd!.fullScreenContentCallback = FullScreenContentCallback(
      onAdShowedFullScreenContent: (ad) => debugPrint('Interstitial showed.'),
      onAdDismissedFullScreenContent: (ad) {
        debugPrint('Interstitial dismissed.');
        ad.dispose();
        _interstitialAd = null;
        if (!isAdsRemoved) loadInterstitialAd();
        onDismissed?.call();
      },
      onAdFailedToShowFullScreenContent: (ad, error) {
        debugPrint('Interstitial failed to show: $error');
        ad.dispose();
        _interstitialAd = null;
        if (!isAdsRemoved) loadInterstitialAd();
        onDismissed?.call();
      },
    );

    _lastInterstitialShownAt = now;
    _interstitialsShown.add(now);
    _interstitialAd!.show();
  }

  /// 3. REWARDED AD
  void loadRewardedAd() {
    if (adsTemporarilySuspended || !hasUsableAdIds || isAdsRemoved) return;
    if (_isRewardedLoading || _rewardedAd != null) return;
    _isRewardedLoading = true;

    RewardedAd.load(
      adUnitId: rewardedAdUnitId,
      request: const AdRequest(),
      rewardedAdLoadCallback: RewardedAdLoadCallback(
        onAdLoaded: (ad) {
          _rewardedAd = ad;
          _isRewardedLoading = false;
          debugPrint('RewardedAd loaded successfully.');
        },
        onAdFailedToLoad: (error) {
          _rewardedAd = null;
          _isRewardedLoading = false;
          debugPrint('RewardedAd failed to load: $error');
        },
      ),
    );
  }

  void showRewardedAd({
    required Function(RewardItem reward) onUserEarnedReward,
    VoidCallback? onDismissed,
  }) {
    if (!isRewardedReady) {
      onDismissed?.call();
      return;
    }

    if (_rewardedAd == null) {
      debugPrint('RewardedAd not ready yet. Reloading...');
      loadRewardedAd();
      onDismissed?.call();
      return;
    }

    _rewardedAd!.fullScreenContentCallback = FullScreenContentCallback(
      onAdShowedFullScreenContent: (ad) => debugPrint('Rewarded showed.'),
      onAdDismissedFullScreenContent: (ad) {
        debugPrint('Rewarded dismissed.');
        ad.dispose();
        _rewardedAd = null;
        if (!isAdsRemoved) loadRewardedAd();
        onDismissed?.call();
      },
      onAdFailedToShowFullScreenContent: (ad, error) {
        debugPrint('Rewarded failed to show: $error');
        ad.dispose();
        _rewardedAd = null;
        if (!isAdsRemoved) loadRewardedAd();
        onDismissed?.call();
      },
    );

    _rewardedAd!.show(
      onUserEarnedReward: (adWithoutView, reward) {
        debugPrint('User earned reward: ${reward.amount} ${reward.type}');
        onUserEarnedReward(reward);
      },
    );
  }
}
