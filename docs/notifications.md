# Notifications aux proches

Un proche qui installe l'application reçoit les alertes du porteur en
notification sur son téléphone, sans bijou et sans SMS. Les SMS Twilio
continuent de partir en parallèle : les deux voies restent actives tant que
les notifications n'ont pas fait leurs preuves.

Exemple : Marie, 84 ans, porte le bijou. Son fils Paul est dans ses contacts
d'urgence. Marie l'invite depuis son application ; Paul installe Hestia sur
son téléphone, choisit « Je veux recevoir les alertes d'un proche » et entre
le code. Quand Marie appuie sur le bouton, Paul reçoit le SMS habituel et une
notification qui ouvre l'alerte : position sur la carte, heure, batterie,
bouton pour appeler le 112.

## Comment ça marche

```
Application de Marie ──clé du cercle (Bluetooth)──► Bijou
        │                                             │
        │ crée un code d'invitation                   │ alerte + clé
        ▼                                             ▼
     Serveur ◄──────────────────────────────────── nRF Cloud
        ▲   │
  code  │   │ notification (Firebase)
        │   ▼
Application de Paul
```

1. **La clé du cercle.** Au premier réglage, l'application du porteur tire une
   clé secrète (16 octets au hasard, 22 caractères) et l'envoie au bijou avec
   les autres réglages (`key` dans `set_config`, voir
   `docs/protocole-ble.md`). Le bijou la joint à chaque alerte
   (`firmware/README.md`).
2. **L'invitation.** Dans « Mes contacts d'urgence », le porteur touche
   « Inviter sur l'application » sous un contact. L'application crée le
   cercle sur le serveur (authentifiée par la clé), puis un code à usage
   unique valable 7 jours, par exemple `K7MQ-2XPA`, à dicter ou à envoyer par
   SMS ou WhatsApp.
3. **Le proche rejoint.** Son application tire un secret propre au téléphone,
   l'inscrit sur le serveur avec son jeton Firebase, puis envoie le code. Le
   téléphone devient membre du cercle.
4. **L'alerte.** nRF Cloud pousse l'alerte au serveur, comme avant. Le serveur
   envoie les SMS, et en parallèle retrouve le cercle par la clé, garde
   l'alerte 30 jours et l'envoie en notification à chaque téléphone membre.

Le serveur ne garde que les empreintes (SHA-256) de la clé et des secrets des
téléphones. Il garde aussi, pour chaque cercle : le nom du porteur, le nom et
le numéro des contacts qui ont rejoint, et les alertes des 30 derniers jours.

### Pourquoi une clé plutôt que le numéro de téléphone

Relier un proche par son numéro supposerait de vérifier ce numéro (par SMS,
donc payant). Sans vérification, n'importe qui pourrait s'inscrire avec le
numéro d'un contact et recevoir la position du porteur. Avec la clé, seul un
téléphone invité par le porteur reçoit ses alertes.

### Ce que voit chacun

| | Porteur | Proche |
|---|---|---|
| Premier écran | « Je porte le bijou » | « Je veux recevoir les alertes d'un proche » |
| Accueil | État du bijou, réglages, test | Personnes suivies, alerte récente en tête, dernières alertes |
| Contacts | Sous chaque contact : « Inviter sur l'application », ou « Reçoit aussi les alertes sur l'application » | — |
| Alerte | — | Plein écran dès la notification touchée (ou reçue application ouverte) : message, heure, position, batterie, carte, 112 |

Retirer un contact retire aussi ses notifications. Un proche peut arrêter de
suivre quelqu'un, ou repasser en mode porteur : son téléphone est alors
oublié par le serveur.

Les alertes de test arrivent aussi aux proches, marquées « essai », sur un
canal de notification plus discret.

## Mise en service

Dans l'ordre : Firebase, le serveur, puis l'application.

### 1. Créer le projet Firebase

1. Sur [console.firebase.google.com](https://console.firebase.google.com),
   créer un projet (Google Analytics n'est pas utile).
2. Installer les outils, une seule fois :

   ```bash
   npm install -g firebase-tools
   ```

   ```bash
   dart pub global activate flutterfire_cli
   ```

   ```bash
   firebase login
   ```

3. Dans le dossier `app/` :

   ```bash
   flutterfire configure --platforms=android,ios
   ```

   Choisir le projet créé. La commande enregistre les applications Android et
   iPhone (`com.hestia.hestia`) dans Firebase et remplace
   `app/lib/firebase_options.dart`. Ce fichier ne contient pas de secret : il
   peut être versionné.

Tant que ce fichier n'est pas remplacé, l'application fonctionne sans
notifications.

### 2. Donner au serveur l'accès à Firebase

1. Console Firebase → ⚙ Paramètres du projet → « Comptes de service » →
   « Générer une nouvelle clé privée ». Un fichier JSON est téléchargé.
   **C'est un secret** : ne pas le mettre dans le dépôt.
2. Depuis `server/`, l'enregistrer sur le serveur, puis supprimer le fichier :

   ```bash
   npx wrangler secret put FCM_SERVICE_ACCOUNT < ~/Downloads/<fichier>.json
   ```

### 3. Créer la base de données du serveur

Depuis `server/` :

```bash
npx wrangler d1 create hestia
```

Dans `server/wrangler.toml`, retirer les `#` du bloc `[[d1_databases]]` et
remplacer `database_id` par l'identifiant affiché. Puis créer les tables et
déployer :

```bash
npx wrangler d1 migrations apply hestia --remote
```

```bash
npx wrangler deploy
```

Détails et routes de l'API : `server/README.md`, « Notifications aux proches ».

### 4. Compiler l'application avec l'adresse du serveur

L'adresse est donnée à la compilation :

```bash
cd app
flutter run --dart-define=HESTIA_SERVEUR=https://hestia-alertes.<votre-compte>.workers.dev
```

Sans elle, l'application ne propose ni invitations ni mode proche.

### 5. Mettre à jour le firmware

Le bijou doit avoir le firmware qui gère la clé du cercle. Avec un firmware
plus ancien, la clé est ignorée : les SMS partent, mais pas les
notifications. Les réglages déjà enregistrés dans le bijou sont conservés lors
de la mise à jour.

### 6. Essayer

1. Sur le téléphone du porteur : ajouter un contact, puis « Inviter sur
   l'application ».
2. Sur un second téléphone (Android) : « Je veux recevoir les alertes d'un
   proche », « Ajouter un proche », entrer le code.
3. Sur le téléphone du porteur : « Tester l'alerte ». Le second téléphone
   reçoit une notification « Alerte de test ».

Sans le bijou : `server/scripts/essai.sh`, avec la clé du cercle en troisième
argument (elle se lit sur le port série du bijou avec
`{"id":1,"cmd":"get_config"}`).

## iPhone

Les notifications vers un iPhone passent par Apple (APNs), qui exige un
compte **Apple Developer payant** (99 $ par an). Avec une équipe gratuite
(« Personal Team »), Xcode refuse la capacité « Push Notifications » et
l'application ne s'installe plus. Elle n'est donc **pas activée** dans le
projet pour le moment.

En attendant, sur iPhone, le mode proche fonctionne sans notification :
l'application affiche qu'elle ne peut pas encore en recevoir, et montre les
alertes à chaque ouverture (et toutes les minutes tant qu'elle reste
ouverte). Le proche reçoit toujours le SMS.

Pour activer les notifications avec un compte payant :

1. Xcode → `app/ios/Runner.xcworkspace` → cible Runner → « Signing &
   Capabilities » → « + Capability » : ajouter **Push Notifications**, puis
   **Time Sensitive Notifications** (une vraie alerte passe alors même en
   mode « Concentration »).
2. Sur [developer.apple.com](https://developer.apple.com/account/resources/authkeys/list),
   créer une clé APNs (« Keys » → « + » → « Apple Push Notifications
   service »). Télécharger le fichier `.p8` et noter son identifiant et celui
   de l'équipe.
3. Console Firebase → Paramètres du projet → « Cloud Messaging » →
   application Apple → envoyer la clé `.p8`.

Rien à changer dans le code ni sur le serveur : le message envoyé contient
déjà la partie iPhone.

Pour aller plus loin : Apple accorde sur demande les **alertes critiques**
(son même en mode silencieux), justement pour ce genre d'usage.

## Android

- L'application crée deux canaux de notification : « Alertes » (priorité
  haute, vibration longue, visible sur l'écran verrouillé) et « Alertes de
  test ». L'utilisateur peut, dans les réglages du téléphone, autoriser le
  canal « Alertes » à passer outre « Ne pas déranger ».
- Android 13 et plus demande l'autorisation d'afficher des notifications au
  passage en mode proche. Si elle est refusée, l'accueil le signale.

## Limites

- **Pas encore de suppression des SMS.** Un proche qui a l'application reçoit
  à la fois le SMS et la notification. Quand les notifications auront fait
  leurs preuves, le serveur pourra ne plus envoyer de SMS aux contacts qui ont
  rejoint le cercle.
- **La clé du cercle transite par le Bluetooth** (non chiffré) et par
  nRF Cloud, comme les numéros des contacts : quelqu'un qui la lit pourrait
  créer des invitations. Même limite que les réglages actuels.
- **Pas d'accusé de réception.** Le porteur ne sait pas qui a vu l'alerte.
  Piste : un bouton « Je m'en occupe » qui préviendrait les autres proches.
- **Jeton Firebase classique.** L'application utilise `getToken()`, marqué
  obsolète dans `firebase_messaging` 17 au profit de `register()` (identifiant
  d'installation). Le serveur envoie dans le champ `token`, qui accepte les
  deux : la migration ne touchera que `app/lib/cloud/push.dart`.
