import 'dart:async';

import 'package:in_app_purchase/in_app_purchase.dart';
import 'package:mynamaz_scheduler/core/auth/auth_repository.dart';
import 'package:mynamaz_scheduler/core/config/app_config.dart';
import 'package:mynamaz_scheduler/core/subscription/subscription_entitlement.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class SubscriptionService {
  static const monthlyProductId = 'cloud_plus_monthly';
  static const yearlyProductId = 'cloud_plus_yearly';
  static const productIds = {monthlyProductId, yearlyProductId};
  static const appId = 'namaz';
  static const vipEmail = 'muhammadfaysal.khan7@gmail.com';

  final InAppPurchase billing;

  SubscriptionService({InAppPurchase? billing})
      : billing = billing ?? InAppPurchase.instance;

  SupabaseClient get _client {
    if (!AppConfig.hasSupabaseConfig) {
      throw StateError('Supabase is not configured for this build.');
    }
    return Supabase.instance.client;
  }

  Future<SubscriptionEntitlement> entitlement() async {
    final user = AuthRepository.instance.currentUser;
    if (user == null) return SubscriptionEntitlement.inactive;
    if ((user.email ?? '').trim().toLowerCase() == vipEmail) {
      return const SubscriptionEntitlement(active: true, productId: 'vip');
    }
    if (AppConfig.cloudBackupTestBypass) {
      return const SubscriptionEntitlement(active: true);
    }
    final rows = await _client
        .from('user_entitlements')
        .select()
        .eq('user_id', user.id)
        .eq('entitlement_id', 'cloud_plus')
        .limit(1);
    if (rows.isEmpty) return SubscriptionEntitlement.inactive;
    return SubscriptionEntitlement.fromJson(rows.first);
  }

  Future<Map<String, ProductDetails>> loadProducts() async {
    if (!await billing.isAvailable()) return const {};
    final result = await billing.queryProductDetails(productIds);
    if (result.error != null) throw StateError(result.error!.message);
    return {for (final product in result.productDetails) product.id: product};
  }

  Future<bool> buy(ProductDetails product) async {
    if (AuthRepository.instance.currentUser == null) {
      throw StateError('Sign in with Google before subscribing.');
    }
    return billing.buyNonConsumable(
      purchaseParam: PurchaseParam(productDetails: product),
    );
  }

  Future<SubscriptionEntitlement> verifyPurchase(
      PurchaseDetails purchase) async {
    final user = AuthRepository.instance.currentUser;
    if (user == null) throw StateError('Your Google session has ended.');
    if (!productIds.contains(purchase.productID)) {
      throw StateError('Unknown subscription product.');
    }
    final response = await _client.functions.invoke(
      'verify-play-subscription',
      body: {
        'appId': appId,
        'productId': purchase.productID,
        'purchaseToken': purchase.verificationData.serverVerificationData,
      },
    );
    if (response.status != 200 || response.data is! Map) {
      throw StateError('Subscription verification failed.');
    }
    final data = Map<String, dynamic>.from(response.data as Map);
    if (data['active'] != true) {
      throw StateError('Google Play did not confirm an active subscription.');
    }
    return entitlement();
  }
}
