// Lecture des alertes Hestia reçues de nRF Cloud, rédaction des SMS et des
// notifications.
// Le format du message est décrit dans firmware/README.md ; le texte des SMS
// reprend celui que le bijou rédige lui-même (firmware/src/text.c).

export const APP_ID = 'HESTIA_ALERT';
export const MAX_CONTACTS = 5;

export const PHONE = /^\+\d{8,15}$/;
// Clé du cercle de proches, choisie par l'application (firmware/src/config.h).
export const CIRCLE_KEY = /^[A-Za-z0-9_-]{16,32}$/;

/**
 * nRF Cloud livre le champ « data » tel quel (objet), ou sous forme de texte
 * JSON, parfois encodé en base64, selon la façon dont l'appareil l'a envoyé.
 */
function decodeData(data) {
  if (data && typeof data === 'object') return data;
  if (typeof data !== 'string') return null;
  const fromBase64 = (s) =>
    new TextDecoder().decode(Uint8Array.from(atob(s), (c) => c.charCodeAt(0)));
  for (const decode of [(s) => s, fromBase64]) {
    try {
      const parsed = JSON.parse(decode(data));
      if (parsed && typeof parsed === 'object') return parsed;
    } catch {
      // Essai suivant.
    }
  }
  return null;
}

function text(value, maxLength) {
  return typeof value === 'string' ? value.slice(0, maxLength) : '';
}

/** Retourne l'alerte nettoyée, ou null si les données ne sont pas exploitables. */
export function parseAlert(rawData) {
  const data = decodeData(rawData);
  if (!data || !Array.isArray(data.contacts)) return null;

  const contacts = [...new Set(data.contacts)]
    .filter((phone) => typeof phone === 'string' && PHONE.test(phone))
    .slice(0, MAX_CONTACTS);

  const p = data.position;
  const position =
    p && Number.isFinite(p.lat) && Number.isFinite(p.lon) &&
    Math.abs(p.lat) <= 90 && Math.abs(p.lon) <= 180
      ? {
          lat: p.lat,
          lon: p.lon,
          accuracy: Number.isFinite(p.accuracy) ? p.accuracy : null,
          // Âge en secondes si la position vient du dernier relevé mémorisé
          // par le bijou ; 0 si elle est actuelle.
          age: Number.isFinite(p.age) && p.age > 0 ? p.age : 0,
        }
      : null;

  return {
    test: data.type === 'test',
    name: text(data.name, 64),
    message: text(data.message, 400),
    battery:
      Number.isInteger(data.battery) && data.battery >= 0 && data.battery <= 100
        ? data.battery
        : null,
    contacts,
    position,
    // Absente si le bijou n'a pas de cercle : seuls les SMS partent alors.
    key: typeof data.key === 'string' && CIRCLE_KEY.test(data.key) ? data.key : null,
  };
}

/**
 * Extrait les alertes Hestia d'une livraison de nRF Cloud. Les autres
 * messages de l'appareil (localisation, état…) sont ignorés.
 */
export function extractAlerts(body) {
  const alerts = [];
  for (const item of Array.isArray(body?.messages) ? body.messages : []) {
    const message = item?.message;
    if (!message || message.appId !== APP_ID) continue;
    const alert = parseAlert(message.data);
    if (alert) {
      alerts.push({
        ...alert,
        deviceId: String(item.deviceId ?? ''),
        // Permet de reconnaître une alerte relivrée par nRF Cloud.
        messageId: item.messageId ? String(item.messageId) : null,
      });
    }
  }
  return alerts;
}

/** « 7 min », « 1 h 05 » ou « 2 j », comme le bijou (firmware/src/text.c). */
function formatAge(seconds) {
  const minutes = Math.floor(seconds / 60);
  if (minutes < 1) return "moins d'une minute";
  if (minutes < 60) return `${minutes} min`;
  if (minutes < 24 * 60) {
    return `${Math.floor(minutes / 60)} h ${String(minutes % 60).padStart(2, '0')}`;
  }
  return `${Math.floor(minutes / (24 * 60))} j`;
}

function positionLine(position) {
  if (!position) return 'Position inconnue pour le moment.';
  const link = `https://maps.google.com/?q=${position.lat.toFixed(5)},${position.lon.toFixed(5)}`;
  const label = position.age
    ? `Dernière position connue, il y a ${formatAge(position.age)}`
    : 'Position';
  if (position.accuracy === null) return `${label} : ${link}`;
  const margin =
    position.accuracy >= 1000
      ? `${Math.round(position.accuracy / 1000)} km`
      : `${Math.max(1, Math.round(position.accuracy))} m`;
  return `${label} (à environ ${margin} près) : ${link}`;
}

const TEST_PREFIX = "[TEST - pas d'urgence] ";

function wearer(alert) {
  return alert.name || 'Le porteur du bijou';
}

function alertMessage(alert) {
  return alert.message || `${wearer(alert)} a appuyé sur son bouton d'urgence et a besoin d'aide.`;
}

export function composeSms(alert) {
  const prefix = alert.test ? TEST_PREFIX : '';
  return `${prefix}${alertMessage(alert)}\n${positionLine(alert.position)}`;
}

/**
 * Titre et texte de la notification envoyée aux proches qui ont
 * l'application. Pas de lien dans le texte : toucher la notification ouvre
 * l'application, qui montre la carte.
 */
export function composePush(alert) {
  const title = alert.test ? `Alerte de test : ${wearer(alert)}` : `${wearer(alert)} a besoin d'aide`;
  let where = 'Position inconnue pour le moment.';
  if (alert.position?.age) {
    where = `Touchez pour voir sa dernière position connue (il y a ${formatAge(alert.position.age)}).`;
  } else if (alert.position) {
    where = 'Touchez pour voir sa position.';
  }
  return { title, body: `${alert.test ? TEST_PREFIX : ''}${alertMessage(alert)}\n${where}` };
}
