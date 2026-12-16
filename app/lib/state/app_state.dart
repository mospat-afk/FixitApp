import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';

import '../api/api.dart';
import '../config.dart';
import '../models.dart';
import '../services/location_service.dart';

class PushMessage {
  PushMessage(this.title, this.body, this.jobId);
  final String title;
  final String body;
  final int? jobId;
}

enum _Tracking { off, customer, providerOnline, providerTrip }

/// Everything the screens need: who is logged in, live jobs, location, and every action.
class AppState extends ChangeNotifier {
  AppState({Api? api, LocationService? location})
      : api = api ?? Api(),
        location = location ?? LocationService() {
    events = EventStream(this.api);
  }

  final Api api;
  final LocationService location;
  late final EventStream events;
  final _storage = const FlutterSecureStorage();

  bool ready = false;
  String? startupError;
  Me? me;
  List<Service> services = [];

  /// FixIt Protect terms for new bookings, and the reasons a customer can report a problem.
  Cover? cover;
  List<QueryReason> queryReasons = [];

  /// How long each provider has to answer a request (server setting, never under 5 minutes).
  int offerMinutes = 5;
  List<String> categories = [];
  List<Job> activeJobs = [];
  List<Job> history = [];

  /// The customer's pin, or the provider's last known position.
  LatLng myLocation = AppConfig.defaultCenter;
  bool usingGps = false;
  bool hasLocation = false;

  /// True right after a customer's first login, until they choose GPS or a hand-set pin.
  bool needsLocationChoice = false;

  /// Set when someone signs up from "Join as a provider": they go straight to the application.
  bool joinAsProvider = false;

  final _pushes = StreamController<PushMessage>.broadcast();
  Stream<PushMessage> get pushes => _pushes.stream;

  StreamSubscription<ServerEvent>? _eventsSub;
  StreamSubscription<Position>? _posSub;
  _Tracking _tracking = _Tracking.off;
  DateTime _lastSent = DateTime.fromMillisecondsSinceEpoch(0);
  bool _foreground = true;

  bool get loggedIn => api.token != null && me != null;
  bool get isProvider => me?.isProvider ?? false;

  Service? service(String name) {
    for (final s in services) {
      if (s.name == name) return s;
    }
    return null;
  }

  Job? jobById(int id) {
    for (final j in activeJobs) {
      if (j.id == id) return j;
    }
    for (final j in history) {
      if (j.id == id) return j;
    }
    return null;
  }

  // ---------------------------------------------------------------- startup and login

  Future<void> init() async {
    try {
      api.token = await _storage.read(key: 'token');
    } catch (_) {
      api.token = null;
    }
    if (api.token != null) {
      try {
        await _afterLogin(fresh: false);
        if (!isProvider && await _readJoining()) {
          joinAsProvider = true;
          needsLocationChoice = false;
        }
      } on ApiException catch (e) {
        if (e.status == 401) {
          await _clearSession();
        } else {
          startupError = e.message;
        }
      }
    }
    if (api.token == null && AppConfig.demoAs != null) await _demoLogin(AppConfig.demoAs!);
    ready = true;
    notifyListeners();
  }

  /// Demo build only: signs in a sample customer or Kabo the plumber, using the code the demo server returns.
  Future<void> _demoLogin(String who) async {
    const people = {'customer': ('74000003', 'Neo Kgosi'), 'kabo': ('72000002', '')};
    final person = people[who];
    if (person == null) return;
    try {
      final code = await requestCode(person.$1);
      if (code != null) await verifyCode(phone: person.$1, code: code, name: person.$2);
    } catch (_) {
      // falls back to the normal login screen
    }
  }

  Future<void> retryStartup() async {
    startupError = null;
    ready = false;
    notifyListeners();
    await init();
  }

  /// Returns the code in development builds of the backend; null in production (sent by SMS).
  Future<String?> requestCode(String phone) async {
    final r = await api.post('/api/otp', {'phone': phone});
    return r is Map ? r['devCode'] as String? : null;
  }

  Future<void> verifyCode({required String phone, required String code, required String name, bool asProvider = false}) async {
    final r = await api.post('/api/otp/verify', {'phone': phone, 'code': code, 'name': name, 'locationConsent': 'manual'});
    api.token = (r as Map)['token'] as String;
    await _storage.write(key: 'token', value: api.token);
    // Set before loading the account, so the customer screens never show in between.
    joinAsProvider = asProvider;
    await _afterLogin(fresh: true);
    joinAsProvider = asProvider && !isProvider;
    if (joinAsProvider) needsLocationChoice = false;
    await _saveJoining(joinAsProvider);
    notifyListeners();
  }

  Future<void> _afterLogin({required bool fresh}) async {
    me = Me.fromJson(await api.get('/api/me') as Map<String, dynamic>);
    final s = await api.get('/api/services') as Map<String, dynamic>;
    categories = (s['categories'] as List).whereType<String>().toList();
    services = (s['services'] as List).whereType<Map<String, dynamic>>().map(Service.fromJson).toList();
    cover = s['cover'] is Map<String, dynamic> ? Cover.fromJson(s['cover'] as Map<String, dynamic>) : null;
    if (s['offerMinutes'] is num) offerMinutes = (s['offerMinutes'] as num).round();
    queryReasons = s['queryReasons'] is List
        ? (s['queryReasons'] as List).whereType<Map<String, dynamic>>().map(QueryReason.fromJson).toList()
        : <QueryReason>[];
    _eventsSub ??= events.events.listen(_onEvent);
    events.start();
    await refreshJobs();
    needsLocationChoice = fresh && !isProvider && !joinAsProvider;
    if (isProvider) {
      final loc = me!.provider!.location;
      if (loc != null) {
        myLocation = loc;
        hasLocation = true;
      }
    } else if (me!.locationConsent == 'while-using' && await location.status() == LocationAccess.granted) {
      usingGps = true;
      await _locateOnce();
    }
    _syncTracking();
  }

  Future<void> logout() async {
    await _clearSession();
    notifyListeners();
  }

  Future<void> _clearSession() async {
    events.stop();
    await _setTracking(_Tracking.off);
    api.token = null;
    me = null;
    activeJobs = [];
    history = [];
    usingGps = false;
    hasLocation = false;
    needsLocationChoice = false;
    joinAsProvider = false;
    try {
      await _storage.delete(key: 'token');
    } catch (_) {}
    await _saveJoining(false);
  }

  /// Remembers an unfinished provider application, so a reload goes back to it and not to the customer screens.
  Future<bool> _readJoining() async {
    try {
      return await _storage.read(key: 'joining') == 'provider';
    } catch (_) {
      return false;
    }
  }

  Future<void> _saveJoining(bool on) async {
    try {
      if (on) {
        await _storage.write(key: 'joining', value: 'provider');
      } else {
        await _storage.delete(key: 'joining');
      }
    } catch (_) {}
  }

  // ---------------------------------------------------------------- live updates

  void _onEvent(ServerEvent e) {
    final d = e.data;
    if (e.name == 'snapshot' && d is Map<String, dynamic>) {
      if (d['me'] is Map<String, dynamic>) me = Me.fromJson(d['me'] as Map<String, dynamic>);
      if (d['jobs'] is List) {
        // Live jobs, plus finished ones with a problem report, so its progress shows on both phones.
        final jobs = (d['jobs'] as List).whereType<Map<String, dynamic>>().map(Job.fromJson).toList();
        activeJobs = jobs.where((j) => j.isActive).toList();
        _mergeIntoHistory(jobs);
      }
      _syncTracking();
      notifyListeners();
    } else if (e.name == 'push' && d is Map) {
      final data = d['data'];
      _pushes.add(PushMessage(
        d['title'] as String? ?? 'FixIt',
        d['body'] as String? ?? '',
        data is Map && data['jobId'] is num ? (data['jobId'] as num).toInt() : null,
      ));
    }
  }

  void _mergeIntoHistory(List<Job> jobs) {
    for (final j in jobs) {
      final i = history.indexWhere((h) => h.id == j.id);
      if (i >= 0) {
        history[i] = j;
      } else {
        history.insert(0, j);
      }
    }
  }

  void _putJob(Job j) {
    final i = activeJobs.indexWhere((a) => a.id == j.id);
    if (j.isActive) {
      if (i >= 0) {
        activeJobs[i] = j;
      } else {
        activeJobs.insert(0, j);
      }
    } else if (i >= 0) {
      activeJobs.removeAt(i);
    }
    _mergeIntoHistory([j]);
    _syncTracking();
    notifyListeners();
  }

  Future<void> refreshJobs() async {
    final list = await api.get('/api/jobs');
    history = (list as List).whereType<Map<String, dynamic>>().map(Job.fromJson).toList();
    activeJobs = history.where((j) => j.isActive).toList();
    notifyListeners();
  }

  /// Called by the app shell when the app goes to the background or comes back.
  void setForeground(bool fg) {
    if (fg == _foreground) return;
    _foreground = fg;
    if (!loggedIn) return;
    if (fg) {
      events.start();
      refreshJobs().catchError((_) {});
    } else {
      events.stop();
    }
    _syncTracking();
  }

  // ---------------------------------------------------------------- location

  /// The customer's answer to the location explanation screen.
  Future<LocationAccess?> chooseLocation({required bool useGps}) async {
    LocationAccess? result;
    if (useGps) {
      result = await location.request();
      usingGps = result == LocationAccess.granted;
    } else {
      usingGps = false;
    }
    needsLocationChoice = false;
    await api.put('/api/me/consent', {'locationConsent': usingGps ? 'while-using' : 'manual'});
    if (usingGps) await _locateOnce();
    _syncTracking();
    notifyListeners();
    return result;
  }

  Future<LocationAccess> useGpsAgain() async {
    final r = await location.request();
    if (r == LocationAccess.granted) {
      usingGps = true;
      await api.put('/api/me/consent', {'locationConsent': 'while-using'});
      await _locateOnce();
      _syncTracking();
      notifyListeners();
    }
    return r;
  }

  /// The customer tapped the map: their pin is set by hand from now on.
  Future<void> setPin(LatLng p) async {
    usingGps = false;
    myLocation = p;
    hasLocation = true;
    _syncTracking();
    notifyListeners();
    await _sendLocation(p, force: true);
  }

  Future<void> _locateOnce() async {
    final pos = await location.current();
    if (pos != null) {
      myLocation = LatLng(pos.latitude, pos.longitude);
      hasLocation = true;
      await _sendLocation(myLocation, force: true);
    }
  }

  Future<void> _sendLocation(LatLng p, {bool force = false}) async {
    final now = DateTime.now();
    if (!force && now.difference(_lastSent) < const Duration(seconds: 3)) return;
    _lastSent = now;
    try {
      await api.put('/api/me/location', {'lat': p.latitude, 'lng': p.longitude});
    } catch (_) {
      // next update will try again
    }
  }

  _Tracking get _wanted {
    if (!loggedIn) return _Tracking.off;
    if (isProvider) {
      final p = me!.provider!;
      final onTrip = activeJobs.any((j) => j.status == 'onway' && j.track?.customer != null);
      if (onTrip) return _Tracking.providerTrip; // keeps going in the background, with a notification
      if (p.online && p.verified && _foreground) return _Tracking.providerOnline;
      return _Tracking.off;
    }
    return usingGps && _foreground ? _Tracking.customer : _Tracking.off;
  }

  void _syncTracking() {
    final w = _wanted;
    if (w != _tracking) _setTracking(w);
  }

  Future<void> _setTracking(_Tracking mode) async {
    _tracking = mode;
    await _posSub?.cancel();
    _posSub = null;
    if (mode == _Tracking.off) return;
    if (await location.status() != LocationAccess.granted) {
      _tracking = _Tracking.off; // try again on the next sync, once permission is given
      return;
    }
    _posSub = location.watch(trip: mode == _Tracking.providerTrip).listen((pos) {
      myLocation = LatLng(pos.latitude, pos.longitude);
      hasLocation = true;
      final every = mode == _Tracking.customer ? AppConfig.customerLocationEvery : Duration.zero;
      if (DateTime.now().difference(_lastSent) >= every) _sendLocation(myLocation);
      notifyListeners();
    }, onError: (Object _) {});
  }

  // ---------------------------------------------------------------- customer actions

  Future<List<NearbyDot>> nearby({String? trade}) async {
    final list = await api.get('/api/nearby', {'lat': myLocation.latitude, 'lng': myLocation.longitude, 'trade': trade});
    return (list as List).whereType<Map<String, dynamic>>().map(NearbyDot.fromJson).toList();
  }

  /// Ads for this person (customer or provider). [trade] puts ads for that service first.
  Future<List<Ad>> ads({String? trade}) async {
    final list = await api.get('/api/ads', {if (trade != null) 'trade': trade});
    return (list as List).whereType<Map<String, dynamic>>().map(Ad.fromJson).toList();
  }

  /// Counts an ad as seen or tapped. Never blocks the screen: a failure only loses one count.
  void adEvent(String id, String kind) {
    api.post('/api/ads/${Uri.encodeComponent(id)}/$kind').catchError((_) => null);
  }

  /// Providers near the job: [at] is the job's pin when booking for someone else, otherwise the customer's own.
  Future<List<MatchItem>> match(String trade, String sort, {LatLng? at}) async {
    final p = at ?? myLocation;
    final list = await api.get('/api/match', {'trade': trade, 'lat': p.latitude, 'lng': p.longitude, 'sort': sort});
    return (list as List).whereType<Map<String, dynamic>>().map(MatchItem.fromJson).toList();
  }

  Future<Profile> profile(String providerId, {LatLng? at}) async {
    final p = at ?? myLocation;
    final j = await api.get('/api/providers/$providerId/profile', {'lat': p.latitude, 'lng': p.longitude});
    return Profile.fromJson(j as Map<String, dynamic>);
  }

  /// Books a job. To book for someone without a smartphone, pass their address as [at] and
  /// [forOther] as {name, phone, consent}: the provider calls them and they get a safety code through you.
  Future<Job> book({
    required String trade,
    String? providerId,
    String landmark = '',
    String urgency = 'Now',
    String note = '',
    String? photo,
    bool protect = true,
    LatLng? at,
    Map<String, Object?>? forOther,
  }) async {
    final p = at ?? myLocation;
    final j = await api.post('/api/jobs', {
      'trade': trade,
      'lat': p.latitude,
      'lng': p.longitude,
      if (forOther != null) 'forOther': forOther,
      'landmark': landmark,
      'urgency': urgency,
      'note': note,
      'providerId': providerId,
      if (photo != null) 'photo': photo,
      'protect': protect,
    });
    final job = Job.fromJson(j as Map<String, dynamic>);
    _putJob(job);
    return job;
  }

  /// Reports a problem with a job; with FixIt Protect, damage, poor work or an unfixed problem can carry a claim.
  Future<Job> reportProblem(int jobId, {required String reason, required String details, String? photo, int? claimAmount}) async {
    final job = Job.fromJson(await api.post('/api/jobs/$jobId/report', {
      'reason': reason,
      'details': details,
      if (photo != null) 'photo': photo,
      if (claimAmount != null && claimAmount > 0) 'claimAmount': claimAmount,
    }) as Map<String, dynamic>);
    _putJob(job);
    return job;
  }

  /// The customer confirms the job went well: nothing to report. FixIt Protect still covers the job.
  Future<Job> confirmNoProblem(int jobId) async {
    final job = Job.fromJson(await api.post('/api/jobs/$jobId/no-problem', {}) as Map<String, dynamic>);
    _putJob(job);
    return job;
  }

  /// A provider gives their side of a customer's report.
  Future<Job> replyToQuery(String queryId, String text) async {
    final job = Job.fromJson(await api.post('/api/queries/$queryId/reply', {'text': text}) as Map<String, dynamic>);
    _putJob(job);
    return job;
  }

  Future<void> cancel(int jobId) async => _putJob(Job.fromJson(await api.post('/api/jobs/$jobId/cancel') as Map<String, dynamic>));

  Future<void> rate(int jobId, int stars, String text) async =>
      _putJob(Job.fromJson(await api.post('/api/jobs/$jobId/rate', {'stars': stars, 'text': text}) as Map<String, dynamic>));

  /// "Share my trip": a link a family member can open to see who is coming, until the job ends.
  Future<String> shareTrip(int jobId) async {
    final r = await api.post('/api/jobs/$jobId/share') as Map<String, dynamic>;
    return r['url'] as String;
  }

  /// The problem photo as a data URL, or null.
  Future<String?> jobPhoto(int jobId) async {
    try {
      final r = await api.get('/api/jobs/$jobId/photo') as Map<String, dynamic>;
      return r['photo'] as String?;
    } on ApiException {
      return null;
    }
  }

  // ---------------------------------------------------------------- provider actions

  /// Ratings both ways: the provider rates the customer after the job.
  Future<void> rateCustomer(int jobId, int stars) async {
    final j = await api.post('/api/jobs/$jobId/rate-customer', {'stars': stars});
    if (j is Map<String, dynamic> && j['id'] != null) _putJob(Job.fromJson(j));
  }

  /// Leaves the provider application started from the login screen and books as a customer instead.
  void skipProviderApplication() {
    joinAsProvider = false;
    _saveJoining(false);
    needsLocationChoice = true;
    notifyListeners();
  }

  /// Applies to work as a provider. Document photos are data URLs, seen only by the verification team.
  Future<void> registerAsProvider({
    required String name,
    required String trade,
    required String idNumber,
    required LatLng base,
    String licenceNo = '',
    int? fee,
    String bio = '',
    int years = 0,
    List<String> languages = const [],
    String? idPhoto,
    String? selfie,
    String? licencePhoto,
  }) async {
    final m = await api.post('/api/provider/register', {
      'name': name,
      'trade': trade,
      'idNumber': idNumber,
      'licenceNo': licenceNo,
      'fee': fee,
      'bio': bio,
      'years': years,
      'languages': languages,
      'idPhoto': idPhoto,
      'selfie': selfie,
      'licencePhoto': licencePhoto,
      'lat': base.latitude,
      'lng': base.longitude,
    });
    me = Me.fromJson(m as Map<String, dynamic>);
    joinAsProvider = false;
    await _saveJoining(false);
    needsLocationChoice = false;
    myLocation = base;
    activeJobs = [];
    history = [];
    await _setTracking(_Tracking.off);
    notifyListeners();
  }

  Future<void> updateProfile({String? bio, int? fee, int? years, List<String>? languages}) async {
    final m = await api.put('/api/provider/profile', {
      if (bio != null) 'bio': bio,
      if (fee != null) 'fee': fee,
      if (years != null) 'years': years,
      if (languages != null) 'languages': languages,
    });
    me = Me.fromJson(m as Map<String, dynamic>);
    notifyListeners();
  }

  /// Going online asks for location first: jobs are matched by distance.
  Future<LocationAccess?> setOnline(bool online) async {
    if (online) {
      final access = await location.request();
      if (access != LocationAccess.granted) return access;
      final pos = await location.current();
      if (pos != null) {
        myLocation = LatLng(pos.latitude, pos.longitude);
        hasLocation = true;
      }
    }
    final m = await api.post('/api/provider/online', {'online': online});
    me = Me.fromJson(m as Map<String, dynamic>);
    if (online) await _sendLocation(myLocation, force: true);
    _syncTracking();
    notifyListeners();
    return null;
  }

  Future<void> accept(int jobId) => _providerAction(jobId, 'accept');
  Future<void> decline(int jobId) => _providerAction(jobId, 'decline');
  Future<void> arrived(int jobId) => _providerAction(jobId, 'arrived');
  Future<void> done(int jobId) => _providerAction(jobId, 'done');

  Future<void> _providerAction(int jobId, String action) async {
    final j = await api.post('/api/jobs/$jobId/$action');
    if (j is Map<String, dynamic> && j['id'] != null) {
      final job = Job.fromJson(j);
      if (action == 'decline') {
        activeJobs.removeWhere((a) => a.id == jobId);
        _syncTracking();
        notifyListeners();
      } else {
        _putJob(job);
      }
    }
    if (action == 'accept') await _sendLocation(myLocation, force: true);
  }

  // ---------------------------------------------------------------- privacy

  Future<Map<String, dynamic>> exportData() async => await api.get('/api/me/export') as Map<String, dynamic>;

  Future<void> deleteAccount() async {
    await api.delete('/api/me');
    await logout();
  }

  @override
  void dispose() {
    events.stop();
    _posSub?.cancel();
    _eventsSub?.cancel();
    _pushes.close();
    super.dispose();
  }
}
