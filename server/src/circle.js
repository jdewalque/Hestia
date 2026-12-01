// Notifications aux proches qui ont l'application.
//
// Le bijou joint à chaque alerte la clé de son cercle. Le serveur retrouve le
// cercle par l'empreinte de cette clé, garde l'alerte 30 jours (l'application
// l'affiche même si la notification a été manquée) et l'envoie en
// notification à chaque appareil membre.

import { composePush } from './alert.js';
import { sendPush, serviceAccount } from './fcm.js';
import { sha256Hex } from './secrets.js';

export const ALERT_RETENTION_MS = 30 * 24 * 3600 * 1000;

/** Ce qui est gardé d'une alerte et rendu à l'application. */
export function alertRecord(alert) {
  return {
    test: alert.test,
    nom: alert.name,
    message: alert.message,
    batterie: alert.battery,
    position: alert.position && {
      lat: alert.position.lat,
      lon: alert.position.lon,
      precision: alert.position.accuracy,
      age: alert.position.age,
    },
  };
}

async function storeAlert(db, circleId, alert, now) {
  if (alert.messageId) {
    const known = await db
      .prepare('SELECT id, recue_le FROM alertes WHERE message_id = ?')
      .bind(alert.messageId)
      .first();
    if (known) return known;
  }
  await db.prepare('DELETE FROM alertes WHERE recue_le < ?').bind(now - ALERT_RETENTION_MS).run();
  return db
    .prepare(
      'INSERT INTO alertes (cercle_id, message_id, recue_le, donnees) VALUES (?, ?, ?, ?) ' +
        'RETURNING id, recue_le',
    )
    .bind(circleId, alert.messageId, now, JSON.stringify(alertRecord(alert)))
    .first();
}

/**
 * Garde l'alerte et l'envoie aux appareils du cercle.
 *
 * @returns {Promise<{results: {ok: boolean, detail: string}[], detail: string}>}
 *   un résultat par notification tentée ; `detail` résume pour les journaux.
 */
export async function notifyCircle(env, alert, fetchImpl = fetch) {
  if (!env.DB) return { results: [], detail: 'base de données absente' };
  if (!alert.key) return { results: [], detail: 'pas de clé de cercle dans l\'alerte' };

  const db = env.DB;
  const circleId = await sha256Hex(alert.key);
  const circle = await db.prepare('SELECT id FROM cercles WHERE id = ?').bind(circleId).first();
  if (!circle) return { results: [], detail: 'cercle inconnu (aucun proche invité)' };

  const stored = await storeAlert(db, circleId, alert, Date.now());
  const { results: devices } = await db
    .prepare(
      'SELECT a.id, a.jeton FROM membres m JOIN appareils a ON a.id = m.appareil_id ' +
        'WHERE m.cercle_id = ? AND a.jeton IS NOT NULL',
    )
    .bind(circleId)
    .all();
  if (devices.length === 0) return { results: [], detail: 'aucun appareil à prévenir' };
  if (!serviceAccount(env)) {
    return { results: [], detail: `${devices.length} appareil(s), mais Firebase n'est pas configuré` };
  }

  const position = alert.position;
  const push = {
    ...composePush(alert),
    test: alert.test,
    tag: `alerte-${stored.id}`,
    // Assez pour afficher l'alerte même si l'application ne joint pas le serveur.
    data: {
      type: 'alerte',
      alerte_id: stored.id,
      cercle_id: circleId,
      recue_le: stored.recue_le,
      test: alert.test ? '1' : '0',
      nom: alert.name,
      message: alert.message,
      batterie: alert.battery,
      lat: position?.lat,
      lon: position?.lon,
      precision: position?.accuracy,
      age: position?.age,
    },
  };

  const results = await Promise.all(
    devices.map((device) => sendPush(env, device.jeton, push, fetchImpl)),
  );
  // Application désinstallée : on oublie le jeton pour ne plus essayer.
  const stale = devices.filter((_, i) => results[i].invalidToken);
  if (stale.length > 0) {
    await db.batch(
      stale.map((device) =>
        db.prepare('UPDATE appareils SET jeton = NULL WHERE id = ?').bind(device.id),
      ),
    );
  }
  const sent = results.filter((r) => r.ok).length;
  return { results, detail: `${sent}/${devices.length} appareil(s) prévenu(s)` };
}
