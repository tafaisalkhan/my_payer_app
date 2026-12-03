class SubscriptionEntitlement {
  final bool active;
  final String? productId;
  final DateTime? expiresAt;

  const SubscriptionEntitlement({
    required this.active,
    this.productId,
    this.expiresAt,
  });

  static const inactive = SubscriptionEntitlement(active: false);

  factory SubscriptionEntitlement.fromJson(Map<String, dynamic> json) {
    final expiry = DateTime.tryParse(json['expires_at'] as String? ?? '');
    final status = json['status'] as String?;
    return SubscriptionEntitlement(
      active: status == 'active' &&
          expiry != null &&
          expiry.isAfter(DateTime.now().toUtc()),
      productId: json['product_id'] as String?,
      expiresAt: expiry,
    );
  }
}
