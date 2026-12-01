import 'dart:async';
import 'dart:convert';

import 'package:flutter/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'cloud/cloud_models.dart';
import 'cloud/hestia_api.dart';
import 'cloud/push.dart';
import 'models.dart';

/// Côté « proche » : ce téléphone n'a pas de bijou, il reçoit les alertes des
/// personnes qui l'ont invité.
///
/// Les personnes suivies et les alertes sont gardées sur le téléphone, pour
/// rester lisibles sans réseau, et relues sur le serveur à chaque ouverture
/// de l'application et toutes les minutes tant qu'elle est ouverte. Les
/// alertes arrivent aussi en notification quand c'est possible.
class CaregiverState extends ChangeNotifier with WidgetsBindingObserver {
  CaregiverState(this._prefs, {required this.api, required this.push}) {
    _secret = _prefs.getString(_kSecret);
    _seenAlertId = _prefs.getInt(_kSeen) ?? 0;
    try {
      _followed = [
        for (final f in jsonDecode(_prefs.getString(_kFollowed) ?? '[]') as List)
          Followed.fromJson(Map<String, dynamic>.from(f as Map)),
      ];
      _alerts = [
        for (final a in jsonDecode(_prefs.getString(_kAlerts) ?? '[]') as List)
          CircleAlert.fromJson(Map<String, dynamic>.from(a as Map)),
      ];
    } on Object {
      // Copie locale illisible : le serveur la remplacera.
    }
  }

  static const _kSecret = 'caregiver_secret';
  static const _kFollowed = 'caregiver_followed';
  static const _kAlerts = 'caregiver_alerts';
  static const _kSeen = 'caregiver_seen_alert';
  static const refreshPeriod = Duration(minutes: 1);

  final SharedPreferences _prefs;
  final HestiaApi? api;
  final PushService push;

  String? _secret;
  List<Followed> _followed = const [];
  List<CircleAlert> _alerts = const [];
  int _seenAlertId = 0;
  PushStatus? _pushStatus;
  bool _offline = false;
  bool _registered = false;
  bool _started = false;
  Timer? _timer;
  final List<StreamSubscription<Object?>> _subscriptions = [];
  final _toOpen = StreamController<CircleAlert>();

  /// Faux si l'application a été compilée sans l'adresse du serveur.
  bool get available => api != null;
  List<Followed> get followed => _followed;

  /// Alertes reçues, de la plus récente à la plus ancienne.
  List<CircleAlert> get alerts => _alerts;

  /// Null tant que l'autorisation n'a pas été demandée.
  PushStatus? get pushStatus => _pushStatus;

  /// Vrai si la dernière lecture sur le serveur a échoué.
  bool get offline => _offline;

  /// Alerte récente pas encore ouverte, à mettre en avant à l'accueil.
  CircleAlert? get unseenAlert {
    for (final alert in _alerts) {
      if (DateTime.now().difference(alert.receivedAt) > const Duration(hours: 24)) {
        return null;
      }
      if (alert.id > _seenAlertId) return alert;
    }
    return null;
  }

  /// Alertes à afficher en plein écran : notification touchée, ou reçue
  /// application ouverte. Les alertes arrivées avant l'écoute sont gardées.
  Stream<CircleAlert> get alertsToOpen => _toOpen.stream;

  String get _deviceSecret {
    var secret = _secret;
    if (secret == null) {
      secret = _secret = randomSecret(32);
      unawaited(_prefs.setString(_kSecret, secret));
    }
    return secret;
  }

  /// Démarre le rôle de proche : notifications, inscription sur le serveur et
  /// lecture des personnes suivies.
  Future<void> start() async {
    if (_started) return;
    _started = true;
    WidgetsBinding.instance.addObserver(this);
    _subscriptions
      ..add(push.messages.listen(_onPush))
      ..add(push.tokenRefresh.listen((token) => _register(token)));
    _startTimer();

    final initial = await push.initialMessage();
    if (initial != null) _onPush(initial);
    _pushStatus = await push.enable();
    notifyListeners();
    await _register(await push.token());
    await refresh();
  }

  /// Arrête le rôle de proche et fait oublier ce téléphone au serveur, qui ne
  /// lui enverra plus d'alertes. Lève une [CloudException] si le serveur est
  /// injoignable : rien n'est alors changé.
  Future<void> stop() async {
    final api = this.api;
    final secret = _secret;
    if (api != null && secret != null) await api.forgetDevice(secret);
    _stopListening();
    _secret = null;
    _followed = const [];
    _alerts = const [];
    _registered = false;
    _pushStatus = null;
    for (final key in [_kSecret, _kFollowed, _kAlerts, _kSeen]) {
      await _prefs.remove(key);
    }
    notifyListeners();
  }

  void _stopListening() {
    _started = false;
    WidgetsBinding.instance.removeObserver(this);
    _timer?.cancel();
    for (final s in _subscriptions) {
      s.cancel();
    }
    _subscriptions.clear();
  }

  /// Redemande l'autorisation des notifications (après un refus, par exemple).
  Future<void> retryNotifications() async {
    _pushStatus = await push.enable();
    notifyListeners();
    await _register(await push.token());
  }

  Future<void> _register(String? token) async {
    final api = this.api;
    if (api == null) return;
    try {
      await api.registerDevice(
        secret: _deviceSecret,
        token: token,
        platform: push.platform,
      );
      _registered = true;
    } on CloudException {
      _registered = false; // Nouvel essai à la prochaine lecture.
    }
  }

  /// Relit les personnes suivies et leurs alertes sur le serveur.
  Future<void> refresh() async {
    final api = this.api;
    if (api == null) return;
    if (!_registered) await _register(await push.token());
    try {
      final (followed, alerts) = await api.followed(_deviceSecret);
      // Une alerte reçue en notification peut arriver avant que le serveur
      // la rende : on la garde, si la personne est toujours suivie.
      final circles = {for (final f in followed) f.id};
      final newest = alerts.fold(0, (id, a) => a.id > id ? a.id : id);
      _followed = followed;
      _alerts = [
        ..._alerts.where((a) => a.id > newest && circles.contains(a.circleId)),
        ...alerts,
      ]..sort((a, b) => b.id.compareTo(a.id));
      _offline = false;
      await _save();
    } on CloudException {
      _offline = true;
    }
    notifyListeners();
  }

  /// Entre dans le cercle d'une personne avec le code qu'elle a partagé.
  /// Lève une [CloudException] si le code est refusé ou sans réseau.
  Future<Followed> join(String code) async {
    final api = this.api;
    if (api == null) throw const CloudException(CloudError.server, 'pas de serveur');
    // L'appareil doit être inscrit avec son jeton pour recevoir la première alerte.
    if (!_registered) await _register(await push.token());
    final person = await api.join(secret: _deviceSecret, code: code);
    _followed = [..._followed.where((f) => f.id != person.id), person];
    await _save();
    notifyListeners();
    unawaited(refresh());
    return person;
  }

  /// Ne plus recevoir les alertes de [person].
  Future<void> unfollow(Followed person) async {
    final api = this.api;
    if (api == null) return;
    await api.unfollow(secret: _deviceSecret, circleId: person.id);
    _followed = [for (final f in _followed) if (f.id != person.id) f];
    _alerts = [for (final a in _alerts) if (a.circleId != person.id) a];
    await _save();
    notifyListeners();
  }

  /// L'alerte a été ouverte : elle n'est plus mise en avant à l'accueil.
  void markSeen(CircleAlert alert) {
    if (alert.id <= _seenAlertId) return;
    _seenAlertId = alert.id;
    unawaited(_prefs.setInt(_kSeen, alert.id));
    notifyListeners();
  }

  void _onPush(Map<String, dynamic> data) {
    final alert = CircleAlert.fromPush(data);
    if (alert == null) return;
    if (!_alerts.any((a) => a.id == alert.id)) {
      _alerts = [alert, ..._alerts]..sort((a, b) => b.id.compareTo(a.id));
      unawaited(_save());
      notifyListeners();
    }
    _toOpen.add(alert);
    // Complète avec ce que sait le serveur (nom à jour, autres alertes).
    unawaited(refresh());
  }

  Future<void> _save() async {
    await _prefs.setString(
      _kFollowed,
      jsonEncode([for (final f in _followed) f.toJson()]),
    );
    await _prefs.setString(
      _kAlerts,
      jsonEncode([for (final a in _alerts) a.toJson()]),
    );
  }

  void _startTimer() {
    _timer?.cancel();
    _timer = Timer.periodic(refreshPeriod, (_) => refresh());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (!_started) return;
    if (state == AppLifecycleState.resumed) {
      _startTimer();
      unawaited(refresh());
    } else if (state == AppLifecycleState.paused) {
      _timer?.cancel();
    }
  }

  bool _disposed = false;

  /// Une lecture sur le serveur peut se terminer après la fermeture.
  @override
  void notifyListeners() {
    if (!_disposed) super.notifyListeners();
  }

  @override
  void dispose() {
    if (_started) _stopListening();
    _disposed = true;
    _toOpen.close();
    super.dispose();
  }
}

/// Donne accès au [CaregiverState] depuis les écrans, qui se reconstruisent à
/// chaque changement.
class CaregiverScope extends InheritedNotifier<CaregiverState> {
  const CaregiverScope({
    super.key,
    required CaregiverState state,
    required super.child,
  }) : super(notifier: state);

  static CaregiverState of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<CaregiverScope>()!.notifier!;
}
