import 'package:fixit_connect/models.dart';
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

  test('provider application status is read from the server', () {
    final p = ProviderMe.fromJson({
      'id': 'p9', 'name': 'Neo K', 'trade': 'Electrician', 'verified': false, 'licenceNo': 'EL-1',
      'application': {
        'status': 'pending',
        'steps': [
          {'label': 'Application received', 'done': true},
          {'label': 'Documents checked', 'done': false},
        ],
      },
    });
    expect(p.application.status, 'pending');
    expect(p.application.steps.first.done, isTrue);
    expect(p.licenceNo, 'EL-1');
    final r = ProviderMe.fromJson({'id': 'p9', 'name': 'Neo', 'trade': 'Cleaner', 'application': {'status': 'rejected', 'rejectReason': 'Blurry photo'}});
    expect(r.application.rejected, isTrue);
    expect(r.application.rejectReason, 'Blurry photo');
    expect(ProviderMe.fromJson({'id': 'p1', 'name': 'Kabo', 'trade': 'Plumber', 'verified': true}).application.status, 'verified');
  });

  test('a provider has one trade', () {
    final p = ProviderMe.fromJson({'id': 'p1', 'name': 'Kabo', 'trade': 'Plumber', 'verified': true});
    expect(p.trade, 'Plumber');
    final old = ProviderMe.fromJson({'id': 'p2', 'name': 'T', 'trades': ['Tiler', 'Painter']});
    expect(old.trade, 'Tiler', reason: 'older data with a list: the first is the trade');
  });

  test('a job remembers the customer confirmed no problem', () {
    expect(Job.fromJson({'id': 1, 'status': 'rated', 'noProblemAt': 5}).noProblemAt, 5);
    expect(Job.fromJson({'id': 2, 'status': 'rated'}).noProblemAt, isNull);
  });


  test('FixIt Protect and problem reports are read from a job', () {
    final j = Job.fromJson({
      'id': 4821, 'trade': 'Plumber', 'status': 'rated', 'canReport': true,
      'cover': {'name': 'FixIt Protect', 'fee': 0, 'limit': 5000, 'days': 7},
      'query': {
        'id': 'Q101', 'reasonLabel': 'Damage to my property', 'details': 'Kitchen flooded', 'status': 'open',
        'claim': {'amount': 1200, 'status': 'pending'},
        'timeline': [{'at': 1, 'by': 'customer', 'text': 'Kitchen flooded'}, {'at': 2, 'by': 'provider', 'text': 'Old pipe'}],
      },
    });
    expect(j.cover!.feeText, 'Included');
    expect(j.cover!.limitText, 'P5,000');
    expect(j.canReport, isTrue);
    expect(j.query!.open, isTrue);
    expect(j.query!.claimAmount, 1200);
    expect(j.query!.providerReplied, isTrue);
    expect(Job.fromJson({'id': 1, 'status': 'done'}).cover, isNull);
  });
}
