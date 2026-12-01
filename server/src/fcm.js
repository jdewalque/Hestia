// Envoi des notifications push par Firebase Cloud Messaging (API HTTP v1).
//
// Firebase relaie vers Android et, si une clé APNs est enregistrée dans la
// console Firebase, vers iPhone. Le serveur s'authentifie avec un « compte de
// service » Google : un fichier JSON enregistré dans le réglage
// FCM_SERVICE_ACCOUNT (voir README).

import { base64url } from './secrets.js';

const SCOPE = 'https://www.googleapis.com/auth/firebase.messaging';
const TOKEN_URL = 'https://oauth2.googleapis.com/token';

// Jeton d'accès Google gardé tant que l'instance du serveur reste en vie : il
// vaut une heure, inutile d'en redemander un à chaque alerte.
let cachedToken = null;

/** Oublie le jeton d'accès gardé en mémoire (tests). */
export function forgetAccessToken() {
  cachedToken = null;
}

/** Lit le compte de service, ou retourne null s'il est absent ou incomplet. */
export function serviceAccount(env) {
  if (!env.FCM_SERVICE_ACCOUNT) return null;
  try {
    const account = JSON.parse(env.FCM_SERVICE_ACCOUNT);
    return account.project_id && account.client_email && account.private_key ? account : null;
  } catch {
    return null;
  }
}

function pemToDer(pem) {
  const body = pem.replace(/-----[^-]+-----/g, '').replace(/\s+/g, '');
  return Uint8Array.from(atob(body), (c) => c.charCodeAt(0));
}

/** Obtient un jeton d'accès en signant une demande (JWT) avec la clé du compte. */
async function accessToken(account, fetchImpl) {
  const now = Date.now();
  if (cachedToken && cachedToken.email === account.client_email && cachedToken.expires > now) {
    return cachedToken.value;
  }

  const iat = Math.floor(now / 1000);
  const unsigned =
    `${base64url(JSON.stringify({ alg: 'RS256', typ: 'JWT' }))}.` +
    base64url(JSON.stringify({
      iss: account.client_email, scope: SCOPE, aud: TOKEN_URL, iat, exp: iat + 3600,
    }));
  const key = await crypto.subtle.importKey(
    'pkcs8', pemToDer(account.private_key),
    { name: 'RSASSA-PKCS1-v1_5', hash: 'SHA-256' }, false, ['sign'],
  );
  const signature = await crypto.subtle.sign(
    'RSASSA-PKCS1-v1_5', key, new TextEncoder().encode(unsigned),
  );

  const response = await fetchImpl(TOKEN_URL, {
    method: 'POST',
    headers: { 'content-type': 'application/x-www-form-urlencoded' },
    body: new URLSearchParams({
      grant_type: 'urn:ietf:params:oauth:grant-type:jwt-bearer',
      assertion: `${unsigned}.${base64url(new Uint8Array(signature))}`,
    }).toString(),
  });
  if (!response.ok) throw new Error(`Google a refusé le compte de service (HTTP ${response.status})`);
  const { access_token: value, expires_in: lifetime } = await response.json();
  // Une minute de marge pour ne pas présenter un jeton sur le point d'expirer.
  cachedToken = { email: account.client_email, value, expires: now + (lifetime - 60) * 1000 };
  return value;
}

/**
 * Message FCM d'une alerte. Une vraie alerte passe en priorité maximale, sur
 * le canal Android « alertes » (créé par l'application) et en notification
 * « urgente » sur iPhone ; un essai reste discret.
 */
function fcmMessage(token, push) {
  return {
    token,
    notification: { title: push.title, body: push.body },
    // FCM n'accepte que des textes dans « data ».
    data: Object.fromEntries(
      Object.entries(push.data).filter(([, v]) => v !== null && v !== undefined)
        .map(([k, v]) => [k, String(v)]),
    ),
    android: {
      priority: 'HIGH',
      ttl: push.test ? '3600s' : '86400s',
      notification: {
        channel_id: push.test ? 'essais' : 'alertes',
        tag: push.tag,
        default_sound: true,
        notification_priority: push.test ? 'PRIORITY_DEFAULT' : 'PRIORITY_MAX',
        visibility: 'PUBLIC',
      },
    },
    apns: {
      headers: { 'apns-priority': '10', 'apns-push-type': 'alert' },
      payload: {
        aps: { sound: 'default', 'interruption-level': push.test ? 'active' : 'time-sensitive' },
      },
    },
  };
}

/**
 * Envoie une notification à un appareil.
 * `invalidToken` est vrai si Firebase ne connaît plus ce jeton (application
 * désinstallée) : il faut alors l'oublier.
 *
 * @returns {Promise<{ok: boolean, detail: string, invalidToken?: boolean}>}
 */
export async function sendPush(env, token, push, fetchImpl = fetch) {
  const account = serviceAccount(env);
  if (!account) return { ok: false, detail: 'compte de service Firebase absent ou illisible' };

  let response;
  try {
    const bearer = await accessToken(account, fetchImpl);
    response = await fetchImpl(
      `https://fcm.googleapis.com/v1/projects/${encodeURIComponent(account.project_id)}/messages:send`,
      {
        method: 'POST',
        headers: { authorization: `Bearer ${bearer}`, 'content-type': 'application/json' },
        body: JSON.stringify({ message: fcmMessage(token, push) }),
      },
    );
  } catch (error) {
    return { ok: false, detail: `Firebase injoignable : ${error.message}` };
  }

  if (response.ok) return { ok: true, detail: 'envoyée' };

  // {"error": {"code": 404, "status": "NOT_FOUND", "details": [{"errorCode": "UNREGISTERED"}]}}
  let error = {};
  try {
    error = (await response.json()).error ?? {};
  } catch {
    // Réponse illisible : on garde le code HTTP.
  }
  const code = error.details?.find((d) => d.errorCode)?.errorCode ?? error.status;
  if (response.status === 401 || response.status === 403) forgetAccessToken();
  return {
    ok: false,
    detail: `Firebase ${code ?? response.status} : ${error.message ?? ''}`,
    invalidToken: code === 'UNREGISTERED' || response.status === 404,
  };
}
