import 'package:flutter_test/flutter_test.dart';
import 'package:mynamaz_scheduler/features/support/support_actions.dart';

void main() {
  test('support prompts rotate in sequence without random repeats', () {
    final session = SupportPromptSession();
    final actions = <SupportAction>[];

    for (var i = 0; i < 4; i++) {
      session.visit('/tab');
      session.visit('/dashboard');
      actions.add(session.claim()!);
    }

    expect(actions, [
      SupportAction.share,
      SupportAction.coffee,
      SupportAction.rate,
      SupportAction.share,
    ]);
  });
}
