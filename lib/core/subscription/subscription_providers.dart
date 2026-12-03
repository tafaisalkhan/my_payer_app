import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:in_app_purchase/in_app_purchase.dart';
import 'package:mynamaz_scheduler/core/ads/ad_service.dart';
import 'package:mynamaz_scheduler/core/auth/auth_providers.dart';
import 'package:mynamaz_scheduler/core/subscription/subscription_entitlement.dart';
import 'package:mynamaz_scheduler/core/subscription/subscription_service.dart';

class SubscriptionState {
  final SubscriptionEntitlement entitlement;
  final Map<String, ProductDetails> products;
  final bool loading;
  final String? message;

  const SubscriptionState({
    this.entitlement = SubscriptionEntitlement.inactive,
    this.products = const {},
    this.loading = true,
    this.message,
  });

  SubscriptionState copyWith({
    SubscriptionEntitlement? entitlement,
    Map<String, ProductDetails>? products,
    bool? loading,
    String? message,
    bool clearMessage = false,
  }) =>
      SubscriptionState(
        entitlement: entitlement ?? this.entitlement,
        products: products ?? this.products,
        loading: loading ?? this.loading,
        message: clearMessage ? null : message ?? this.message,
      );
}

class SubscriptionNotifier extends StateNotifier<SubscriptionState> {
  final SubscriptionService service;
  late final StreamSubscription<List<PurchaseDetails>> _purchaseSubscription;

  SubscriptionNotifier(this.service) : super(const SubscriptionState()) {
    _purchaseSubscription = service.billing.purchaseStream.listen(
      _handlePurchases,
      onError: (Object error) => state = state.copyWith(
        loading: false,
        message: 'Google Play error: $error',
      ),
    );
    unawaited(refresh());
  }

  Future<void> refresh() async {
    state = state.copyWith(loading: true, clearMessage: true);
    try {
      final results = await Future.wait([
        service.entitlement(),
        service.loadProducts(),
      ]);
      final entitlement = results[0] as SubscriptionEntitlement;
      AdService.instance.setSubscriptionEntitled(entitlement.active);
      state = state.copyWith(
        entitlement: entitlement,
        products: results[1] as Map<String, ProductDetails>,
        loading: false,
      );
    } catch (error) {
      state = state.copyWith(loading: false, message: '$error');
    }
  }

  Future<void> buy(String productId) async {
    final product = state.products[productId];
    if (product == null) {
      state = state.copyWith(
        message: 'This subscription is not available from Google Play yet.',
      );
      return;
    }
    state = state.copyWith(loading: true, clearMessage: true);
    try {
      if (!await service.buy(product)) {
        state = state.copyWith(
          loading: false,
          message: 'Google Play could not start the purchase.',
        );
      }
    } catch (error) {
      state = state.copyWith(loading: false, message: '$error');
    }
  }

  Future<void> restore() async {
    state = state.copyWith(loading: true, clearMessage: true);
    try {
      await service.billing.restorePurchases();
    } catch (error) {
      state = state.copyWith(loading: false, message: '$error');
    }
  }

  Future<void> _handlePurchases(List<PurchaseDetails> purchases) async {
    for (final purchase in purchases) {
      if (!SubscriptionService.productIds.contains(purchase.productID)) {
        continue;
      }
      try {
        if (purchase.status == PurchaseStatus.purchased ||
            purchase.status == PurchaseStatus.restored) {
          final entitlement = await service.verifyPurchase(purchase);
          AdService.instance.setSubscriptionEntitled(entitlement.active);
          state = state.copyWith(
            entitlement: entitlement,
            loading: false,
            message: 'Subscription active. Cloud backup and no ads enabled.',
          );
        } else if (purchase.status == PurchaseStatus.error) {
          state = state.copyWith(
            loading: false,
            message: purchase.error?.message ?? 'Purchase failed.',
          );
        } else if (purchase.status == PurchaseStatus.canceled) {
          state = state.copyWith(
            loading: false,
            message: 'Purchase canceled.',
          );
        }
      } finally {
        if (purchase.pendingCompletePurchase) {
          await service.billing.completePurchase(purchase);
        }
      }
    }
  }

  @override
  void dispose() {
    _purchaseSubscription.cancel();
    super.dispose();
  }
}

final subscriptionServiceProvider = Provider<SubscriptionService>((ref) {
  return SubscriptionService();
});

final subscriptionProvider =
    StateNotifierProvider<SubscriptionNotifier, SubscriptionState>((ref) {
  ref.watch(authUserProvider);
  return SubscriptionNotifier(ref.watch(subscriptionServiceProvider));
});
