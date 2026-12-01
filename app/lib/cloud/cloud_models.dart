/// Données échangées avec le serveur d'alertes (server/src/api.js).
library;

/// Un proche qui a rejoint le cercle du porteur depuis l'application.
class CircleMember {
  const CircleMember({
    required this.id,
    required this.name,
    required this.phone,
    required this.since,
  });

  final String id;

  /// Nom du contact, tel que le porteur l'a enregistré.
  final String name;

  /// Numéro du contact invité : relie le membre à la liste des contacts.
  final String phone;
  final DateTime since;

  factory CircleMember.fromJson(Map<String, dynamic> json) => CircleMember(
    id: json['id'] as String,
    name: (json['nom'] ?? '') as String,
    phone: (json['telephone'] ?? '') as String,
    since: _date(json['depuis']),
  );
}

class Invitation {
  const Invitation({required this.code, required this.expires});

  /// 8 caractères, sans tiret.
  final String code;
  final DateTime expires;

  /// « K7MQ-2XPA » : plus facile à lire et à dicter.
  String get displayCode =>
      code.length == 8 ? '${code.substring(0, 4)}-${code.substring(4)}' : code;

  factory Invitation.fromJson(Map<String, dynamic> json) => Invitation(
    code: json['code'] as String,
    expires: _date(json['expire_le']),
  );
}

/// Une personne dont ce téléphone reçoit les alertes.
class Followed {
  const Followed({required this.id, required this.name, required this.since});

  final String id;

  /// Nom du porteur du bijou.
  final String name;
  final DateTime since;

  factory Followed.fromJson(Map<String, dynamic> json) => Followed(
    id: json['id'] as String,
    name: (json['nom'] ?? '') as String,
    since: _date(json['depuis']),
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'nom': name,
    'depuis': since.millisecondsSinceEpoch,
  };
}

class AlertPosition {
  const AlertPosition({
    required this.lat,
    required this.lon,
    this.accuracy,
    this.age = Duration.zero,
  });

  final double lat;
  final double lon;

  /// Marge d'erreur en mètres, si connue.
  final double? accuracy;

  /// Âge de la position au moment de l'alerte : zéro si elle est actuelle,
  /// sinon elle vient du dernier relevé gardé en mémoire par le bijou.
  final Duration age;

  Uri get mapUrl => Uri.parse(
    'https://maps.google.com/?q=${lat.toStringAsFixed(5)},${lon.toStringAsFixed(5)}',
  );

  Map<String, dynamic> toJson() => {
    'lat': lat,
    'lon': lon,
    'precision': accuracy,
    'age': age.inSeconds,
  };

  static AlertPosition? fromJson(Object? json) {
    if (json is! Map) return null;
    final lat = _number(json['lat']);
    final lon = _number(json['lon']);
    if (lat == null || lon == null) return null;
    return AlertPosition(
      lat: lat,
      lon: lon,
      accuracy: _number(json['precision']),
      age: Duration(seconds: _number(json['age'])?.round() ?? 0),
    );
  }
}

/// Une alerte reçue d'un proche suivi.
class CircleAlert {
  const CircleAlert({
    required this.id,
    required this.circleId,
    required this.receivedAt,
    required this.test,
    required this.name,
    required this.message,
    this.battery,
    this.position,
  });

  final int id;
  final String circleId;
  final DateTime receivedAt;
  final bool test;

  /// Nom du porteur, tel que le bijou l'a envoyé.
  final String name;
  final String message;
  final int? battery;
  final AlertPosition? position;

  String get wearer => name.isEmpty ? 'Votre proche' : name;

  factory CircleAlert.fromJson(Map<String, dynamic> json) => CircleAlert(
    id: (json['id'] as num).toInt(),
    circleId: (json['cercle_id'] ?? '') as String,
    receivedAt: _date(json['recue_le']),
    test: json['test'] == true,
    name: (json['nom'] ?? '') as String,
    message: (json['message'] ?? '') as String,
    battery: _number(json['batterie'])?.round(),
    position: AlertPosition.fromJson(json['position']),
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'cercle_id': circleId,
    'recue_le': receivedAt.millisecondsSinceEpoch,
    'test': test,
    'nom': name,
    'message': message,
    'batterie': battery,
    'position': position?.toJson(),
  };

  /// Alerte lue dans une notification : Firebase n'y transmet que des
  /// textes. Retourne null si ce n'est pas une alerte Hestia.
  static CircleAlert? fromPush(Map<String, dynamic> data) {
    final id = int.tryParse('${data['alerte_id']}');
    if (data['type'] != 'alerte' || id == null) return null;
    return CircleAlert(
      id: id,
      circleId: '${data['cercle_id'] ?? ''}',
      receivedAt: _date(int.tryParse('${data['recue_le']}')),
      test: data['test'] == '1',
      name: '${data['nom'] ?? ''}',
      message: '${data['message'] ?? ''}',
      battery: int.tryParse('${data['batterie']}'),
      position: AlertPosition.fromJson({
        'lat': data['lat'],
        'lon': data['lon'],
        'precision': data['precision'],
        'age': data['age'],
      }),
    );
  }
}

double? _number(Object? value) => switch (value) {
  num n => n.toDouble(),
  String s => double.tryParse(s),
  _ => null,
};

DateTime _date(Object? millis) => millis is num
    ? DateTime.fromMillisecondsSinceEpoch(millis.toInt())
    : DateTime.now();
