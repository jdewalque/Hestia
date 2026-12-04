# Hestia

Bijou connecté avec bouton d'urgence : une pression envoie la position du
porteur par SMS à ses contacts, et en notification à ceux qui ont
l'application. Prototype sur Thingy:91 X.

- `docs/architecture.md` — **à lire en premier** : architecture, fonctionnement
  et fonctionnalités, en résumé.
- `app/` — application mobile (Flutter, Android et iPhone) pour régler le bijou.
- `firmware/` — firmware du bijou pour le Thingy:91 X (voir `firmware/README.md`).
- `server/` — serveur qui transforme les alertes reçues par nRF Cloud en SMS
  et en notifications (voir `server/README.md`).
- `docs/protocole-ble.md` — dialogue entre l'application et le bijou.
- `docs/consommation.md` — consommation estimée et autonomie du bijou.
- `docs/consommation/` — modèle Excel de consommation par architecture (PCB).
- `docs/essais/` — essais de signal en situation réelle (Excel et statistiques).
- `docs/notifications.md` — notifications aux proches qui ont l'application.

## Application

![Bienvenue, accueil, contacts](docs/captures/ecrans-1.png)
![Nouveau contact, liste, accueil](docs/captures/ecrans-2.png)

Au premier lancement, on choisit son rôle.

- **Porteur du bijou** : relier le bijou au téléphone, choisir les contacts
  d'urgence et les inviter sur l'application, saisir son nom et le message
  d'alerte, voir l'état du bijou (batterie, réseau mobile) et envoyer une
  alerte de test.
- **Proche** (sans bijou) : rejoindre le cercle d'une personne avec le code
  qu'elle a partagé, recevoir ses alertes en notification et les consulter
  (carte, heure, batterie).

Les réglages sont enregistrés sur le téléphone puis envoyés au bijou dès qu'il
est à portée.

### Lancer l'application

Il faut [Flutter](https://docs.flutter.dev/get-started/install) et un téléphone
branché (le Bluetooth ne fonctionne pas sur émulateur).

```bash
cd app
flutter run --dart-define=HESTIA_SERVEUR=https://hestia-alertes.<votre-compte>.workers.dev
```

Sans l'adresse du serveur, l'application fonctionne, mais sans invitations ni
mode proche. Les notifications demandent aussi Firebase : voir
`docs/notifications.md`.

Sans bijou, le lien « Essayer sans bijou » de l'écran d'accueil lance un mode
démonstration avec un bijou simulé.

### Tests

```bash
cd app
flutter test
```
