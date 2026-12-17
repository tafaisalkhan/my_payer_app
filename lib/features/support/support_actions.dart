import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:in_app_purchase/in_app_purchase.dart';
import 'package:mynamaz_scheduler/core/ads/ad_service.dart';

enum SupportAction { progress, rate, share, coffee }

/// Offers the support prompts in a predictable rotation each time the
/// dashboard is entered. Ad-related prompts are intentionally handled by
/// AdService so they can stay hidden when ads are unavailable.
class SupportPromptSession {
  bool _pending = false;
  String _path = '';
  int _nextAction = 0;

  static const _rotation = [
    SupportAction.progress,
    SupportAction.share,
    SupportAction.coffee,
    SupportAction.rate,
  ];

  void visit(String path) {
    if (_path == path) return;
    _path = path;
    _pending = path == '/dashboard';
  }

  SupportAction? claim() {
    if (!_pending) return null;
    _pending = false;
    for (var i = 0; i < _rotation.length; i++) {
      final action = _rotation[_nextAction];
      _nextAction = (_nextAction + 1) % _rotation.length;
      if (action == SupportAction.rate && AdService.instance.appRated) {
        continue;
      }
      if (action == SupportAction.coffee &&
          AdService.instance.coffeePurchased) {
        continue;
      }
      return action;
    }
    return null;
  }
}

final supportRouteObserver = RouteObserver<PageRoute<dynamic>>();

final supportPromptSessionProvider = Provider((ref) => SupportPromptSession());

enum CoffeeStatus {
  loading,
  ready,
  pending,
  purchased,
  unavailable,
  canceled,
  error
}

class CoffeeState {
  final CoffeeStatus status;
  final ProductDetails? product;
  final String? message;
  final bool preview;
  const CoffeeState({
    this.status = CoffeeStatus.loading,
    this.product,
    this.message,
    this.preview = false,
  });

  CoffeeState copyWith({
    CoffeeStatus? status,
    ProductDetails? product,
    String? message,
    bool? preview,
  }) {
    return CoffeeState(
      status: status ?? this.status,
      product: product ?? this.product,
      message: message ?? this.message,
      preview: preview ?? this.preview,
    );
  }
}

class SupportActions extends StateNotifier<CoffeeState> {
  static const coffeeProductId = 'cofee';
  static const _channel = MethodChannel('com.mynamaz.scheduler/support');
  final bool preview;
  final InAppPurchase _billing;
  StreamSubscription<List<PurchaseDetails>>? _subscription;
  bool _started = false;

  SupportActions({this.preview = false, InAppPurchase? billing})
      : _billing = billing ?? InAppPurchase.instance,
        super(CoffeeState(preview: preview)) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(initialize());
    });
  }

  Future<void> initialize() async {
    if (_started || !mounted) return;
    _started = true;
    if (preview) {
      state =
          const CoffeeState(status: CoffeeStatus.unavailable, preview: true);
      return;
    }
    try {
      _subscription = _billing.purchaseStream.listen((purchases) {
        unawaited(_purchasesUpdated(purchases));
      }, onError: (Object _) {
        if (mounted) {
          state = CoffeeState(
            status: CoffeeStatus.error,
            product: state.product,
            message:
                'Google Play checkout is unavailable. Please try again later.',
          );
        }
      });
      if (!await _billing.isAvailable().timeout(const Duration(seconds: 10))) {
        if (mounted) {
          state = CoffeeState(
            status: CoffeeStatus.unavailable,
          );
        }
        return;
      }
      final response = await _billing.queryProductDetails(
          {coffeeProductId}).timeout(const Duration(seconds: 15));
      if (!mounted) return;
      final products =
          response.productDetails.where((p) => p.id == coffeeProductId);
      if (response.error != null || products.isEmpty) {
        state = CoffeeState(
          status: CoffeeStatus.unavailable,
        );
      } else {
        state = CoffeeState(
          status: state.status == CoffeeStatus.pending ||
                  state.status == CoffeeStatus.purchased
              ? state.status
              : CoffeeStatus.ready,
          product: products.first,
        );
      }
    } catch (_) {
      if (mounted) {
        state = CoffeeState(
          status: CoffeeStatus.unavailable,
        );
      }
    }
  }

  Future<void> _purchasesUpdated(List<PurchaseDetails> purchases) async {
    for (final purchase
        in purchases.where((p) => p.productID == coffeeProductId)) {
      try {
        if (purchase.status == PurchaseStatus.pending) {
          if (mounted) {
            state = CoffeeState(
              status: CoffeeStatus.pending,
              product: state.product,
            );
          }
          continue;
        }
        if (purchase.pendingCompletePurchase &&
            (purchase.status == PurchaseStatus.purchased ||
                purchase.status == PurchaseStatus.restored)) {
          await _billing.completePurchase(purchase);
        }
        if (purchase.status == PurchaseStatus.purchased ||
            purchase.status == PurchaseStatus.restored) {
          await AdService.instance.markCoffeePurchased();
        }
        if (!mounted) return;
        final status = switch (purchase.status) {
          PurchaseStatus.purchased => CoffeeStatus.purchased,
          PurchaseStatus.canceled => CoffeeStatus.canceled,
          PurchaseStatus.error => CoffeeStatus.error,
          _ => CoffeeStatus.ready,
        };
        state = CoffeeState(
          status: status,
          product: state.product,
          message: status == CoffeeStatus.error
              ? 'Payment was not completed. Please try again.'
              : null,
        );
      } catch (_) {
        if (mounted) {
          state = CoffeeState(
            status: CoffeeStatus.error,
            product: state.product,
            message: 'We could not confirm checkout. Please try again later.',
          );
        }
      }
    }
  }

  Future<void> buyCoffee() async {
    if (preview ||
        state.product == null ||
        state.status == CoffeeStatus.pending) {
      return;
    }
    final product = state.product!;
    state = CoffeeState(
      status: CoffeeStatus.pending,
      product: product,
    );
    try {
      final started = await _billing.buyConsumable(
          purchaseParam: PurchaseParam(productDetails: product));
      if (!started && mounted) {
        state = CoffeeState(
          status: CoffeeStatus.error,
          product: product,
          message: 'Checkout could not open. Please try again.',
        );
      }
    } catch (_) {
      if (mounted) {
        state = CoffeeState(
          status: CoffeeStatus.error,
          product: product,
          message:
              'Google Play checkout is unavailable. Please try again later.',
        );
      }
    }
  }

  static Future<int?> availableUpdate() async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return null;
    try {
      return await _channel.invokeMethod<int>('checkForAppUpdate');
    } on PlatformException {
      return null;
    } on MissingPluginException {
      return null;
    }
  }

  static Future<void> openUpdate() async {
    if (await _channel.invokeMethod<bool>('startAppUpdate') != true) {
      await _channel.invokeMethod<void>('rateApp');
    }
  }

  Future<void> rate() => _channel.invokeMethod<void>('rateApp');
  Future<void> share() => _channel.invokeMethod<void>('shareApp');

  @override
  void dispose() {
    _subscription?.cancel();
    super.dispose();
  }
}

final supportActionsProvider =
    StateNotifierProvider<SupportActions, CoffeeState>(
        (ref) => SupportActions());
