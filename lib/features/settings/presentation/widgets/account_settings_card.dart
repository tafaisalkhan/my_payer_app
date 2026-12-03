import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mynamaz_scheduler/core/auth/auth_providers.dart';

class AccountSettingsCard extends ConsumerStatefulWidget {
  const AccountSettingsCard({super.key});

  @override
  ConsumerState<AccountSettingsCard> createState() =>
      _AccountSettingsCardState();
}

class _AccountSettingsCardState extends ConsumerState<AccountSettingsCard> {
  bool _busy = false;

  Future<void> _signIn() async {
    setState(() => _busy = true);
    try {
      await ref.read(authRepositoryProvider).signInWithGoogle();
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not sign in: $error')),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _signOut() async {
    setState(() => _busy = true);
    try {
      await ref.read(authRepositoryProvider).signOut();
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not sign out: $error')),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = ref.watch(authUserProvider);
    final repository = ref.watch(authRepositoryProvider);
    final user = auth.valueOrNull;
    final metadata = user?.userMetadata ?? const <String, dynamic>{};
    final name = metadata['full_name'] as String? ??
        metadata['name'] as String? ??
        user?.email ??
        'Google user';
    final avatar = metadata['avatar_url'] as String?;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            CircleAvatar(
              backgroundImage: avatar == null ? null : NetworkImage(avatar),
              child: avatar == null
                  ? Icon(user == null ? Icons.person_outline : Icons.person)
                  : null,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(user == null ? 'Guest user' : name,
                        style: const TextStyle(fontWeight: FontWeight.bold)),
                    Text(
                      user == null
                          ? 'Data is saved only on this device. Ads remain enabled.'
                          : 'Signed in. Local data remains on this device.',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ]),
            ),
          ]),
          const SizedBox(height: 12),
          if (user == null)
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: _busy || !repository.isConfigured ? null : _signIn,
                icon: const Icon(Icons.login),
                label: Text(_busy
                    ? 'Signing in...'
                    : repository.isConfigured
                        ? 'Continue with Google'
                        : 'Google sign-in needs configuration'),
              ),
            )
          else
            Row(children: [
              const Expanded(
                child: Text('Cloud backup requires an active subscription.'),
              ),
              TextButton(
                onPressed: _busy ? null : _signOut,
                child: const Text('Sign out'),
              ),
            ]),
        ]),
      ),
    );
  }
}
