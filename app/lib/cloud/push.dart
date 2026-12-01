/// Notifications push (Firebase Cloud Messaging), pour les proches qui
/// reçoivent les alertes.
library;

import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';

import '../firebase_options.dart';

enum PushStatus {
  /// Le téléphone recevra les alertes en notification.
  enabled,

  /// L'utilisateur a refusé les notifications.
  denied,

  /// Notifications impossibles : Firebase pas encore configuré, ou iPhone
  /// sans la capacité « Push Notifications » (compte Apple payant).
  unavailable,
}

abstract class PushService {
  /// Prépare les notifications et demande l'autorisation à l'utilisateur.
  Future<PushStatus> enable();

  /// Jeton de ce téléphone pour Firebase, ou null si indisponible.
  Future<String?> token();

  /// Nouveau jeton, quand Firebase le renouvelle.
  Stream<String> get tokenRefresh;

  /// Données d'une notification touchée par l'utilisateur, ou reçue pendant
  /// que l'application est ouverte.
  Stream<Map<String, dynamic>> get messages;

  /// Notification qui a lancé l'application, si c'est le cas.
  Future<Map<String, dynamic>?> initialMessage();

  /// « android » ou « ios », pour le serveur.
  String get platform;
}

class FirebasePush implements PushService {
  Future<bool>? _initialized;
  final _messages = StreamController<Map<String, dynamic>>.broadcast();
  final _tokens = StreamController<String>.broadcast();

  Future<bool> _ready() => _initialized ??= _initialize();

  Future<bool> _initialize() async {
    try {
      await Firebase.initializeApp(
        options: DefaultFirebaseOptions.currentPlatform,
      );
    } catch (e) {
      debugPrint('Notifications indisponibles : $e');
      return false;
    }
    FirebaseMessaging.onMessage.listen((m) => _messages.add(m.data));
    FirebaseMessaging.onMessageOpenedApp.listen((m) => _messages.add(m.data));
    // Jeton classique plutôt que le nouvel identifiant d'installation
    // (register() / onRegistered, firebase_messaging 17) : le jeton est
    // éprouvé, et rien ne garantit encore qu'onRegistered se redéclenche à
    // chaque lancement. Le serveur l'envoie dans « token », qui accepte aussi
    // les identifiants d'installation : passer à register() plus tard ne
    // touchera que ce fichier.
    // ignore: deprecated_member_use
    FirebaseMessaging.instance.onTokenRefresh.listen(_tokens.add);
    return true;
  }

  @override
  String get platform =>
      defaultTargetPlatform == TargetPlatform.iOS ? 'ios' : 'android';

  @override
  Future<PushStatus> enable() async {
    if (!await _ready()) return PushStatus.unavailable;
    try {
      final settings = await FirebaseMessaging.instance.requestPermission();
      if (settings.authorizationStatus == AuthorizationStatus.denied) {
        return PushStatus.denied;
      }
    } catch (e) {
      debugPrint('Autorisation des notifications impossible : $e');
      return PushStatus.unavailable;
    }
    return await token() == null ? PushStatus.unavailable : PushStatus.enabled;
  }

  @override
  Future<String?> token() async {
    if (!await _ready()) return null;
    try {
      // Sur iPhone, Firebase passe par Apple : sans jeton Apple (capacité
      // « Push Notifications » absente), pas de jeton Firebase.
      if (defaultTargetPlatform == TargetPlatform.iOS &&
          await FirebaseMessaging.instance.getAPNSToken() == null) {
        return null;
      }
      // ignore: deprecated_member_use
      return await FirebaseMessaging.instance.getToken();
    } catch (e) {
      debugPrint('Jeton de notification indisponible : $e');
      return null;
    }
  }

  @override
  Stream<String> get tokenRefresh => _tokens.stream;

  @override
  Stream<Map<String, dynamic>> get messages => _messages.stream;

  @override
  Future<Map<String, dynamic>?> initialMessage() async {
    if (!await _ready()) return null;
    return (await FirebaseMessaging.instance.getInitialMessage())?.data;
  }
}
