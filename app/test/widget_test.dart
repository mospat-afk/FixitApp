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

  test('countdowns show minutes and seconds', () {
    expect(countdown(const Duration(minutes: 5)), '5:00');
    expect(countdown(const Duration(seconds: 65)), '1:05');
    expect(countdown(const Duration(seconds: -3)), '0:00');
  });

  test('ads read from the server', () {
    final ad = Ad.fromJson({'id': 'ad1', 'advertiser': 'Mmila Paint Co.', 'headline': '10% off', 'color': '#0F8A5F', 'sample': true});
    expect(ad.colorValue, 0xFF0F8A5F);
    expect(ad.cta, 'Learn more');
    expect(ad.sample, isTrue);
    expect(Ad.fromJson({'id': 'ad2', 'color': 'bad'}).colorValue, 0xFF1F6FB2);
  });

  test('a job booked for someone without a smartphone', () {
    final j = Job.fromJson({'id': 3, 'status': 'onway', 'forOther': {'name': 'Mma Dineo Kgari', 'phone': '+26771234567', 'code': '5500'}});
    expect(j.forOther!.firstName, 'Mma Dineo', reason: 'a title stays with the name');
    expect(shortName('Dineo Kgari'), 'Dineo');
    expect(shortName('Rra. Pule'), 'Rra. Pule');
    expect(j.forOther!.phoneText, '+267 71 234 567');
    expect(j.forOther!.code, '5500');
    expect(j.forOther!.canText, isTrue);
    expect(j.forOther!.sms, isNull);
    expect(OnBehalf.fromJson({'phone': '+2673912345', 'sms': null}).canText, isFalse, reason: 'landline');
    expect(OnBehalf.fromJson({'phone': '+26771234567', 'sms': 'sent'}).sms, 'sent');
    expect(OnBehalf.fromJson({'phone': '+2673912345'}).phoneText, '+267 391 2345');
    final offer = Job.fromJson({'id': 4, 'status': 'offered', 'forOther': {'name': null, 'phone': null, 'code': null}});
    expect(offer.forOther, isNotNull, reason: 'the provider knows before accepting');
    expect(offer.forOther!.phone, isNull);
    expect(Job.fromJson({'id': 5, 'status': 'onway'}).forOther, isNull);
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
