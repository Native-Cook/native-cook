import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/splash/spin_to_logo_splash/demo.dart';
import 'package:native_cook_free_flutter/blocks/splash/spin_to_logo_splash/spin_to_logo_splash.dart';

import '../support/port_support.dart';

void main() {
  testWidgets('the block starts loading its model itself', (tester) async {
    await preparePort(tester);
    await tester.pumpWidget(portView(const SpinToLogoSplashDemo()));
    final SpinToLogoSplashState state = tester.state(
      find.byType(SpinToLogoSplash),
    );
    expect(state.started, isTrue);
  });
}
