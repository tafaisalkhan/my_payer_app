import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mynamaz_scheduler/core/auth/auth_providers.dart';
import 'package:mynamaz_scheduler/core/backup/cloud_backup_service.dart';
import 'package:mynamaz_scheduler/core/backup/local_backup_service.dart';
import 'package:mynamaz_scheduler/core/subscription/subscription_providers.dart';
import 'package:mynamaz_scheduler/core/subscription/subscription_service.dart';

class BackupSubscriptionCard extends ConsumerStatefulWidget {
  const BackupSubscriptionCard({super.key});

  @override
  ConsumerState<BackupSubscriptionCard> createState() =>
      _BackupSubscriptionCardState();
}

class _BackupSubscriptionCardState
    extends ConsumerState<BackupSubscriptionCard> {
  bool _busy = false;

  Future<void> _run(Future<String> Function() action) async {
    setState(() => _busy = true);
    try {
      final message = await action();
      if (mounted) {
        ScaffoldMessenger.of(context)
          ..clearSnackBars()
          ..showSnackBar(SnackBar(content: Text(message)));
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context)
          ..clearSnackBars()
          ..showSnackBar(SnackBar(content: Text('$error')));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _localBackup() => _run(() async {
        await LocalBackupService().shareBackup();
        return 'Local .bin backup created.';
      });

  Future<void> _localRestore() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Restore local backup?'),
        content: const Text(
          'Current prayer, Quran, and task data will be replaced. A safety copy of the current database is created first.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Choose .bin'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    await _run(() async {
      final restored = await LocalBackupService().pickAndRestore();
      return restored
          ? 'Backup restored. Restart the app to refresh every screen.'
          : 'Restore canceled.';
    });
  }

  @override
  Widget build(BuildContext context) {
    final subscription = ref.watch(subscriptionProvider);
    final user = ref.watch(authUserProvider).valueOrNull;
    final entitled = subscription.entitlement.active;
    final monthly = subscription.products[SubscriptionService.monthlyProductId];
    final yearly = subscription.products[SubscriptionService.yearlyProductId];

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Icon(
              entitled ? Icons.cloud_done : Icons.cloud_outlined,
              color: Theme.of(context).colorScheme.primary,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                entitled ? 'Cloud Plus active' : 'Backup & Cloud Plus',
                style: Theme.of(context)
                    .textTheme
                    .titleMedium
                    ?.copyWith(fontWeight: FontWeight.bold),
              ),
            ),
            if (entitled) const Chip(label: Text('NO ADS')),
          ]),
          const SizedBox(height: 6),
          const Text(
            'Local .bin backup is free for everyone. Cloud ZIP backup, restore, and no ads require a subscription.',
          ),
          const SizedBox(height: 12),
          Wrap(spacing: 8, runSpacing: 8, children: [
            OutlinedButton.icon(
              onPressed: _busy ? null : _localBackup,
              icon: const Icon(Icons.archive_outlined),
              label: const Text('Create local .bin'),
            ),
            OutlinedButton.icon(
              onPressed: _busy ? null : _localRestore,
              icon: const Icon(Icons.restore),
              label: const Text('Restore local .bin'),
            ),
          ]),
          const Divider(height: 28),
          if (user == null)
            const Text(
                'Sign in with Google above to subscribe and use cloud backup.')
          else if (!entitled) ...[
            Row(children: [
              Expanded(
                child: _PlanButton(
                  title: 'Monthly',
                  price: monthly?.price ?? r'$0.99 / month',
                  onPressed: subscription.loading
                      ? null
                      : () => ref
                          .read(subscriptionProvider.notifier)
                          .buy(SubscriptionService.monthlyProductId),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _PlanButton(
                  title: 'Yearly',
                  price: yearly?.price ?? r'$6.99 / year',
                  onPressed: subscription.loading
                      ? null
                      : () => ref
                          .read(subscriptionProvider.notifier)
                          .buy(SubscriptionService.yearlyProductId),
                ),
              ),
            ]),
            TextButton(
              onPressed: subscription.loading
                  ? null
                  : () => ref.read(subscriptionProvider.notifier).restore(),
              child: const Text('Restore subscription'),
            ),
          ] else ...[
            Wrap(spacing: 8, runSpacing: 8, children: [
              FilledButton.icon(
                onPressed: _busy
                    ? null
                    : () => _run(() => CloudBackupService().upload()),
                icon: const Icon(Icons.cloud_upload_outlined),
                label: const Text('Back up now'),
              ),
              OutlinedButton.icon(
                onPressed: _busy
                    ? null
                    : () => _run(() => CloudBackupService().restore()),
                icon: const Icon(Icons.cloud_download_outlined),
                label: const Text('Restore cloud ZIP'),
              ),
            ]),
          ],
          if (subscription.loading) const LinearProgressIndicator(),
          if (subscription.message != null) ...[
            const SizedBox(height: 8),
            Text(
              subscription.message!,
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
        ]),
      ),
    );
  }
}

class _PlanButton extends StatelessWidget {
  final String title;
  final String price;
  final VoidCallback? onPressed;

  const _PlanButton({
    required this.title,
    required this.price,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) => FilledButton.tonal(
        onPressed: onPressed,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Column(children: [
            Text(title, style: const TextStyle(fontWeight: FontWeight.bold)),
            Text(price, style: Theme.of(context).textTheme.bodySmall),
          ]),
        ),
      );
}
