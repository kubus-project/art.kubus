import 'dart:convert';
import 'dart:io';

import 'package:art_kubus/utils/kubus_family_tokens.dart';
import 'package:art_kubus/widgets/common/kubus_family_word.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('the words are the approved marks, square for square', () {
    final data = jsonDecode(
      File('tool/family/kubus_word_cells.json').readAsStringSync(),
    ) as Map<String, dynamic>;
    final words = data['words'] as Map<String, dynamic>;

    expect(words.keys, KubusFamilyMember.values.map((member) => member.name));
    for (final member in KubusFamilyMember.values) {
      final approved = {
        for (final cell in words[member.name] as List<dynamic>)
          if ((cell as List<dynamic>)[2] != 'lid')
            '${cell[0]},${cell[1]},${cell[2]}',
      };
      final drawn = {
        for (var row = 0; row < member.rows.length; row++)
          for (var column = 0; column < member.columns; column++)
            if (member.rows[row][column] case final square when square != '.')
              '$column,$row,${square == 'o' ? 'dot' : 'ink'}',
      };
      expect(drawn, approved, reason: member.name);
    }
    final unit = data['unit'] as Map<String, dynamic>;
    expect(
      KubusFamilyWord.shear,
      closeTo((unit['shear'] as num) / (unit['w'] as num), 1e-6),
    );
    expect(
      KubusFamilyWord.tall,
      closeTo((unit['h'] as num) / (unit['w'] as num), 1e-6),
    );
  });

  test('the burst leaves along the lattice, overshoots and comes home', () {
    final burst = KubusWordBurst(KubusFamilyMember.app)..aimAll();
    var furthest = 0.0;
    for (var frame = 0; frame < 240; frame++) {
      burst.step(1 / 60);
      for (final offset in burst.offsets) {
        if (offset.distance > furthest) furthest = offset.distance;
      }
    }
    expect(furthest, greaterThan(KubusWordBurst.reach * 1.1));
    expect(furthest, lessThan(KubusWordBurst.reach * 1.5));
    for (final offset in burst.offsets) {
      expect(offset.distance, closeTo(KubusWordBurst.reach, 1e-6));
      final slope = offset.dx == 0 ? 0.0 : (offset.dy / offset.dx).abs();
      expect(slope, anyOf(0, closeTo(KubusFamilyWord.shear, 1e-6)));
    }

    burst.home();
    var moving = true;
    for (var frame = 0; frame < 240 && moving; frame++) {
      moving = burst.step(1 / 60);
    }
    expect(moving, isFalse);
    expect(burst.offsets, everyElement(Offset.zero));
  });

  test('a pointer moves the near squares most and every square a little', () {
    final burst = KubusWordBurst(KubusFamilyMember.kubus)..aimAt(Offset.zero);
    for (var frame = 0; frame < 240; frame++) {
      burst.step(1 / 60);
    }
    final reach = burst.offsets.map((offset) => offset.distance).toList();
    expect(reach.first, greaterThan(0.7));
    expect(reach.reduce((a, b) => a < b ? a : b), closeTo(0.9 * 0.35, 0.01));
  });

  testWidgets('a pointer bursts the word with reduced motion on, then it rests',
      (tester) async {
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    await tester.pumpWidget(
      const MaterialApp(
        home: Center(child: KubusFamilyWord(KubusFamilyMember.art)),
      ),
    );
    expect(
      tester.getSize(find.byType(KubusFamilyWord)),
      KubusFamilyWord.sizeOf(KubusFamilyMember.art, 4),
    );

    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: Offset.zero);
    addTearDown(mouse.removePointer);
    await mouse.moveTo(tester.getCenter(find.byType(KubusFamilyWord)));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 16));
    expect(tester.hasRunningAnimations, isTrue);
    await mouse.moveTo(Offset.zero);
    await tester.pumpAndSettle();
    expect(tester.hasRunningAnimations, isFalse);
  });

  testWidgets('only this product keeps its colour; the others are grey',
      (tester) async {
    Future<PaintPattern> dot(KubusFamilyMember member, bool current) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Center(child: KubusFamilyWord(member, current: current)),
        ),
      );
      return paints
        ..path(color: KubusFamilyColors.light.ink)
        ..path(
          color: current
              ? member.color(KubusFamilyColors.light)
              : KubusFamilyColors.light.secondary,
        );
    }

    final word = find.descendant(
      of: find.byType(KubusFamilyWord),
      matching: find.byType(CustomPaint),
    );
    final app = await dot(KubusFamilyMember.app, true);
    expect(tester.renderObject(word), app);
    final node = await dot(KubusFamilyMember.node, false);
    expect(tester.renderObject(word), node);
  });

  testWidgets('the eyes look around and blink without a frame loop',
      (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Center(child: KubusFamilyWord(KubusFamilyMember.sentinel)),
      ),
    );
    expect(tester.hasRunningAnimations, isFalse);
    final word = find.descendant(
      of: find.byType(KubusFamilyWord),
      matching: find.byType(CustomPaint),
    );
    final looks = <double>{};
    var blinks = 0;
    for (var i = 0; i < 400; i++) {
      await tester.pump(const Duration(milliseconds: 50));
      final paths = <Path>[];
      expect(
        tester.renderObject(word),
        paints
          ..everything((method, arguments) {
            if (method == #drawPath) paths.add(arguments.first as Path);
            return true;
          }),
      );
      final pupils = paths.last.getBounds();
      pupils.isEmpty ? blinks++ : looks.add(pupils.left.roundToDouble());
    }
    // Left, ahead and right, one square apart.
    expect(looks.toList()..sort(), hasLength(3));
    expect(blinks, greaterThan(0));
    expect(tester.takeException(), isNull);
  });
}
