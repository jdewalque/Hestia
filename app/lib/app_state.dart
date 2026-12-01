import 'dart:async';
import 'dart:convert';

import 'package:flutter/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'caregiver_state.dart';
import 'cloud/cloud_models.dart';
import 'cloud/hestia_api.dart';
import 'cloud/push.dart';
import 'jewel/ble_jewel.dart';
import 'jewel/demo_jewel.dart';
import 'jewel/jewel_link.dart';
import 'models.dart';

typedef LinkFactory = JewelLink Function({required bool demo});

/// Ce que fait l'application sur ce téléphone.
enum Role {
  /// Régler son bijou et inviter ses proches.
  wearer,

  /// Recevoir les alertes d'un proche, sans bijou.
  caregiver,
}

JewelLink _defaultLinkFactory({required bool demo}) =>
    demo ? DemoJewel() : BleJewel();

/// État de l'application : rôle du téléphone, bijou associé, réglages et
/// synchronisation. Le côté « proche » est dans [caregiver].
///
/// Les réglages sont toujours enregistrés sur le téléphone d'abord, puis
/// envoyés au bijou dès qu'il est à portée. L'utilisateur n'a donc jamais à
/// se soucier de la connexion pour modifier ses réglages.
class AppState extends ChangeNotifier {
  AppState(
    this._prefs, {
    this.linkFactory = _defaultLinkFactory,
    this.api,
    PushService? push,
  }) : caregiver = CaregiverState(_prefs, api: api, push: push ?? FirebasePush()) {
    _jewelId = _prefs.getString(_kJewelId);
    _pendingSync = _prefs.getBool(_kPendingSync) ?? false;
    _jewelChecked = _prefs.getBool(_kJewelChecked) ?? false;
    final saved = _prefs.getString(_kConfig);
    if (saved != null) {
      _config = JewelConfig.fromJson(jsonDecode(saved) as Map<String, dynamic>);
    }
    // Avant les rôles, l'application ne servait qu'au porteur.
    _role = switch (_prefs.getString(_kRole)) {
      'wearer' => Role.wearer,
      'caregiver' => Role.caregiver,
      _ => _jewelId != null ? Role.wearer : null,
    };
    final id = _jewelId;
    if (id != null) _attach(linkFactory(demo: id == demoJewelId), id);
    if (_role == Role.caregiver) unawaited(caregiver.start());
  }

  static const _kJewelId = 'jewel_id';
  static const _kConfig = 'config';
  static const _kPendingSync = 'pending_sync';
  static const _kRole = 'role';
  static const _kJewelChecked = 'jewel_checked';

  final SharedPreferences _prefs;
  final LinkFactory linkFactory;

  /// Serveur d'alertes, ou null si l'application a été compilée sans son
  /// adresse : ni invitations ni notifications.
  final HestiaApi? api;

  /// Côté « proche » : personnes suivies, alertes reçues, notifications.
  final CaregiverState caregiver;

  Role? _role;
  Role? get role => _role;

  JewelLink? _link;
  Timer? _statusTimer;
  String? _jewelId;
  JewelConfig _config = const JewelConfig();
  bool _pendingSync = false;
  JewelStatus? _status;

  /// Vrai une fois les réglages du bijou lus après l'association.
  bool _jewelChecked = false;
  List<CircleMember> _members = const [];

  bool get isPaired => _jewelId != null;
  bool get isDemo => _jewelId == demoJewelId;
  bool get connected => _link?.connected.value ?? false;
  JewelConfig get config => _config;
  JewelStatus? get status => _status;

  /// Vrai tant que les derniers réglages n'ont pas été reçus par le bijou.
  bool get pendingSync => _pendingSync;

  /// Proches qui ont rejoint le cercle depuis l'application (dernière liste
  /// connue du serveur).
  List<CircleMember> get members => _members;

  /// Choisit ce que fait l'application sur ce téléphone. Quitter le rôle de
  /// proche fait oublier ce téléphone au serveur : il ne reçoit plus
  /// d'alertes. Lève une [CloudException] si le serveur est injoignable.
  Future<void> chooseRole(Role role) async {
    if (role == _role) return;
    if (_role == Role.caregiver) await caregiver.stop();
    _role = role;
    await _prefs.setString(_kRole, role.name);
    notifyListeners();
    if (role == Role.caregiver) unawaited(caregiver.start());
  }

  /// Cherche un bijou à proximité et l'associe à ce téléphone.
  Future<void> pair({bool demo = false}) async {
    final link = linkFactory(demo: demo);
    try {
      final id = await link.findJewel();
      await _prefs.setString(_kJewelId, id);
      await _prefs.setBool(_kJewelChecked, false);
      _jewelId = id;
      _jewelChecked = false;
      notifyListeners();
      await _attach(link, id);
    } catch (_) {
      if (_link != link) await link.dispose();
      rethrow;
    }
  }

  Future<void> unpair() async {
    _statusTimer?.cancel();
    _link?.connected.removeListener(_onConnectionChanged);
    await _link?.dispose();
    _link = null;
    _jewelId = null;
    _status = null;
    await _prefs.remove(_kJewelId);
    notifyListeners();
  }

  Future<void> _attach(JewelLink link, String id) async {
    _link = link;
    link.connected.addListener(_onConnectionChanged);
    try {
      await link.attach(id);
    } on JewelException {
      // La liaison retentera toute seule ; l'accueil indique « hors de portée ».
    }
  }

  void _onConnectionChanged() {
    notifyListeners();
    _statusTimer?.cancel();
    if (!connected) return;
    _statusTimer = Timer.periodic(
      const Duration(seconds: 30),
      (_) => refreshStatus(),
    );
    _onJewelReady();
  }

  Future<void> _onJewelReady() async {
    // Téléphone neuf, application réinstallée ou bijou qui vient d'être
    // associé : on lit d'abord les réglages déjà présents dans le bijou.
    if (!_jewelChecked || (_config.isEmpty && !_pendingSync)) {
      try {
        final response = await _link!.request('get_config');
        await _adopt(
          JewelConfig.fromJson(
            Map<String, dynamic>.from(response['config'] as Map),
          ),
        );
      } on JewelException {
        // Pas grave : on réessaiera à la prochaine connexion.
      }
    }
    // Réglages d'avant le cercle de proches : le bijou reçoit sa clé.
    if (!_config.isEmpty && _config.circleKey.isEmpty) await _store(_config);
    if (_pendingSync) await _sync();
    await refreshStatus();
  }

  Future<void> _adopt(JewelConfig remote) async {
    _jewelChecked = true;
    await _prefs.setBool(_kJewelChecked, true);
    if (_config.isEmpty && !_pendingSync && !remote.isEmpty) {
      _config = remote;
    } else if (remote.circleKey.isNotEmpty &&
        remote.circleKey != _config.circleKey) {
      // Le bijou a déjà un cercle (réglé depuis un autre téléphone, ou avant
      // une réinstallation) : on le garde, sinon ses proches ne seraient plus
      // prévenus.
      _config = _config.copyWith(circleKey: remote.circleKey);
    } else {
      return;
    }
    await _prefs.setString(_kConfig, jsonEncode(_config.toJson()));
    notifyListeners();
    unawaited(refreshCircle());
  }

  Future<void> updateConfig(JewelConfig config) async {
    await _store(config);
    // L'envoi au bijou se fait en arrière-plan : l'écran n'attend pas le
    // Bluetooth pour confirmer l'enregistrement.
    unawaited(_sync());
    unawaited(refreshCircle());
  }

  /// Enregistre les réglages sur le téléphone ; l'envoi au bijou reste à
  /// faire. Tire la clé du cercle au premier réglage.
  Future<void> _store(JewelConfig config) async {
    if (config.circleKey.isEmpty) {
      config = config.copyWith(circleKey: randomSecret());
    }
    _config = config;
    _pendingSync = true;
    notifyListeners();
    await _prefs.setString(_kConfig, jsonEncode(config.toJson()));
    await _prefs.setBool(_kPendingSync, true);
  }

  /// Donne au serveur le nom du porteur et la liste des contacts, et relit
  /// les proches qui ont rejoint. Sans réseau, on garde la dernière liste.
  Future<void> refreshCircle() async {
    final api = this.api;
    final config = _config;
    if (api == null || config.circleKey.isEmpty) return;
    try {
      _members = await api.syncCircle(
        circleKey: config.circleKey,
        wearerName: config.wearerName,
        contacts: config.contacts,
      );
      notifyListeners();
    } on CloudException {
      // Nouvel essai à la prochaine modification ou ouverture des contacts.
    }
  }

  /// Crée un code pour que [contact] reçoive les alertes sur l'application.
  /// Lève une [CloudException] en cas d'échec.
  Future<Invitation> invite(EmergencyContact contact) async {
    final api = this.api;
    if (api == null) throw const CloudException(CloudError.server, 'pas de serveur');
    if (_config.circleKey.isEmpty) await updateConfig(_config);
    final config = _config;
    // Le cercle doit exister sur le serveur avant la première invitation.
    _members = await api.syncCircle(
      circleKey: config.circleKey,
      wearerName: config.wearerName,
      contacts: config.contacts,
    );
    notifyListeners();
    return api.createInvitation(circleKey: config.circleKey, contact: contact);
  }

  Future<void> _sync() async {
    final link = _link;
    if (link == null || !connected) return;
    final sent = _config;
    try {
      await link.request('set_config', args: {'config': sent.toJson()});
    } on JewelException {
      return; // Nouvel essai à la prochaine connexion.
    }
    // Les réglages ont pu changer pendant l'envoi : dans ce cas l'envoi
    // suivant est déjà en route.
    if (!identical(sent, _config)) return;
    _pendingSync = false;
    await _prefs.setBool(_kPendingSync, false);
    notifyListeners();
  }

  Future<void> refreshStatus() async {
    final link = _link;
    if (link == null || !connected) return;
    try {
      final response = await link.request('get_status');
      _status = JewelStatus.fromJson(
        Map<String, dynamic>.from(response['status'] as Map),
      );
      notifyListeners();
    } on JewelException {
      // On garde le dernier état connu.
    }
  }

  /// Demande au bijou d'envoyer une alerte de test, comme si le bouton avait
  /// été pressé. Lève une [JewelException] en cas d'échec.
  Future<void> sendTestAlert() async {
    final link = _link;
    if (link == null || !connected) {
      throw const JewelException(JewelError.notConnected);
    }
    if (_pendingSync) await _sync();
    if (_pendingSync) throw const JewelException(JewelError.notConnected);
    await link.request('test_alert', timeout: const Duration(seconds: 180));
  }

  @override
  void dispose() {
    _statusTimer?.cancel();
    _link?.connected.removeListener(_onConnectionChanged);
    _link?.dispose();
    caregiver.dispose();
    super.dispose();
  }
}

/// Donne accès à l'[AppState] depuis les écrans, qui se reconstruisent à
/// chaque changement.
class AppScope extends InheritedNotifier<AppState> {
  const AppScope({super.key, required AppState state, required super.child})
    : super(notifier: state);

  static AppState of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<AppScope>()!.notifier!;
}
