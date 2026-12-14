import 'package:fixit_connect/ui/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('theme uses the FixIt orange for primary actions', () {
    final t = buildTheme();
    expect(t.colorScheme.primary, Brand.orange);
    expect(t.useMaterial3, isTrue);
  });

  test('every category has its own colour', () {
    expect(Brand.categoryColors.length, 4);
    expect(Brand.forCategory('Beauty and grooming'), isNot(Brand.forCategory('Home repairs')));
    expect(Brand.forCategory('unknown'), isA<Color>());
  });
}
