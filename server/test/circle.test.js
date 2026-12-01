// Proches qui ont l'application : invitations, cercle et notifications
// Firebase, de l'application jusqu'à l'alerte du bijou.

import assert from 'node:assert/strict';
import { createHmac, createVerify, generateKeyPairSync } from 'node:crypto';
import { beforeEach, test } from 'node:test';

import { forgetAccessToken } from '../src/fcm.js';
import { handleRequest } from '../src/index.js';
import { createD1 } from './d1.js';

const KEY = 'Ab3_-xYz0123456789KLMN'; // clé du cercle, dans le bijou et l'app du porteur
const PAUL = 'p'.repeat(43); // secret de l'appareil de Paul
const ZOE = 'z'.repeat(43);
const PAUL_PHONE = '+32470123456';
const ZOE_PHONE = '+33612345678';

const { privateKey, publicKey } = generateKeyPairSync('rsa', {
  modulusLength: 2048,
  privateKeyEncoding: { type: 'pkcs8', format: 'pem' },
  publicKeyEncoding: { type: 'spki', format: 'pem' },
});
const SERVICE_ACCOUNT = {
  type: 'service_account',
  project_id: 'hestia-test',
  client_email: 'hestia@hestia-test.iam.gserviceaccount.com',
  private_key: privateKey,
};

let env;
beforeEach(() => {
  forgetAccessToken();
  env = {
    NRFCLOUD_WEBHOOK_TOKEN: 'jeton-de-test',
    NRFCLOUD_WEBHOOK_SECRET: 'secret-de-test',
    TWILIO_ACCOUNT_SID: 'ACtest',
    TWILIO_AUTH_TOKEN: 'twilio-token',
    TWILIO_FROM: '+15005550006',
    FCM_SERVICE_ACCOUNT: JSON.stringify(SERVICE_ACCOUNT),
    DB: createD1(),
  };
});

/**
 * Faux Internet : Google (jeton d'accès), Firebase et Twilio. Note les appels ;
 * `unregistered` liste les jetons Firebase que Google dit inconnus.
 */
function fakeInternet({ unregistered = [] } = {}) {
  const calls = { oauth: [], push: [], sms: [] };
  const fetchImpl = async (url, init) => {
    if (url === 'https://oauth2.googleapis.com/token') {
      const assertion = new URLSearchParams(init.body).get('assertion');
      calls.oauth.push(assertion);
      return new Response(JSON.stringify({ access_token: 'acces-google', expires_in: 3600 }));
    }
    if (url.startsWith('https://fcm.googleapis.com/')) {
      const { message } = JSON.parse(init.body);
      calls.push.push({ url, auth: init.headers.authorization, ...message });
      return unregistered.includes(message.token)
        ? new Response(JSON.stringify({
            error: {
              code: 404, status: 'NOT_FOUND', message: 'Requested entity was not found.',
              details: [{ errorCode: 'UNREGISTERED' }],
            },
          }), { status: 404 })
        : new Response(JSON.stringify({ name: 'projects/hestia-test/messages/1' }));
    }
    if (url.startsWith('https://api.twilio.com/')) {
      calls.sms.push(new URLSearchParams(init.body).get('To'));
      return new Response('{}', { status: 201 });
    }
    throw new Error(`appel inattendu : ${url}`);
  };
  return { calls, fetchImpl };
}

async function api(method, path, secret, body) {
  const headers = { 'content-type': 'application/json' };
  if (secret) headers.authorization = `Bearer ${secret}`;
  const response = await handleRequest(
    new Request(`https://hestia.example${path}`, {
      method, headers, body: body === undefined ? undefined : JSON.stringify(body),
    }),
    env,
  );
  return { status: response.status, body: await response.json() };
}

/** Alerte livrée par nRF Cloud, signée comme il le fait. */
async function deliver(data, fetchImpl, messageId = `m-${Math.random()}`) {
  const raw = JSON.stringify({
    type: 'device.messages',
    messages: [{
      deviceId: 'nrf-351234567890123',
      messageId,
      message: { appId: 'HESTIA_ALERT', messageType: 'DATA', data },
    }],
  });
  const response = await handleRequest(
    new Request('https://hestia.example/', {
      method: 'POST',
      headers: {
        'content-type': 'application/json',
        'x-api-key': env.NRFCLOUD_WEBHOOK_TOKEN,
        'x-nrfcloud-signature': createHmac('sha256', env.NRFCLOUD_WEBHOOK_SECRET).update(raw).digest('hex'),
      },
      body: raw,
    }),
    env,
    fetchImpl,
  );
  return { status: response.status, body: await response.json() };
}

const alertData = (extra = {}) => ({
  type: 'real',
  name: 'Marie Dupont',
  message: "Marie Dupont a besoin d'aide.",
  battery: 82,
  contacts: [PAUL_PHONE, ZOE_PHONE],
  position: { lat: 50.84673, lon: 4.35247, accuracy: 21 },
  key: KEY,
  ...extra,
});

const contacts = (...phones) => phones.map((telephone) => ({ telephone }));

/** Le porteur invite un contact, qui rejoint le cercle depuis son téléphone. */
async function inviteAndJoin(deviceSecret, phone, name, token) {
  await api('PUT', '/api/cercle', KEY, { nom: 'Marie Dupont', contacts: contacts(PAUL_PHONE, ZOE_PHONE) });
  const invitation = await api('POST', '/api/cercle/invitations', KEY, { nom: name, telephone: phone });
  assert.equal(invitation.status, 200);
  await api('PUT', '/api/appareil', deviceSecret, { jeton: token, plateforme: 'android' });
  // Saisi comme l'affiche l'application, en minuscules et avec un tiret.
  const code = `${invitation.body.code.slice(0, 4)}-${invitation.body.code.slice(4)}`.toLowerCase();
  return api('POST', '/api/rejoindre', deviceSecret, { code });
}

test('un proche invité reçoit les alertes en notification', async () => {
  const joined = await inviteAndJoin(PAUL, PAUL_PHONE, 'Paul Martin', 'fcm-paul');
  assert.equal(joined.status, 200);
  assert.equal(joined.body.suivi.nom, 'Marie Dupont');
  assert.match(joined.body.suivi.id, /^[0-9a-f]{64}$/);

  // Le porteur voit que Paul a rejoint.
  const circle = await api('PUT', '/api/cercle', KEY, { nom: 'Marie Dupont', contacts: contacts(PAUL_PHONE, ZOE_PHONE) });
  assert.deepEqual(circle.body.membres.map((m) => [m.nom, m.telephone]), [['Paul Martin', PAUL_PHONE]]);

  const net = fakeInternet();
  const response = await deliver(alertData(), net.fetchImpl);
  assert.equal(response.status, 200);
  assert.deepEqual(response.body, {
    alertes: 1, sms_envoyes: 2, notifications_envoyees: 0, notifications_proches: 1, envois_echoues: 0,
  });
  // Les SMS partent toujours, en plus de la notification.
  assert.deepEqual(net.calls.sms, [PAUL_PHONE, ZOE_PHONE]);

  // Jeton d'accès Google : demande signée par la clé du compte de service.
  const [jwt] = net.calls.oauth;
  const [header, claims, signature] = jwt.split('.');
  const verifier = createVerify('RSA-SHA256');
  verifier.update(`${header}.${claims}`);
  assert.ok(verifier.verify(publicKey, Buffer.from(signature, 'base64url')));
  const payload = JSON.parse(Buffer.from(claims, 'base64url').toString());
  assert.equal(payload.iss, SERVICE_ACCOUNT.client_email);
  assert.equal(payload.scope, 'https://www.googleapis.com/auth/firebase.messaging');

  const [push] = net.calls.push;
  assert.equal(push.url, 'https://fcm.googleapis.com/v1/projects/hestia-test/messages:send');
  assert.equal(push.auth, 'Bearer acces-google');
  assert.equal(push.token, 'fcm-paul');
  assert.equal(push.notification.title, "Marie Dupont a besoin d'aide");
  assert.equal(push.notification.body, "Marie Dupont a besoin d'aide.\nTouchez pour voir sa position.");
  assert.equal(push.android.priority, 'HIGH');
  assert.equal(push.android.notification.channel_id, 'alertes');
  assert.equal(push.apns.payload.aps['interruption-level'], 'time-sensitive');
  assert.equal(push.data.type, 'alerte');
  assert.equal(push.data.test, '0');
  assert.equal(push.data.lat, '50.84673');
  assert.equal(push.data.cercle_id, joined.body.suivi.id);
  assert.ok(Object.values(push.data).every((v) => typeof v === 'string'));

  // L'alerte reste lisible dans l'application.
  const followed = await api('GET', '/api/suivis', PAUL);
  assert.deepEqual(followed.body.suivis.map((s) => s.nom), ['Marie Dupont']);
  const [stored] = followed.body.alertes;
  assert.equal(String(stored.id), push.data.alerte_id);
  assert.equal(stored.nom, 'Marie Dupont');
  assert.equal(stored.batterie, 82);
  assert.deepEqual(stored.position, { lat: 50.84673, lon: 4.35247, precision: 21, age: 0 });

  // Deuxième alerte : le jeton d'accès Google est réutilisé.
  await deliver(alertData({ type: 'test' }), net.fetchImpl);
  assert.equal(net.calls.oauth.length, 1);
  const testPush = net.calls.push[1];
  assert.equal(testPush.notification.title, 'Alerte de test : Marie Dupont');
  assert.match(testPush.notification.body, /^\[TEST - pas d'urgence\] /);
  assert.equal(testPush.android.notification.channel_id, 'essais');
});

test('un code d\'invitation ne sert qu\'une fois et expire', async () => {
  await api('PUT', '/api/cercle', KEY, { nom: 'Marie', contacts: contacts(PAUL_PHONE) });
  const { body: { code } } = await api('POST', '/api/cercle/invitations', KEY, { nom: 'Paul', telephone: PAUL_PHONE });
  assert.match(code, /^[A-HJ-NP-Z2-9]{8}$/);

  assert.equal((await api('POST', '/api/rejoindre', PAUL, { code })).status, 200);
  assert.equal((await api('POST', '/api/rejoindre', ZOE, { code })).status, 404);

  const { body: second } = await api('POST', '/api/cercle/invitations', KEY, { nom: 'Paul', telephone: PAUL_PHONE });
  env.DB.sqlite.prepare('UPDATE invitations SET expire_le = 0').run();
  assert.equal((await api('POST', '/api/rejoindre', ZOE, { code: second.code })).status, 404);
  assert.equal((await api('POST', '/api/rejoindre', ZOE, { code: 'COURT' })).status, 400);
});

test('retirer un contact coupe ses notifications', async () => {
  await inviteAndJoin(PAUL, PAUL_PHONE, 'Paul', 'fcm-paul');
  await inviteAndJoin(ZOE, ZOE_PHONE, 'Zoé', 'fcm-zoe');
  // Invitation pas encore utilisée pour Paul, qui va être retiré.
  const { body: pending } = await api('POST', '/api/cercle/invitations', KEY, { nom: 'Paul', telephone: PAUL_PHONE });

  const { body } = await api('PUT', '/api/cercle', KEY, { nom: 'Marie', contacts: contacts(ZOE_PHONE) });
  assert.deepEqual(body.membres.map((m) => m.nom), ['Zoé']);
  assert.equal((await api('POST', '/api/rejoindre', PAUL, { code: pending.code })).status, 404);

  const net = fakeInternet();
  await deliver(alertData({ contacts: [ZOE_PHONE] }), net.fetchImpl);
  assert.deepEqual(net.calls.push.map((p) => p.token), ['fcm-zoe']);
  assert.deepEqual((await api('GET', '/api/suivis', PAUL)).body, { suivis: [], alertes: [] });
});

test('un proche ne voit pas les alertes d\'avant son arrivée', async () => {
  await inviteAndJoin(PAUL, PAUL_PHONE, 'Paul', 'fcm-paul');
  await deliver(alertData(), fakeInternet().fetchImpl);
  await inviteAndJoin(ZOE, ZOE_PHONE, 'Zoé', 'fcm-zoe');
  assert.equal((await api('GET', '/api/suivis', PAUL)).body.alertes.length, 1);
  assert.equal((await api('GET', '/api/suivis', ZOE)).body.alertes.length, 0);
});

test('oublie le jeton d\'une application désinstallée', async () => {
  await inviteAndJoin(PAUL, PAUL_PHONE, 'Paul', 'fcm-paul');
  const net = fakeInternet({ unregistered: ['fcm-paul'] });
  const response = await deliver(alertData(), net.fetchImpl);
  // Les SMS sont partis : pas de nouvelle livraison.
  assert.equal(response.status, 200);
  assert.equal(response.body.envois_echoues, 1);
  assert.equal(env.DB.sqlite.prepare('SELECT jeton FROM appareils').get().jeton, null);

  await deliver(alertData(), net.fetchImpl);
  assert.equal(net.calls.push.length, 1);
});

test('une alerte relivrée par nRF Cloud n\'est gardée qu\'une fois', async () => {
  await inviteAndJoin(PAUL, PAUL_PHONE, 'Paul', 'fcm-paul');
  const net = fakeInternet();
  await deliver(alertData(), net.fetchImpl, 'meme-message');
  await deliver(alertData(), net.fetchImpl, 'meme-message');
  assert.equal((await api('GET', '/api/suivis', PAUL)).body.alertes.length, 1);
  assert.equal(net.calls.push[0].data.alerte_id, net.calls.push[1].data.alerte_id);
});

test('sans clé ou avec une clé inconnue, seuls les SMS partent', async () => {
  await inviteAndJoin(PAUL, PAUL_PHONE, 'Paul', 'fcm-paul');
  const net = fakeInternet();
  for (const key of [undefined, 'cle-dun-autre-bijou-123', 'trop courte']) {
    const response = await deliver(alertData({ key }), net.fetchImpl);
    assert.equal(response.body.sms_envoyes, 2);
  }
  assert.equal(net.calls.push.length, 0);
});

test('une panne de la base n\'empêche pas les SMS', async () => {
  await inviteAndJoin(PAUL, PAUL_PHONE, 'Paul', 'fcm-paul');
  env.DB.prepare = () => {
    throw new Error('D1 en panne');
  };
  const net = fakeInternet();
  const response = await deliver(alertData(), net.fetchImpl);
  assert.equal(response.status, 200);
  assert.equal(response.body.sms_envoyes, 2);
  assert.equal(response.body.envois_echoues, 1);
});

test('fonctionne avec les notifications seules, sans Twilio', async () => {
  for (const name of ['TWILIO_ACCOUNT_SID', 'TWILIO_AUTH_TOKEN', 'TWILIO_FROM']) delete env[name];
  await inviteAndJoin(PAUL, PAUL_PHONE, 'Paul', 'fcm-paul');
  const net = fakeInternet();
  const response = await deliver(alertData(), net.fetchImpl);
  assert.equal(response.status, 200);
  assert.equal(response.body.notifications_proches, 1);
  assert.deepEqual(net.calls.sms, []);

  // Rien n'est parti : nRF Cloud doit relivrer.
  const down = fakeInternet({ unregistered: ['fcm-paul'] });
  assert.equal((await deliver(alertData(), down.fetchImpl)).status, 502);
});

test('un appareil réinstallé ne reçoit pas en double', async () => {
  await inviteAndJoin(PAUL, PAUL_PHONE, 'Paul', 'fcm-paul');
  // Même jeton Firebase, nouveau secret (application réinstallée).
  const NEW = 'n'.repeat(43);
  await inviteAndJoin(NEW, PAUL_PHONE, 'Paul', 'fcm-paul');
  const net = fakeInternet();
  await deliver(alertData(), net.fetchImpl);
  assert.deepEqual(net.calls.push.map((p) => p.token), ['fcm-paul']);
});

test('ne plus suivre, ou oublier l\'appareil', async () => {
  const { body } = await inviteAndJoin(PAUL, PAUL_PHONE, 'Paul', 'fcm-paul');
  assert.equal((await api('DELETE', `/api/suivis/${body.suivi.id}`, PAUL)).status, 200);
  assert.deepEqual((await api('GET', '/api/suivis', PAUL)).body.suivis, []);

  await inviteAndJoin(PAUL, PAUL_PHONE, 'Paul', 'fcm-paul');
  assert.equal((await api('DELETE', '/api/appareil', PAUL)).status, 200);
  assert.equal(env.DB.sqlite.prepare('SELECT COUNT(*) AS n FROM membres').get().n, 0);
});

test('l\'API refuse les secrets absents ou mal formés', async () => {
  assert.equal((await api('PUT', '/api/cercle', null, { nom: 'x', contacts: [] })).status, 401);
  assert.equal((await api('PUT', '/api/cercle', 'court', { nom: 'x', contacts: [] })).status, 401);
  assert.equal((await api('GET', '/api/suivis', KEY)).status, 401); // une clé de cercle n'est pas un secret d'appareil
  assert.equal((await api('POST', '/api/cercle/invitations', KEY, { telephone: PAUL_PHONE })).status, 404);
  assert.equal((await api('PUT', '/api/cercle', KEY, { nom: 'x', contacts: contacts('0470') })).status, 400);
  assert.equal((await api('GET', '/api/inconnu', PAUL)).status, 404);
  assert.equal((await api('GET', '/api/cercle', KEY)).status, 405);

  delete env.DB;
  assert.equal((await api('GET', '/api/suivis', PAUL)).status, 503);
});
