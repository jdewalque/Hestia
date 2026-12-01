// API de l'application mobile, sous /api/.
//
// Deux sortes d'appelants, chacun authentifié par un secret qu'il est seul à
// connaître (en-tête « Authorization: Bearer … ») :
//
// - le porteur du bijou, par la clé du cercle, celle que son application a
//   envoyée au bijou. Il invite ses contacts et voit qui a rejoint ;
// - un proche, par le secret de son appareil, tiré au hasard par son
//   application. Il rejoint un cercle avec un code d'invitation, reçoit les
//   notifications et relit les alertes.
//
// Le serveur ne garde que les empreintes de ces secrets. Les routes sont
// décrites dans server/README.md.

import { CIRCLE_KEY, PHONE } from './alert.js';
import { ALERT_RETENTION_MS } from './circle.js';
import { CODE_LENGTH, randomCode, randomId, sha256Hex } from './secrets.js';

const DEVICE_SECRET = /^[A-Za-z0-9_-]{32,128}$/;
const INVITATION_LIFETIME_MS = 7 * 24 * 3600 * 1000;
const MAX_PENDING_INVITATIONS = 20;
const MAX_ALERTS = 50;

class ApiError extends Error {
  constructor(status, message) {
    super(message);
    this.status = status;
  }
}

function json(status, payload) {
  return new Response(JSON.stringify(payload), {
    status,
    headers: { 'content-type': 'application/json; charset=utf-8' },
  });
}

function bearer(request, format) {
  const match = /^Bearer (\S+)$/.exec(request.headers.get('authorization') ?? '');
  if (!match || !format.test(match[1])) throw new ApiError(401, 'secret absent ou mal formé');
  return match[1];
}

async function readBody(request) {
  let body;
  try {
    body = await request.json();
  } catch {
    throw new ApiError(400, 'JSON invalide');
  }
  if (!body || typeof body !== 'object' || Array.isArray(body)) {
    throw new ApiError(400, 'objet JSON attendu');
  }
  return body;
}

function text(value, maxLength) {
  return typeof value === 'string' ? value.trim().slice(0, maxLength) : '';
}

function phone(value) {
  if (typeof value !== 'string' || !PHONE.test(value)) {
    throw new ApiError(400, 'numéro de téléphone invalide');
  }
  return value;
}

// --- Porteur du bijou ---------------------------------------------------------

/**
 * PUT /api/cercle {nom, contacts: [{telephone}]}
 * Crée le cercle ou met à jour le nom du porteur. Les proches dont le numéro
 * n'est plus dans les contacts sont retirés : retirer un contact dans
 * l'application coupe aussi ses notifications.
 */
async function putCircle(db, circleId, body) {
  if (!Array.isArray(body.contacts)) throw new ApiError(400, 'liste de contacts attendue');
  const phones = new Set(body.contacts.map((c) => phone(c?.telephone)));
  const now = Date.now();

  await db
    .prepare(
      'INSERT INTO cercles (id, nom, cree_le) VALUES (?, ?, ?) ' +
        'ON CONFLICT (id) DO UPDATE SET nom = excluded.nom',
    )
    .bind(circleId, text(body.nom, 64), now)
    .run();

  const [{ results: members }, { results: invitations }] = await Promise.all([
    db.prepare('SELECT id, nom, telephone, depuis FROM membres WHERE cercle_id = ? ORDER BY depuis')
      .bind(circleId).all(),
    db.prepare('SELECT code, telephone, expire_le FROM invitations WHERE cercle_id = ?')
      .bind(circleId).all(),
  ]);
  const removed = [
    ...members.filter((m) => !phones.has(m.telephone))
      .map((m) => db.prepare('DELETE FROM membres WHERE id = ?').bind(m.id)),
    ...invitations.filter((i) => !phones.has(i.telephone) || i.expire_le < now)
      .map((i) => db.prepare('DELETE FROM invitations WHERE code = ?').bind(i.code)),
  ];
  if (removed.length > 0) await db.batch(removed);

  return {
    membres: members
      .filter((m) => phones.has(m.telephone))
      .map(({ id, nom, telephone, depuis }) => ({ id, nom, telephone, depuis })),
  };
}

/**
 * POST /api/cercle/invitations {nom, telephone}
 * Crée un code à usage unique pour le contact donné, valable 7 jours.
 */
async function createInvitation(db, circleId, body) {
  const telephone = phone(body.telephone);
  const circle = await db.prepare('SELECT id FROM cercles WHERE id = ?').bind(circleId).first();
  if (!circle) throw new ApiError(404, 'cercle inconnu');

  const now = Date.now();
  await db.prepare('DELETE FROM invitations WHERE expire_le < ?').bind(now).run();
  const pending = await db
    .prepare('SELECT COUNT(*) AS n FROM invitations WHERE cercle_id = ?')
    .bind(circleId)
    .first('n');
  if (pending >= MAX_PENDING_INVITATIONS) throw new ApiError(429, 'trop d\'invitations en attente');

  const expires = now + INVITATION_LIFETIME_MS;
  // Une collision est très improbable (40 bits), mais ne coûte qu'un essai.
  for (let attempt = 0; attempt < 3; attempt++) {
    const code = randomCode();
    const { meta } = await db
      .prepare(
        'INSERT OR IGNORE INTO invitations (code, cercle_id, nom, telephone, expire_le) ' +
          'VALUES (?, ?, ?, ?, ?)',
      )
      .bind(code, circleId, text(body.nom, 64), telephone, expires)
      .run();
    if (meta.changes === 1) return { code, expire_le: expires };
  }
  throw new ApiError(503, 'réessayez');
}

// --- Proche --------------------------------------------------------------------

/**
 * PUT /api/appareil {jeton, plateforme}
 * Enregistre l'appareil et son jeton Firebase (null si les notifications sont
 * indisponibles, par exemple refusées par l'utilisateur).
 */
async function putDevice(db, deviceId, body) {
  const token = typeof body.jeton === 'string' && body.jeton.length <= 4096 ? body.jeton : null;
  const platform = ['android', 'ios'].includes(body.plateforme) ? body.plateforme : '';
  const statements = [
    db
      .prepare(
        'INSERT INTO appareils (id, jeton, plateforme, maj_le) VALUES (?, ?, ?, ?) ' +
          'ON CONFLICT (id) DO UPDATE SET jeton = excluded.jeton, ' +
          'plateforme = excluded.plateforme, maj_le = excluded.maj_le',
      )
      .bind(deviceId, token, platform, Date.now()),
  ];
  // Application réinstallée : l'ancien appareil ne doit pas recevoir en double.
  if (token) {
    statements.push(
      db.prepare('UPDATE appareils SET jeton = NULL WHERE jeton = ? AND id <> ?').bind(token, deviceId),
    );
  }
  await db.batch(statements);
  return { ok: true };
}

/** DELETE /api/appareil : oublie l'appareil et tous ses suivis. */
async function deleteDevice(db, deviceId) {
  await db.prepare('DELETE FROM appareils WHERE id = ?').bind(deviceId).run();
  return { ok: true };
}

/** POST /api/rejoindre {code} : entre dans le cercle qui a créé ce code. */
async function join(db, deviceId, body) {
  const code = text(body.code, 32).toUpperCase().replace(/[^A-Z0-9]/g, '');
  if (code.length !== CODE_LENGTH) throw new ApiError(400, 'code mal formé');

  const now = Date.now();
  const invitation = await db
    .prepare(
      'SELECT i.cercle_id, i.nom, i.telephone, c.nom AS porteur FROM invitations i ' +
        'JOIN cercles c ON c.id = i.cercle_id WHERE i.code = ? AND i.expire_le >= ?',
    )
    .bind(code, now)
    .first();
  if (!invitation) throw new ApiError(404, 'code inconnu ou expiré');

  await db.batch([
    db.prepare('INSERT OR IGNORE INTO appareils (id, jeton, plateforme, maj_le) VALUES (?, NULL, \'\', ?)')
      .bind(deviceId, now),
    db
      .prepare(
        'INSERT INTO membres (id, cercle_id, appareil_id, nom, telephone, depuis) ' +
          'VALUES (?, ?, ?, ?, ?, ?) ON CONFLICT (cercle_id, appareil_id) ' +
          'DO UPDATE SET nom = excluded.nom, telephone = excluded.telephone',
      )
      .bind(randomId(), invitation.cercle_id, deviceId, invitation.nom, invitation.telephone, now),
    db.prepare('DELETE FROM invitations WHERE code = ?').bind(code),
  ]);
  const since = await db
    .prepare('SELECT depuis FROM membres WHERE cercle_id = ? AND appareil_id = ?')
    .bind(invitation.cercle_id, deviceId)
    .first('depuis');
  return { suivi: { id: invitation.cercle_id, nom: invitation.porteur, depuis: since } };
}

/**
 * GET /api/suivis
 * Les personnes suivies et leurs alertes des 30 derniers jours, sans celles
 * d'avant l'arrivée du proche dans le cercle.
 */
async function listFollowed(db, deviceId) {
  const [{ results: followed }, { results: alerts }] = await Promise.all([
    db
      .prepare(
        'SELECT c.id, c.nom, m.depuis FROM membres m JOIN cercles c ON c.id = m.cercle_id ' +
          'WHERE m.appareil_id = ? ORDER BY m.depuis',
      )
      .bind(deviceId)
      .all(),
    db
      .prepare(
        'SELECT a.id, a.cercle_id, a.recue_le, a.donnees FROM alertes a ' +
          'JOIN membres m ON m.cercle_id = a.cercle_id ' +
          'WHERE m.appareil_id = ? AND a.recue_le >= m.depuis AND a.recue_le >= ? ' +
          'ORDER BY a.recue_le DESC LIMIT ?',
      )
      .bind(deviceId, Date.now() - ALERT_RETENTION_MS, MAX_ALERTS)
      .all(),
  ]);
  return {
    suivis: followed.map(({ id, nom, depuis }) => ({ id, nom, depuis })),
    alertes: alerts.map(({ id, cercle_id, recue_le, donnees }) => ({
      id, cercle_id, recue_le, ...JSON.parse(donnees),
    })),
  };
}

/** DELETE /api/suivis/<id> : ne plus suivre cette personne. */
async function unfollow(db, deviceId, circleId) {
  await db
    .prepare('DELETE FROM membres WHERE cercle_id = ? AND appareil_id = ?')
    .bind(circleId, deviceId)
    .run();
  return { ok: true };
}

// --- Aiguillage ----------------------------------------------------------------

async function route(request, env, path) {
  const db = env.DB;
  const { method } = request;

  if (path === '/api/cercle' || path === '/api/cercle/invitations') {
    const circleId = await sha256Hex(bearer(request, CIRCLE_KEY));
    if (path === '/api/cercle' && method === 'PUT') {
      return putCircle(db, circleId, await readBody(request));
    }
    if (path === '/api/cercle/invitations' && method === 'POST') {
      return createInvitation(db, circleId, await readBody(request));
    }
    throw new ApiError(405, 'méthode non prise en charge');
  }

  const followed = /^\/api\/suivis\/([0-9a-f]{64})$/.exec(path);
  if (['/api/appareil', '/api/rejoindre', '/api/suivis'].includes(path) || followed) {
    const deviceId = await sha256Hex(bearer(request, DEVICE_SECRET));
    if (path === '/api/appareil' && method === 'PUT') {
      return putDevice(db, deviceId, await readBody(request));
    }
    if (path === '/api/appareil' && method === 'DELETE') return deleteDevice(db, deviceId);
    if (path === '/api/rejoindre' && method === 'POST') {
      return join(db, deviceId, await readBody(request));
    }
    if (path === '/api/suivis' && method === 'GET') return listFollowed(db, deviceId);
    if (followed && method === 'DELETE') return unfollow(db, deviceId, followed[1]);
    throw new ApiError(405, 'méthode non prise en charge');
  }

  throw new ApiError(404, 'adresse inconnue');
}

export async function handleApi(request, env) {
  if (!env.DB) {
    console.error('API indisponible : base de données D1 non reliée (voir README)');
    return json(503, { erreur: 'service indisponible' });
  }
  const path = new URL(request.url).pathname.replace(/\/+$/, '');
  try {
    return json(200, await route(request, env, path));
  } catch (error) {
    if (error instanceof ApiError) return json(error.status, { erreur: error.message });
    console.error(`Erreur sur ${request.method} ${path} : ${error.stack ?? error}`);
    return json(500, { erreur: 'erreur interne' });
  }
}
