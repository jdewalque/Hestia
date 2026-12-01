// Invitations et rôle de proche : l'application face à un faux serveur
// d'alertes et à un faux service de notifications.

import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:hestia/app_state.dart';
import 'package:hestia/cloud/cloud_models.dart';
import 'package:hestia/cloud/hestia_api.dart';
import 'package:hestia/cloud/push.dart';
import 'package:hestia/jewel/demo_jewel.dart';
import 'package:hestia/main.dart';
import 'package:hestia/models.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

final _circleId = 'c' * 64;

/// Faux serveur : reprend juste assez de server/src/api.js.
class _FakeServer {
  final List<String> calls = [];
  final Map<String, String?> devices = {}; // secret -> jeton
  final Map<String, Map<String, dynamic>> invitations = {};
  final List<Map<String, dynamic>> members = [];
  final List<Map<String, dynamic>> alerts = [];
  String wearerName = '';
  String? circleKey;
  bool offline = false;

  late final HestiaApi api = HestiaApi(
    'https://hestia.example',
    client: MockClient(_handle),
  );

  Future<http.Response> _handle(http.Request request) async {
    final route = '${request.method} ${request.url.path}';
    calls.add(route);
    if (offline) throw http.ClientException('hors ligne');
    final secret = request.headers['authorization']!.substring('Bearer '.length);
    final body = request.body.isEmpty
        ? const <String, dynamic>{}
        : jsonDecode(request.body) as Map<String, dynamic>;
    http.Response json(Object payload, [int status = 200]) => http.Response(
      jsonEncode(payload),
      status,
      headers: {'content-type': 'application/json; charset=utf-8'},
    );

    switch (route) {
      case 'PUT /api/cercle':
        circleKey = secret;
        wearerName = body['nom'] as String;
        final phones = {for (final c in body['contacts'] as List) c['telephone']};
        members.removeWhere((m) => !phones.contains(m['telephone']));
        return json({'membres': members});
      case 'POST /api/cercle/invitations':
        if (secret != circleKey) return json({'erreur': 'cercle inconnu'}, 404);
        invitations['K7MQ2XPA'] = body;
        return json({'code': 'K7MQ2XPA', 'expire_le': 1800000000000});
      case 'PUT /api/appareil':
        devices[secret] = body['jeton'] as String?;
        return json({'ok': true});
      case 'DELETE /api/appareil':
        devices.remove(secret);
        members.clear();
        return json({'ok': true});
      case 'POST /api/rejoindre':
        final invitation = invitations.remove(body['code']);
        if (invitation == null) return json({'erreur': 'code inconnu'}, 404);
        members.add({
          'id': 'm1',
          'nom': invitation['nom'],
          'telephone': invitation['telephone'],
          'depuis': 1700000000000,
          'appareil': secret,
        });
        return json({
          'suivi': {'id': _circleId, 'nom': wearerName, 'depuis': 1700000000000},
        });
      case 'GET /api/suivis':
        final follows = members.any((m) => m['appareil'] == secret);
        return json({
          'suivis': [
            if (follows) {'id': _circleId, 'nom': wearerName, 'depuis': 1700000000000},
          ],
          'alertes': follows ? alerts : [],
        });
    }
    if (route == 'DELETE /api/suivis/$_circleId') {
      members.removeWhere((m) => m['appareil'] == secret);
      return json({'ok': true});
    }
    return json({'erreur': 'adresse inconnue'}, 404);
  }
}

class _FakePush implements PushService {
  PushStatus status = PushStatus.enabled;
  String? currentToken = 'jeton-paul';
  Map<String, dynamic>? launchedBy;
  final _messages = StreamController<Map<String, dynamic>>.broadcast();

  void receive(Map<String, dynamic> data) => _messages.add(data);

  @override
  Future<PushStatus> enable() async => status;
  @override
  Future<String?> token() async =>
      status == PushStatus.enabled ? currentToken : null;
  @override
  Stream<String> get tokenRefresh => const Stream.empty();
  @override
  Stream<Map<String, dynamic>> get messages => _messages.stream;
  @override
  Future<Map<String, dynamic>?> initialMessage() async => launchedBy;
  @override
  String get platform => 'android';
}

/// Notification telle que le serveur l'envoie (server/src/circle.js).
Map<String, dynamic> _push({String test = '0', String? age}) => {
  'type': 'alerte',
  'alerte_id': '7',
  'cercle_id': _circleId,
  'recue_le': '${DateTime.now().millisecondsSinceEpoch}',
  'test': test,
  'nom': 'Marie Dupont',
  'message': "Marie Dupont a besoin d'aide.",
  'batterie': '82',
  'lat': '50.84673',
  'lon': '4.35247',
  'precision': '21',
  'age': ?age,
};

Future<AppState> _state(
  _FakeServer server,
  _FakePush push, [
  Map<String, Object> saved = const {},
]) async {
  SharedPreferences.setMockInitialValues(saved);
  final prefs = await SharedPreferences.getInstance();
  return AppState(
    prefs,
    api: server.api,
    push: push,
    linkFactory: ({required demo}) =>
        DemoJewel(delay: const Duration(milliseconds: 10)),
  );
}

void _phoneSize(WidgetTester tester) {
  tester.view.physicalSize = const Size(1080, 2400);
  tester.view.devicePixelRatio = 2.5;
  addTearDown(tester.view.reset);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('modèles', () {
    test('une alerte lue dans une notification', () {
      final alert = CircleAlert.fromPush(_push(age: '420'))!;
      expect(alert.id, 7);
      expect(alert.test, isFalse);
      expect(alert.battery, 82);
      expect(alert.position!.accuracy, 21);
      expect(alert.position!.age, const Duration(minutes: 7));
      expect(
        alert.position!.mapUrl.toString(),
        'https://maps.google.com/?q=50.84673,4.35247',
      );
      expect(CircleAlert.fromPush({'type': 'autre'}), isNull);

      // Sans position.
      final unknown = CircleAlert.fromPush({..._push()}..remove('lat'))!;
      expect(unknown.position, isNull);
    });

    test('le secret tiré au hasard convient au bijou et au serveur', () {
      final secrets = {for (var i = 0; i < 50; i++) randomSecret()};
      expect(secrets, hasLength(50));
      expect(secrets.every(RegExp(r'^[A-Za-z0-9_-]{22}$').hasMatch), isTrue);
      expect(randomSecret(32), hasLength(43));
    });
  });

  group('client du serveur', () {
    test('code refusé et réseau absent', () async {
      final server = _FakeServer();
      await expectLater(
        server.api.join(secret: 's' * 43, code: 'XXXXXXXX'),
        throwsA(isA<CloudException>().having((e) => e.error, 'error', CloudError.invalidCode)),
      );
      server.offline = true;
      await expectLater(
        server.api.followed('s' * 43),
        throwsA(isA<CloudException>().having((e) => e.error, 'error', CloudError.network)),
      );
    });
  });

  group('proche', () {
    test('inscription, code, alerte reçue en notification', () async {
      final server = _FakeServer();
      final push = _FakePush();
      final wearer = await _state(server, push);
      const paul = EmergencyContact(name: 'Paul', phone: '+32470123456');
      await wearer.updateConfig(
        const JewelConfig(wearerName: 'Marie Dupont', contacts: [paul]),
      );
      final invitation = await wearer.invite(paul);
      expect(invitation.displayCode, 'K7MQ-2XPA');
      expect(server.circleKey, wearer.config.circleKey);

      // Sur le téléphone de Paul.
      final state = await _state(server, push);
      await state.chooseRole(Role.caregiver);
      final caregiver = state.caregiver;
      await Future<void>.delayed(Duration.zero);
      await caregiver.refresh();
      expect(server.devices.values, ['jeton-paul']);
      expect(caregiver.pushStatus, PushStatus.enabled);

      final person = await caregiver.join('K7MQ2XPA');
      expect(person.name, 'Marie Dupont');
      expect(caregiver.followed.map((f) => f.name), ['Marie Dupont']);

      // Le porteur voit que Paul a rejoint.
      await wearer.refreshCircle();
      expect(wearer.members.map((m) => m.phone), [paul.phone]);

      // Une alerte arrive en notification : elle est à ouvrir et mise en avant.
      final opened = caregiver.alertsToOpen.first;
      push.receive(_push());
      expect((await opened).wearer, 'Marie Dupont');
      expect(caregiver.unseenAlert?.id, 7);
      caregiver.markSeen(caregiver.alerts.first);
      expect(caregiver.unseenAlert, isNull);

      // Retirer Paul des contacts lui coupe les alertes.
      await wearer.updateConfig(wearer.config.copyWith(contacts: []));
      await Future<void>.delayed(Duration.zero);
      await caregiver.refresh();
      expect(caregiver.followed, isEmpty);

      wearer.dispose();
      state.dispose();
    });

    test('changer de rôle fait oublier le téléphone au serveur', () async {
      final server = _FakeServer();
      final state = await _state(server, _FakePush());
      await state.chooseRole(Role.caregiver);
      await state.caregiver.refresh();
      expect(server.devices, hasLength(1));

      // Sans réseau : rien ne change.
      server.offline = true;
      await expectLater(state.chooseRole(Role.wearer), throwsA(isA<CloudException>()));
      expect(state.role, Role.caregiver);

      server.offline = false;
      await state.chooseRole(Role.wearer);
      expect(state.role, Role.wearer);
      expect(server.devices, isEmpty);
      state.dispose();
    });

    test('les alertes restent lisibles sans réseau', () async {
      final server = _FakeServer()
        ..wearerName = 'Marie'
        ..members.add({'appareil': 'x', 'telephone': '+32470123456'});
      final saved = {
        'role': 'caregiver',
        'caregiver_secret': 'x' * 43,
      };
      server.devices['x' * 43] = null;
      server.members.first['appareil'] = 'x' * 43;
      server.alerts.add(CircleAlert.fromPush(_push())!.toJson());

      final first = await _state(server, _FakePush(), saved);
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(first.caregiver.alerts, hasLength(1));
      first.dispose();

      // Redémarrage sans réseau : la copie locale s'affiche.
      server.offline = true;
      final prefs = await SharedPreferences.getInstance();
      final again = AppState(prefs, api: server.api, push: _FakePush());
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(again.caregiver.offline, isTrue);
      expect(again.caregiver.followed.map((f) => f.name), ['Marie']);
      expect(again.caregiver.alerts.single.position!.lat, 50.84673);
      again.dispose();
    });
  });

  testWidgets('parcours du proche : code, puis alerte en plein écran', (tester) async {
    _phoneSize(tester);
    final server = _FakeServer()
      ..wearerName = 'Marie Dupont'
      ..invitations['K7MQ2XPA'] = {'nom': 'Paul', 'telephone': '+32470123456'};
    final push = _FakePush()..status = PushStatus.unavailable;
    final state = await tester.runAsync(() => _state(server, push));
    await tester.pumpWidget(HestiaApp(state: state!));

    await tester.tap(find.text("Je veux recevoir les alertes d'un proche"));
    await tester.pumpAndSettle();
    expect(find.text('Mes proches'), findsOneWidget);
    expect(find.textContaining('Vous ne suivez encore personne'), findsOneWidget);
    // iPhone sans capacité Push, par exemple : l'utilisateur est prévenu.
    expect(find.textContaining('ne peut pas encore recevoir'), findsOneWidget);

    await tester.tap(find.text('Ajouter un proche'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField), 'abcd');
    await tester.tap(find.text('Valider'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Le code compte 8'), findsOneWidget);

    await tester.enterText(find.byType(TextFormField), 'zzzz-zzzz');
    await tester.tap(find.text('Valider'));
    await tester.pumpAndSettle();
    expect(find.textContaining("Ce code n'est pas valable"), findsOneWidget);
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextFormField), 'k7mq-2xpa');
    await tester.tap(find.text('Valider'));
    await tester.pumpAndSettle();
    expect(find.textContaining('vous recevrez les alertes de Marie Dupont'), findsOneWidget);
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    expect(find.text('Vous recevez les alertes de :'), findsOneWidget);
    expect(find.text('Marie Dupont'), findsOneWidget);

    // Une alerte arrive : elle s'ouvre par-dessus l'accueil.
    push.receive(_push(age: '420'));
    await tester.pumpAndSettle();
    expect(find.text("Marie Dupont a besoin d'aide"), findsOneWidget);
    expect(find.textContaining('relevée 7 min avant'), findsOneWidget);
    expect(find.text('Batterie du bijou : 82 %'), findsOneWidget);
    expect(find.text('Voir sur la carte'), findsOneWidget);
    expect(find.text('Appeler les secours (112)'), findsOneWidget);

    // Retour : l'alerte vue n'est plus mise en avant, mais reste dans la liste.
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text("Voir l'alerte"), findsNothing);
    await tester.scrollUntilVisible(
      find.text('Dernières alertes'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Marie Dupont'), findsWidgets);

    state.dispose();
  });

  testWidgets('notification qui lance l\'application', (tester) async {
    _phoneSize(tester);
    final server = _FakeServer();
    final push = _FakePush()..launchedBy = _push(test: '1');
    final state = await tester.runAsync(
      () => _state(server, push, {'role': 'caregiver'}),
    );
    await tester.pumpWidget(HestiaApp(state: state!));
    await tester.pumpAndSettle();
    expect(find.text("Essai de Marie Dupont, pas d'urgence"), findsOneWidget);
    // Un essai ne propose pas d'appeler les secours.
    expect(find.text('Appeler les secours (112)'), findsNothing);
    state.dispose();
  });

  testWidgets('le porteur invite un contact', (tester) async {
    _phoneSize(tester);
    final server = _FakeServer();
    final state = await tester.runAsync(
      () => _state(server, _FakePush(), {
        'role': 'wearer',
        'jewel_id': demoJewelId,
        'jewel_checked': true,
        'config': jsonEncode(
          const JewelConfig(
            wearerName: 'Marie',
            contacts: [EmergencyContact(name: 'Paul', phone: '+32470123456')],
            circleKey: 'Ab3_-xYz0123456789KLMN',
          ).toJson(),
        ),
      }),
    );
    await tester.pumpWidget(HestiaApp(state: state!));
    await tester.pumpAndSettle();

    await tester.tap(find.text("Mes contacts d'urgence"));
    await tester.pumpAndSettle();
    expect(server.calls, contains('PUT /api/cercle'));
    await tester.tap(find.text("Inviter sur l'application"));
    await tester.pumpAndSettle();
    expect(find.text('Invitation pour Paul'), findsOneWidget);
    expect(find.text('K7MQ-2XPA'), findsOneWidget);
    expect(find.text('Envoyer le code à Paul'), findsOneWidget);
    await tester.tap(find.text('Fermer'));
    await tester.pumpAndSettle();

    // Paul rejoint ; à la prochaine ouverture, la liste l'indique.
    server.members.add({
      'id': 'm1', 'nom': 'Paul', 'telephone': '+32470123456', 'depuis': 1700000000000,
    });
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.tap(find.text("Mes contacts d'urgence"));
    await tester.pumpAndSettle();
    expect(find.text("Reçoit aussi les alertes sur l'application"), findsOneWidget);
    expect(find.text("Inviter sur l'application"), findsNothing);

    state.dispose();
  });
}
