import 'package:fixit_connect/models.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('service plurals read naturally', () {
    Service s(String noun) => Service(name: noun, noun: noun, category: 'Home repairs', price: 'call-out');
    expect(s('handyman').plural, 'handymen');
    expect(s('fridge technician').plural, 'fridge technicians');
    expect(s('locksmith').plural, 'locksmiths');
  });

  test('price label depends on the service', () {
    expect(priceLabel(150, 'call-out'), 'Call-out P150');
    expect(priceLabel(350, 'from'), 'From P350');
    expect(priceLabel(null, 'from'), 'Price on request');
  });

  test('customer job view with live tracking parses', () {
    final j = Job.fromJson({
      'id': 4821,
      'trade': 'Plumber',
      'status': 'onway',
      'label': 'On the way',
      'area': 'Broadhurst',
      'urgency': 'Now',
      'note': '',
      'distKm': 4.7,
      'etaMin': 13,
      'offerExpires': null,
      'createdAt': 1797185151612,
      'loc': {'lat': -24.641, 'lng': 25.936},
      'landmark': 'Plot 1234',
      'provider': {'id': 'p1', 'name': 'Kabo M', 'trade': 'Plumber', 'rating': 4.86, 'ratingCount': 36, 'fee': 150, 'price': 'call-out', 'phone': '+26772000002'},
      'track': {
        'provider': {'lat': -24.669, 'lng': 25.971},
        'trail': [
          [-24.669, 25.971],
          [-24.668, 25.97]
        ],
        'etaMin': 12,
        'distKm': 4.5
      },
    });
    expect(j.isLive, isTrue);
    expect(j.step, 1);
    expect(j.provider!.firstName, 'Kabo');
    expect(j.track!.trail.length, 2);
    expect(j.track!.provider!.latitude, closeTo(-24.669, 1e-9));
  });

  test('provider view hides the exact pin before acceptance', () {
    final j = Job.fromJson({'id': 1, 'trade': 'Barber', 'status': 'offered', 'loc': null, 'createdAt': 0, 'track': {'area': 'Village', 'distKm': 1.2}});
    expect(j.loc, isNull);
    expect(j.track!.customer, isNull);
  });

  test('profile breakdown always has five rows', () {
    final p = Profile.fromJson({'id': 'p1', 'name': 'Kabo M', 'dist': [3, 1]});
    expect(p.breakdown, [3, 1, 0, 0, 0]);
  });
}
