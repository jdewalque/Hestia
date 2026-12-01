-- Proches qui reçoivent les alertes d'un bijou sur l'application.
-- Appliquer avec : npx wrangler d1 migrations apply hestia --remote

-- Un cercle par bijou. Le bijou envoie sa clé avec chaque alerte ; le serveur
-- n'en garde que l'empreinte.
CREATE TABLE cercles (
  id TEXT PRIMARY KEY,              -- SHA-256 de la clé du bijou
  nom TEXT NOT NULL DEFAULT '',     -- nom du porteur, montré aux proches
  cree_le INTEGER NOT NULL          -- millisecondes depuis 1970, comme toutes les dates
);

-- Téléphones des proches. L'application tire un secret au hasard ; le
-- serveur n'en garde que l'empreinte.
CREATE TABLE appareils (
  id TEXT PRIMARY KEY,              -- SHA-256 du secret de l'appareil
  jeton TEXT,                       -- jeton Firebase ; NULL si pas de notification possible
  plateforme TEXT NOT NULL DEFAULT '',
  maj_le INTEGER NOT NULL
);

-- Qui suit qui. Un proche entre dans un cercle avec un code d'invitation.
CREATE TABLE membres (
  id TEXT PRIMARY KEY,              -- identifiant aléatoire, montré au porteur
  cercle_id TEXT NOT NULL REFERENCES cercles(id) ON DELETE CASCADE,
  appareil_id TEXT NOT NULL REFERENCES appareils(id) ON DELETE CASCADE,
  nom TEXT NOT NULL DEFAULT '',     -- nom du contact, tel que le porteur l'a saisi
  telephone TEXT NOT NULL DEFAULT '', -- numéro du contact : relie le membre à la liste du porteur
  depuis INTEGER NOT NULL,
  UNIQUE (cercle_id, appareil_id)
);
CREATE INDEX membres_appareil ON membres (appareil_id);

-- Codes à usage unique, valables 7 jours.
CREATE TABLE invitations (
  code TEXT PRIMARY KEY,
  cercle_id TEXT NOT NULL REFERENCES cercles(id) ON DELETE CASCADE,
  nom TEXT NOT NULL DEFAULT '',
  telephone TEXT NOT NULL DEFAULT '',
  expire_le INTEGER NOT NULL
);
CREATE INDEX invitations_cercle ON invitations (cercle_id);

-- Alertes reçues, gardées 30 jours pour que l'application les affiche même
-- si la notification a été manquée.
CREATE TABLE alertes (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  cercle_id TEXT NOT NULL REFERENCES cercles(id) ON DELETE CASCADE,
  message_id TEXT UNIQUE,           -- identifiant nRF Cloud : une alerte relivrée n'est gardée qu'une fois
  recue_le INTEGER NOT NULL,
  donnees TEXT NOT NULL             -- JSON : test, nom, message, batterie, position
);
CREATE INDEX alertes_cercle ON alertes (cercle_id, recue_le);
