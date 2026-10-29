import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oxwald_app/ui/theme/app_theme.dart';
import 'package:oxwald_app/ui/widgets/widgets.dart';

import '../helpers.dart';

void main() {
  test('gradientFor is deterministic and from the palette', () {
    expect(CoverArt.gradientFor('abc'), CoverArt.gradientFor('abc'));
    expect(AppColors.coverGradients, contains(CoverArt.gradientFor('xyz')));
    expect(CoverArt.gradientFor(null), AppColors.coverGradients.first);
    expect(CoverArt.gradientFor(''), AppColors.coverGradients.first);
    final distinct = {
      for (var i = 0; i < 50; i++) CoverArt.gradientFor('track-$i'),
    };
    expect(distinct.length, greaterThan(3));
  });

  testWidgets('draws gradient, explicit colours or image', (tester) async {
    final image = MemoryImage(Uint8List(0));
    await pumpApp(
      tester,
      Column(
        children: [
          const CoverArt(seed: 'a', size: 44),
          const CoverArt(
            colors: [Colors.red, Colors.blue],
            size: 60,
            radius: 10,
          ),
          CoverArt(image: image),
        ],
      ),
    );
    final boxes = tester
        .widgetList<DecoratedBox>(
          find.descendant(
            of: find.byType(CoverArt),
            matching: find.byType(DecoratedBox),
          ),
        )
        .map((b) => b.decoration as BoxDecoration)
        .toList();
    expect(
      (boxes[0].gradient! as LinearGradient).colors,
      CoverArt.gradientFor('a'),
    );
    expect((boxes[1].gradient! as LinearGradient).colors, [
      Colors.red,
      Colors.blue,
    ]);
    expect(boxes[2].image!.image, image);
    expect(tester.getSize(find.byType(CoverArt).at(1)), const Size(60, 60));
    tester.takeException(); // empty image bytes fail to decode; irrelevant.
  });
}
