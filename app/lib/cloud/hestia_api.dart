/// Client de l'API du serveur d'alertes (server/src/api.js, routes décrites
/// dans server/README.md).
library;

import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../models.dart';
import 'cloud_models.dart';

/// Adresse du serveur d'alertes, donnée à la compilation :
///
/// ```
/// flutter run --dart-define=HESTIA_SERVEUR=https://hestia-alertes.<compte>.workers.dev
/// ```
///
/// Vide : l'application fonctionne sans les invitations ni les notifications.
const String defaultServerUrl = String.fromEnvironment('HESTIA_SERVEUR');

enum CloudError {
  /// Pas de connexion à Internet, ou serveur injoignable.
  network,

  /// Code d'invitation inconnu, expiré ou déjà utilisé.
  invalidCode,

  /// Le serveur a refusé ou échoué.
  server,
}

class CloudException implements Exception {
  const CloudException(this.error, [this.detail]);
  final CloudError error;
  final String? detail;

  @override
  String toString() =>
      'CloudException(${error.name}${detail == null ? '' : ', $detail'})';
}

class HestiaApi {
  HestiaApi(String baseUrl, {http.Client? client})
    : _base = Uri.parse(baseUrl.endsWith('/') ? baseUrl : '$baseUrl/'),
      _client = client ?? http.Client();

  final Uri _base;
  final http.Client _client;
  static const _timeout = Duration(seconds: 15);

  Future<Map<String, dynamic>> _call(
    String method,
    String path,
    String secret, [
    Map<String, dynamic>? body,
  ]) async {
    final request = http.Request(method, _base.resolve(path))
      ..headers['authorization'] = 'Bearer $secret'
      ..headers['content-type'] = 'application/json';
    if (body != null) request.body = jsonEncode(body);

    final http.Response response;
    try {
      response = await http.Response.fromStream(
        await _client.send(request).timeout(_timeout),
      ).timeout(_timeout);
    } on TimeoutException {
      throw const CloudException(CloudError.network, 'délai dépassé');
    } on http.ClientException catch (e) {
      throw CloudException(CloudError.network, e.message);
    }

    Map<String, dynamic> json = const {};
    try {
      final decoded = jsonDecode(utf8.decode(response.bodyBytes));
      if (decoded is Map) json = Map<String, dynamic>.from(decoded);
    } on FormatException {
      // Réponse illisible : traitée selon le code HTTP.
    }
    if (response.statusCode == 200) return json;
    throw CloudException(
      response.statusCode == 404 && path == 'api/rejoindre'
          ? CloudError.invalidCode
          : CloudError.server,
      '${response.statusCode} ${json['erreur'] ?? ''}',
    );
  }

  // --- Porteur du bijou (authentifié par la clé du cercle) ------------------

  /// Crée le cercle ou met à jour le nom du porteur et la liste des contacts.
  /// Les proches dont le numéro n'est plus dans la liste sont retirés.
  /// Retourne les proches qui ont rejoint.
  Future<List<CircleMember>> syncCircle({
    required String circleKey,
    required String wearerName,
    required List<EmergencyContact> contacts,
  }) async {
    final json = await _call('PUT', 'api/cercle', circleKey, {
      'nom': wearerName,
      'contacts': [
        for (final c in contacts) {'telephone': c.phone},
      ],
    });
    return [
      for (final m in (json['membres'] as List? ?? const []))
        CircleMember.fromJson(Map<String, dynamic>.from(m as Map)),
    ];
  }

  Future<Invitation> createInvitation({
    required String circleKey,
    required EmergencyContact contact,
  }) async => Invitation.fromJson(
    await _call('POST', 'api/cercle/invitations', circleKey, {
      'nom': contact.name,
      'telephone': contact.phone,
    }),
  );

  // --- Proche (authentifié par le secret de son appareil) -------------------

  /// Enregistre l'appareil et son jeton de notification (null si les
  /// notifications sont indisponibles).
  Future<void> registerDevice({
    required String secret,
    required String? token,
    required String platform,
  }) => _call('PUT', 'api/appareil', secret, {
    'jeton': token,
    'plateforme': platform,
  });

  /// Oublie l'appareil : il ne reçoit plus aucune alerte.
  Future<void> forgetDevice(String secret) =>
      _call('DELETE', 'api/appareil', secret);

  Future<Followed> join({required String secret, required String code}) async {
    final json = await _call('POST', 'api/rejoindre', secret, {'code': code});
    return Followed.fromJson(Map<String, dynamic>.from(json['suivi'] as Map));
  }

  /// Les personnes suivies et leurs alertes des 30 derniers jours.
  Future<(List<Followed>, List<CircleAlert>)> followed(String secret) async {
    final json = await _call('GET', 'api/suivis', secret);
    return (
      [
        for (final f in (json['suivis'] as List? ?? const []))
          Followed.fromJson(Map<String, dynamic>.from(f as Map)),
      ],
      [
        for (final a in (json['alertes'] as List? ?? const []))
          CircleAlert.fromJson(Map<String, dynamic>.from(a as Map)),
      ],
    );
  }

  Future<void> unfollow({required String secret, required String circleId}) =>
      _call('DELETE', 'api/suivis/$circleId', secret);
}
