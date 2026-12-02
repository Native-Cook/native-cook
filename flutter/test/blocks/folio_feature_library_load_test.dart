import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/dashboards/folio_feature_library/demo.dart';
import 'package:native_cook_free_flutter/blocks/dashboards/folio_feature_library/parts.dart';

import '../support/port_support.dart';

// Its own file (own isolate): the main test file preloads the pictures, which would hide a block
// that never asks for them itself.
void main() {
  testWidgets('the block loads its pictures itself', (tester) async {
    await preparePort(tester);
    expect(FolioFeatureLibraryResources.started, isFalse);
    await tester.pumpWidget(portView(const FolioFeatureLibraryDemo()));
    expect(FolioFeatureLibraryResources.started, isTrue);
  });
}
