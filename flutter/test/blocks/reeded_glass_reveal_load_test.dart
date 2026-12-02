import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/cards/reeded_glass_reveal/demo.dart';
import 'package:native_cook_free_flutter/blocks/cards/reeded_glass_reveal/reeded_glass_reveal.dart';

import '../support/port_support.dart';

void main() {
  testWidgets('the block loads its own shaders and portrait', (tester) async {
    await preparePort(tester);
    await tester.pumpWidget(portView(const ReededGlassRevealDemo()));
    final state = tester.state<ReededGlassRevealState>(
      find.byType(ReededGlassReveal),
    );
    expect(state.started, isTrue);
  });
}
