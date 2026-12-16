import 'package:latlong2/latlong.dart';

double? _d(Object? v) => v is num ? v.toDouble() : null;
int? _i(Object? v) => v is num ? v.round() : null;
String _s(Object? v, [String fallback = '']) => v is String ? v : fallback;
List<String> _strings(Object? v) => v is List ? v.whereType<String>().toList() : <String>[];
/// A provider's one trade. Older servers may also send a `trades` list: its first entry is the trade.
String _trade(Map<String, dynamic> j) {
  final one = _s(j['trade']);
  if (one.isNotEmpty) return one;
  final list = _strings(j['trades']);
  return list.isEmpty ? '' : list.first;
}

LatLng? parseLatLng(Object? v) {
  if (v is Map && v['lat'] is num && v['lng'] is num) {
    return LatLng((v['lat'] as num).toDouble(), (v['lng'] as num).toDouble());
  }
  if (v is List && v.length >= 2 && v[0] is num && v[1] is num) {
    return LatLng((v[0] as num).toDouble(), (v[1] as num).toDouble());
  }
  return null;
}

class Service {
  Service({required this.name, required this.noun, required this.category, required this.price});
  factory Service.fromJson(Map<String, dynamic> j) =>
      Service(name: _s(j['name']), noun: _s(j['noun']), category: _s(j['cat']), price: _s(j['price'], 'call-out'));

  final String name;
  final String noun;
  final String category;
  final String price; // 'call-out' or 'from'

  String get plural {
    if (noun.endsWith('man')) return '${noun.substring(0, noun.length - 3)}men';
    if (noun.endsWith('s') || noun.endsWith('sh') || noun.endsWith('ch')) return '${noun}es';
    return '${noun}s';
  }
}

String priceLabel(int? fee, String price) {
  if (fee == null) return 'Price on request';
  return price == 'from' ? 'From P$fee' : 'Call-out P$fee';
}

class ProviderMe {
  ProviderMe.fromJson(Map<String, dynamic> j)
      : id = _s(j['id']),
        name = _s(j['name']),
        trade = _trade(j),
        verified = j['verified'] == true,
        online = j['online'] == true,
        rating = _d(j['rating']) ?? 0,
        ratingCount = _i(j['ratingCount']) ?? 0,
        fee = _i(j['fee']),
        price = _s(j['price'], 'call-out'),
        bio = _s(j['bio']),
        years = _i(j['years']) ?? 0,
        languages = _strings(j['languages']),
        checks = _strings(j['checks']),
        location = parseLatLng(j),
        licenceNo = j['licenceNo'] as String?,
        application = j['application'] is Map<String, dynamic>
            ? Application.fromJson(j['application'] as Map<String, dynamic>)
            : Application.fallback(j['verified'] == true);

  final String id, name, trade, price, bio;
  final String? licenceNo;
  final Application application;
  final bool verified, online;
  final double rating;
  final int ratingCount, years;
  final int? fee;
  final List<String> languages, checks;
  final LatLng? location;
}

/// Where a provider's application stands: pending (with its steps), verified or rejected.
class Application {
  Application.fromJson(Map<String, dynamic> j)
      : status = _s(j['status'], 'pending'),
        rejectReason = j['rejectReason'] as String?,
        appliedAt = _i(j['appliedAt']),
        steps = j['steps'] is List
            ? [for (final x in (j['steps'] as List).whereType<Map<String, dynamic>>()) (label: _s(x['label']), done: x['done'] == true)]
            : const [];

  Application.fallback(bool verified)
      : status = verified ? 'verified' : 'pending',
        rejectReason = null,
        appliedAt = null,
        steps = const [];

  final String status;
  final String? rejectReason;
  final int? appliedAt;
  final List<({String label, bool done})> steps;

  bool get rejected => status == 'rejected';
}

class Me {
  Me.fromJson(Map<String, dynamic> j)
      : phone = _s(j['phone']),
        name = j['name'] as String?,
        role = _s(j['role'], 'customer'),
        locationConsent = j['locationConsent'] as String?,
        provider = j['provider'] is Map<String, dynamic> ? ProviderMe.fromJson(j['provider'] as Map<String, dynamic>) : null;

  final String phone, role;
  final String? name, locationConsent;
  final ProviderMe? provider;

  bool get isProvider => role == 'provider';
  String get firstName => (name == null || name!.trim().isEmpty) ? 'there' : name!.trim().split(' ').first;
  String get localPhone => phone.replaceFirst('+267', '');
}

class Review {
  Review.fromJson(Map<String, dynamic> j)
      : stars = _i(j['stars']) ?? 0,
        text = _s(j['text']),
        by = _s(j['by'], 'Customer'),
        daysAgo = _i(j['daysAgo']) ?? 0;

  final int stars, daysAgo;
  final String text, by;

  String get ago {
    if (daysAgo <= 0) return 'today';
    if (daysAgo == 1) return 'yesterday';
    if (daysAgo < 14) return '$daysAgo days ago';
    return '${(daysAgo / 7).round()} weeks ago';
  }
}

/// A provider in search results.
class MatchItem {
  MatchItem.fromJson(Map<String, dynamic> j)
      : id = _s(j['id']),
        name = _s(j['name']),
        trade = _trade(j),
        rating = _d(j['rating']) ?? 0,
        ratingCount = _i(j['ratingCount']) ?? 0,
        fee = _i(j['fee']),
        price = _s(j['price'], 'call-out'),
        verified = j['verified'] == true,
        km = _d(j['km']) ?? 0,
        eta = _i(j['eta']) ?? 0,
        latestReview = j['latestReview'] is Map<String, dynamic> ? Review.fromJson(j['latestReview'] as Map<String, dynamic>) : null;

  final String id, name, trade, price;
  final double rating, km;
  final int ratingCount, eta;
  final int? fee;
  final bool verified;
  final Review? latestReview;

  String get firstName => name.split(' ').first;
}

/// A dot on the customer's map: rounded to about 500 m on the server.
class NearbyDot {
  NearbyDot.fromJson(Map<String, dynamic> j)
      : trade = _s(j['trade']),
        point = parseLatLng(j) ?? const LatLng(0, 0),
        km = _d(j['km']) ?? 0;

  final String trade;
  final LatLng point;
  final double km;
}

class Profile {
  Profile.fromJson(Map<String, dynamic> j)
      : id = _s(j['id']),
        name = _s(j['name']),
        trade = _trade(j),
        category = _s(j['category']),
        price = _s(j['price'], 'call-out'),
        fee = _i(j['fee']),
        rating = _d(j['rating']) ?? 0,
        ratingCount = _i(j['ratingCount']) ?? 0,
        breakdown = List<int>.generate(5, (i) => j['dist'] is List && (j['dist'] as List).length > i ? (_i((j['dist'] as List)[i]) ?? 0) : 0),
        years = _i(j['years']) ?? 0,
        languages = _strings(j['languages']),
        bio = _s(j['bio']),
        checks = _strings(j['checks']),
        areas = _strings(j['areas']),
        online = j['online'] == true,
        busy = j['busy'] == true,
        jobsDone = _i(j['jobsDone']) ?? 0,
        km = _d(j['km']),
        eta = _i(j['eta']),
        reviews = j['reviews'] is List
            ? (j['reviews'] as List).whereType<Map<String, dynamic>>().map(Review.fromJson).toList()
            : <Review>[];

  final String id, name, trade, category, price, bio;
  final int? fee, eta;
  final double rating;
  final double? km;
  final int ratingCount, years, jobsDone;
  final List<int> breakdown; // counts of 5, 4, 3, 2, 1 stars
  final List<String> languages, checks, areas;
  final bool online, busy;
  final List<Review> reviews;

  String get firstName => name.split(' ').first;
  bool get bookable => online && !busy;
}

class JobProvider {
  JobProvider.fromJson(Map<String, dynamic> j)
      : id = _s(j['id']),
        name = _s(j['name']),
        trade = _s(j['trade']),
        rating = _d(j['rating']) ?? 0,
        ratingCount = _i(j['ratingCount']) ?? 0,
        fee = _i(j['fee']),
        price = _s(j['price'], 'call-out'),
        phone = j['phone'] as String?;

  final String id, name, trade, price;
  final double rating;
  final int ratingCount;
  final int? fee;
  final String? phone;

  String get firstName => name.split(' ').first;
}

/// Live tracking data, already filtered by the server for whoever is asking.
class Track {
  Track.fromJson(Map<String, dynamic> j)
      : provider = parseLatLng(j['provider']),
        customer = parseLatLng(j['customer']),
        trail = j['trail'] is List ? (j['trail'] as List).map(parseLatLng).whereType<LatLng>().toList() : <LatLng>[],
        etaMin = _i(j['etaMin']),
        distKm = _d(j['distKm']),
        landmark = j['landmark'] as String?;

  final LatLng? provider, customer;
  final List<LatLng> trail;
  final int? etaMin;
  final double? distKm;
  final String? landmark;
}

class Job {
  Job.fromJson(Map<String, dynamic> j)
      : id = _i(j['id']) ?? 0,
        trade = _s(j['trade']),
        status = _s(j['status']),
        label = _s(j['label']),
        area = _s(j['area']),
        urgency = _s(j['urgency'], 'Now'),
        note = _s(j['note']),
        distKm = _d(j['distKm']),
        etaMin = _i(j['etaMin']),
        offerExpires = _i(j['offerExpires']) == null ? null : DateTime.fromMillisecondsSinceEpoch(_i(j['offerExpires'])!),
        createdAt = DateTime.fromMillisecondsSinceEpoch(_i(j['createdAt']) ?? 0),
        rating = _i(j['rating']),
        loc = parseLatLng(j['loc']),
        landmark = j['landmark'] as String?,
        provider = j['provider'] is Map<String, dynamic> ? JobProvider.fromJson(j['provider'] as Map<String, dynamic>) : null,
        customerName = j['customerName'] as String?,
        customerPhone = j['customerPhone'] as String?,
        track = j['track'] is Map<String, dynamic> ? Track.fromJson(j['track'] as Map<String, dynamic>) : null,
        hasPhoto = j['hasPhoto'] == true,
        shared = j['shared'] == true,
        customerRating = _i(j['customerRating']),
        cover = j['cover'] is Map<String, dynamic> ? Cover.fromJson(j['cover'] as Map<String, dynamic>) : null,
        canReport = j['canReport'] == true,
        followUpOf = _i(j['followUpOf']),
        noProblemAt = _i(j['noProblemAt']),
        forOther = j['forOther'] is Map<String, dynamic> ? OnBehalf.fromJson(j['forOther'] as Map<String, dynamic>) : null,
        query = j['query'] is Map<String, dynamic> ? Query.fromJson(j['query'] as Map<String, dynamic>) : null;

  /// FixIt Protect terms fixed when this job was booked; null if the customer turned it off.
  final Cover? cover;

  /// The customer may report a problem now (from arrival until the cover window closes).
  final bool canReport;

  /// Set on a free follow-up job sent after an upheld query.
  final int? followUpOf;

  /// When the customer confirmed there was no problem with this job (FixIt Protect still covers it).
  final int? noProblemAt;

  /// Set when the customer booked for someone without a smartphone.
  final OnBehalf? forOther;

  /// The latest problem report on this job, if any.
  final Query? query;

  final int id;
  final bool hasPhoto, shared;
  final int? customerRating;
  final String trade, status, label, area, urgency, note;
  final double? distKm;
  final int? etaMin, rating;
  final DateTime? offerExpires;
  final DateTime createdAt;
  final LatLng? loc;
  final String? landmark, customerName, customerPhone;
  final JobProvider? provider;
  final Track? track;

  bool get isActive => const ['offered', 'onway', 'arrived', 'done', 'unmatched'].contains(status);
  bool get isLive => status == 'onway' || status == 'arrived';

  /// 0 waiting, 1 on the way, 2 arrived, 3 done, 4 rated
  int get step => const {'offered': 0, 'onway': 1, 'arrived': 2, 'done': 3, 'rated': 4}[status] ?? 0;
}

/// FixIt Protect: optional cover for a booking. The figures come from the server.
class Cover {
  Cover.fromJson(Map<String, dynamic> j)
      : name = _s(j['name'], 'FixIt Protect'),
        fee = _i(j['fee']) ?? 0,
        limit = _i(j['limit']) ?? 0,
        days = _i(j['days']) ?? 7,
        insurer = _s(j['insurer']);

  final String name, insurer;
  final int fee, limit, days;

  String get feeText => fee == 0 ? 'Included' : 'P$fee';
  String get limitText => 'P${_thousands(limit)}';
}

String _thousands(int n) => n.toString().replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => ',');

/// What a customer can report about a job.
class QueryReason {
  QueryReason.fromJson(Map<String, dynamic> j)
      : id = _s(j['id']),
        label = _s(j['label']),
        claim = j['claim'] == true,
        urgent = j['urgent'] == true;
  final String id, label;
  final bool claim, urgent;
}

class QueryEntry {
  QueryEntry.fromJson(Map<String, dynamic> j)
      : by = _s(j['by']),
        text = _s(j['text']),
        at = DateTime.fromMillisecondsSinceEpoch(_i(j['at']) ?? 0);
  final String by, text; // by: customer, provider or team
  final DateTime at;
}

/// A customer's report of a problem with a job, and the team's decision.
class Query {
  Query.fromJson(Map<String, dynamic> j)
      : id = _s(j['id']),
        reasonLabel = _s(j['reasonLabel']),
        details = _s(j['details']),
        status = _s(j['status'], 'open'),
        outcomeLabel = j['outcomeLabel'] as String?,
        note = j['note'] as String?,
        claimAmount = j['claim'] is Map ? _i((j['claim'] as Map)['amount']) : null,
        claimStatus = j['claim'] is Map ? _s((j['claim'] as Map)['status']) : null,
        followUpJobId = _i(j['followUpJobId']),
        timeline = j['timeline'] is List
            ? (j['timeline'] as List).whereType<Map<String, dynamic>>().map(QueryEntry.fromJson).toList()
            : <QueryEntry>[];

  final String id, reasonLabel, details, status;
  final String? outcomeLabel, note, claimStatus;
  final int? claimAmount, followUpJobId;
  final List<QueryEntry> timeline;

  bool get open => status == 'open';
  bool get providerReplied => timeline.any((e) => e.by == 'provider');
}

/// The person a job was booked for, who has no smartphone: the provider calls them, and they check
/// the provider by the safety code the booker passed on. A provider sees only that the job is for
/// someone else (no name, number or code) until they accept.
class OnBehalf {
  OnBehalf.fromJson(Map<String, dynamic> j)
      : name = j['name'] as String?,
        phone = j['phone'] as String?,
        code = j['code'] as String?,
        sms = j['sms'] as String?;

  final String? name, phone, code;

  /// The text sent when a provider accepts: sending, sent, failed or off (no SMS gateway). Null before that, or for a landline.
  final String? sms;

  /// Only mobiles can get texts.
  bool get canText => (phone ?? '').startsWith('+2677');

  /// How to name them in short: "Dineo" for "Dineo Kgari", and "Mma Dineo" when the name starts with a title.
  String get firstName => shortName(name ?? '');

  /// "+267 71 234 567" for display.
  String get phoneText {
    final p = phone ?? '';
    if (!p.startsWith('+267')) return p;
    final d = p.substring(4);
    return d.length == 8 ? '+267 ${d.substring(0, 2)} ${d.substring(2, 5)} ${d.substring(5)}' : '+267 ${d.substring(0, 3)} ${d.substring(3)}';
  }
}

const _titles = {'mma', 'rra', 'mme', 'mrs', 'mr', 'ms', 'miss', 'dr', 'gogo', 'nkuku', 'ntate', 'mmê'};

/// "Dineo" for "Dineo Kgari"; a leading title stays with the name: "Mma Dineo", "Rra Pule".
String shortName(String full) {
  final w = full.trim().split(RegExp(r'\s+')).where((x) => x.isNotEmpty).toList();
  if (w.isEmpty) return '';
  return w.length > 1 && _titles.contains(w.first.toLowerCase().replaceAll('.', '')) ? '${w[0]} ${w[1]}' : w.first;
}

/// "14:05" for a countdown; "0:09" near the end.
String countdown(Duration d) {
  final s = d.inSeconds < 0 ? 0 : d.inSeconds;
  return '${s ~/ 60}:${(s % 60).toString().padLeft(2, '0')}';
}


/// An in-app ad from a local business. [sample] ads are made-up businesses for the demo.
class Ad {
  Ad.fromJson(Map<String, dynamic> j)
      : id = _s(j['id']),
        advertiser = _s(j['advertiser']),
        headline = _s(j['headline']),
        body = _s(j['body']),
        cta = _s(j['cta'], 'Learn more'),
        phone = j['phone'] as String?,
        url = j['url'] as String?,
        icon = _s(j['icon'], 'shop'),
        color = _s(j['color'], '#1F6FB2'),
        sample = j['sample'] == true;

  final String id, advertiser, headline, body, cta, icon, color;
  final String? phone, url;
  final bool sample;

  /// '#1F6FB2' as a Color value.
  int get colorValue => 0xFF000000 | (RegExp(r'^#[0-9a-fA-F]{6}$').hasMatch(color) ? int.parse(color.substring(1), radix: 16) : 0x1F6FB2);
}
