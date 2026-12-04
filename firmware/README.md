# Firmware du bijou (Thingy:91 X)

Firmware du nRF9151 du Thingy:91 X, pour le nRF Connect SDK **v3.4.x** (compilé
avec les versions 3.4.1 et 3.4.2).

Un appui maintenu sur le bouton localise le bijou, puis envoie l'alerte à
nRF Cloud et, par SMS, à chaque contact d'urgence. Les contacts, le nom et le
message viennent de l'application mobile, par Bluetooth.

## Ce que fait le bijou

### Alerte

1. Maintenir le bouton 1,5 seconde (le voyant passe au bleu fixe dès l'appui,
   puis au rouge clignotant quand l'alerte part).
2. Le bijou cherche sa position par Wi-Fi et antennes mobiles. S'il ne trouve
   rien, il se sert des derniers relevés gardés en mémoire (voir
   « Localisation »). Le GPS n'est pas utilisé.
3. Il envoie l'alerte par deux voies :
   - **nRF Cloud** d'abord (voir « Message envoyé à nRF Cloud ») ;
   - **SMS direct** à chaque contact ensuite, avec la position et sa marge
     d'erreur, ou « Position inconnue pour le moment ». Une position tirée
     de la mémoire est annoncée comme telle : « Dernière position connue,
     il y a 7 min (à environ 20 m près) : … ».

   L'alerte est réussie dès qu'une des deux voies fonctionne. Le voyant passe
   au vert dès que nRF Cloud a reçu l'alerte, sans attendre les SMS.
Si le réseau n'achemine pas les SMS (le modem répond `+CMS ERROR: 332` après
une trentaine de secondes), le bijou n'essaie pas les contacts suivants. C'est
le cas observé en NB-IoT chez Proximus.

### Message envoyé à nRF Cloud

Un message d'appareil au format JSON, avec l'identifiant `HESTIA_ALERT` :

```json
{
  "appId": "HESTIA_ALERT",
  "messageType": "DATA",
  "ts": 1700000000000,
  "data": {
    "type": "real",
    "name": "Marie Dupont",
    "message": "Marie Dupont a appuyé sur son bouton d'urgence et a besoin d'aide.",
    "battery": 82,
    "contacts": ["+32470123456"],
    "key": "Ab3_-xYz0123456789KLMN",
    "position": {"lat": 50.84673, "lon": 4.35247, "accuracy": 21}
  }
}
```

- `type` : `real` (bouton) ou `test` (essai depuis l'application).
- `position` est absent si le bijou n'a pas pu se localiser ; `accuracy` est la
  marge d'erreur en mètres. `age` (en secondes) n'apparaît que si la position
  vient des relevés gardés en mémoire : elle date alors d'il y a `age`
  secondes, par exemple `"position": {"lat": …, "lon": …, "accuracy": 21, "age": 420}`.
- `battery` (en %) et `ts` (millisecondes depuis 1970) sont absents s'ils sont
  inconnus.
- `contacts` : les numéros des contacts d'urgence, sans leurs noms. Le
  serveur d'alertes (`server/`) s'en sert pour envoyer les SMS.
- `key` : la clé du cercle de proches, reçue de l'application. Le serveur
  s'en sert pour prévenir par notification les proches qui ont
  l'application (`docs/notifications.md`). Absente si l'application ne l'a
  pas encore envoyée.

Le message le plus long possible fait environ 810 octets : il tient dans un
seul paquet CoAP de 1024 octets (vérifié par `tests/`).

Les réglages enregistrés par un firmware d'avant la clé du cercle sont relus
tels quels après la mise à jour : la clé est simplement vide jusqu'au
prochain envoi de l'application.

nRF Cloud pousse ce message au serveur d'alertes, qui envoie les SMS et les
notifications : voir `server/README.md`.

### Rapport de mesures (essais de terrain)

Après chaque alerte, réussie ou non, le bijou envoie à nRF Cloud un second
message, `HESTIA_RADIO`, qui décrit comment elle s'est passée. Il sert aux
essais dans la rue, le tram, le métro… : rien n'est à relever sur le bijou au
moment de l'essai. Le serveur d'alertes ne traite que `HESTIA_ALERT` et ignore
ces rapports.

```json
{
  "appId": "HESTIA_RADIO",
  "messageType": "DATA",
  "ts": 1700000050000,
  "data": {
    "seq": 3, "type": "real", "result": "ok",
    "alert_ts": 1700000000000, "uptime_s": 3600, "battery": 82, "total_ms": 40500,
    "net": {"at_press": true, "wait_ms": 0, "mode": "LTE-M", "plmn": "22210",
            "band": 20, "earfcn": 6300, "cell_id": "00A1B2C3", "pci": 123, "rrc": "idle"},
    "radio": {"rsrp": -97, "rsrq": -12.5, "snr": 6, "ce_level": 0, "energy": 7,
              "tx_power": 10, "tx_rep": 1, "rx_rep": 1, "pathloss": 110},
    "position": {"ms": 8200, "source": "wifi", "wifi_aps": 7, "cells": 3, "accuracy": 21},
    "cloud": {"ok": true, "ms": 900, "at_ms": 9100},
    "sms": {"contacts": 2, "sent": 0, "ms": 31000}
  }
}
```

| Champ | Signification |
|---|---|
| `seq` | Numéro du rapport depuis l'allumage : un trou signale un rapport perdu. |
| `result` | `ok` si l'alerte est partie, sinon `no_network`, `send_failed`, `no_contact`. |
| `alert_ts` | Heure de l'appui (ms depuis 1970). Absente si l'heure est inconnue ; `uptime_s` (secondes depuis l'allumage) reste toujours là. |
| `total_ms` | De l'appui à la fin de l'alerte, SMS compris. |
| `net.at_press` | Le bijou était déjà inscrit sur le réseau au moment de l'appui. |
| `net.wait_ms` | Attente du réseau mobile (absent s'il n'a pas été trouvé en 2 min). |
| `net.mode`, `plmn`, `band`, `earfcn`, `cell_id`, `pci` | Type de réseau (`LTE-M` ou `NB-IoT`), opérateur (MCC + MNC), bande, fréquence et cellule. |
| `radio` | Mesures du modem (`AT%CONEVAL`) juste après l'envoi : `rsrp` en dBm, `rsrq` et `snr` en dB, `ce_level` (répétitions, 0 à 3), `energy` (coût estimé d'un envoi, de 5 = excessif à 9 = excellent), `tx_power` (dBm), `tx_rep` et `rx_rep` (répétitions), `pathloss` (dB). Si la mesure échoue : `{"error": code}`, avec 1 = aucune cellule, 3 = cellules interdites, 6 = pas inscrit. |
| `position` | Durée de la localisation, relevé qui a donné la position (`wifi`, `wifi_memoire`, `antennes`, `wifi_ancien` ou `none`), bornes Wi-Fi et antennes vues, marge d'erreur en mètres, et `age` si la position vient de la mémoire. |
| `cloud` | Envoi de l'alerte à nRF Cloud : réussite, durée de l'envoi (`ms`) et délai depuis l'appui jusqu'à l'accusé de réception (`at_ms`). |
| `sms` | SMS directs : contacts, SMS partis, durée. |

Les durées comptent à partir du moment où l'alerte démarre, c'est-à-dire après
l'appui maintenu de 1,5 s. Elles ne comprennent pas le trajet nRF Cloud →
serveur → SMS jusqu'au téléphone du proche.

Si le rapport ne peut pas partir (pas de réseau, nRF Cloud injoignable), le
bijou le garde en mémoire (16 au plus, perdus s'il s'éteint) et réessaie après
chaque alerte et toutes les 2 minutes.

Pour un bijou de série, désactiver les rapports avec
`CONFIG_HESTIA_RADIO_REPORT=n` dans `prj.conf`.

### Voyant

| Voyant | Signification |
|---|---|
| Éteint | Tout va bien, bijou prêt. |
| Bleu, bref éclat toutes les 2 s | Recherche du réseau mobile. |
| Vert fixe 5 s | Réseau trouvé, ou alerte envoyée. |
| Bleu fixe | Bouton enfoncé. |
| Rouge clignotant | Alerte en cours d'envoi. |
| Rouge fixe 5 s | L'alerte n'a pas pu partir. |

### Localisation

Le Wi-Fi ne donne qu'une liste de bornes visibles ; c'est nRF Cloud qui la
convertit en coordonnées et les renvoie au bijou. Le bijou ne se connecte
jamais à un réseau Wi-Fi, il ne fait que les écouter. Il en va de même des
antennes mobiles : le modem relève celles qui l'entourent, nRF Cloud en
déduit une position, moins précise (souvent à quelques centaines de mètres
ou quelques kilomètres près).

**Relevés en mémoire.** Toutes les 5 minutes (la première fois 30 secondes
après l'allumage), le bijou relève les bornes Wi-Fi et garde ce relevé en
mémoire avec son heure. Rien n'est envoyé : seul le Wi-Fi s'allume, quelques
secondes. Un relevé sans borne ne remplace pas le précédent. La mémoire est
perdue si le bijou s'éteint. Les antennes mobiles ne sont pas mémorisées :
l'alerte attend de toute façon le réseau mobile, donc elles sont relevées à
ce moment-là.

**Au moment de l'alerte**, le bijou relève les bornes Wi-Fi et les antennes
(15 secondes au plus), puis demande à nRF Cloud de convertir, dans cet ordre,
jusqu'à obtenir une position (20 secondes au plus en tout) :

1. les bornes Wi-Fi actuelles ;
2. les bornes Wi-Fi en mémoire, si elles ont moins de 30 minutes ;
3. les antennes actuelles ;
4. les bornes Wi-Fi en mémoire plus anciennes.

Les positions 2 et 4 sont envoyées avec leur âge. Si nRF Cloud est
injoignable, aucune conversion n'est possible : l'alerte part sans position.

La bibliothèque de localisation de Nordic est réglée en « service externe »
(`CONFIG_LOCATION_SERVICE_EXTERNAL`) : elle fait les relevés et les confie au
firmware, qui décide seul quand les envoyer à nRF Cloud. Les durées et l'ordre
ci-dessus se règlent en tête de `src/position.c`.

Le Thingy doit être rattaché à votre compte nRF Cloud. Sinon, la connexion
échoue avec `nrf_cloud_coap_connect` → -111 dans les journaux. Pour le
rattacher : remettre le firmware d'origine avec l'application Quick Start de
nRF Connect for Desktop, y lire le jeton d'attestation, l'utiliser pour ajouter
l'appareil au compte, puis reflasher Hestia. Les identifiants restent dans le
modem.

## Mise en route

### 1. Activer le Bluetooth du Thingy:91 X (une seule fois)

Le Bluetooth est assuré par la seconde puce du Thingy (nRF5340), qui garde son
firmware d'origine. Il est désactivé à la sortie d'usine.

1. Brancher le Thingy:91 X en USB : un lecteur apparaît sur l'ordinateur.
2. Ouvrir le fichier `Config.txt` de ce lecteur et mettre `BLE_ENABLED=1`.
3. Enregistrer, éjecter le lecteur, puis éteindre et rallumer le Thingy.

### 2. Compiler

Depuis un terminal du nRF Connect SDK (ou avec l'extension nRF Connect de
VS Code) :

```bash
west build -p -b thingy91x/nrf9151/ns firmware
```

La carte doit être `thingy91x/nrf9151/ns`. VS Code propose parfois
`nrf9151dk/nrf9151/ns` : la compilation échoue alors sur `npm1300_charger`.

### 3. Flasher par USB

Avec l'application Programmer de nRF Connect for Desktop : allumer le Thingy en
maintenant son bouton (mode MCUboot), puis écrire `build/dfu_application.zip`.
Ou en ligne de commande :

```bash
west thingy91x-dfu
```

```bash
west thingy91x-reset
```

Avec une sonde de débogage branchée sur le Thingy (interrupteur SWD sur
« nRF91 »), `west flash` fonctionne aussi.

### 4. Vérifier

- **Journaux** : second port série USB du Thingy, à 1 000 000 bauds.
- **Dialogue avec l'application** : premier port série USB, à 115 200 bauds.
  On peut y taper une requête à la main, suivie d'Entrée :

  ```
  {"id":1,"cmd":"get_status"}
  ```

  Le bijou répond par exemple
  `{"id":1,"ok":true,"status":{"battery":82,"lte":"connected"}}`.
  Toutes les commandes sont décrites dans `docs/protocole-ble.md`.

## Tests

La logique indépendante du matériel (lecture des réglages, rédaction des SMS,
messages envoyés à nRF Cloud) se teste sur PC :

```bash
firmware/tests/run.sh ~/ncs/v3.4.2
```

## Organisation du code

| Fichier | Rôle |
|---|---|
| `src/main.c` | Démarrage. |
| `src/ui.c` | Bouton et voyant. |
| `src/alert.c` | Déroulement d'une alerte : localisation, nRF Cloud, SMS. |
| `src/position.c` | Relevés Wi-Fi et antennes, en arrière-plan et pendant l'alerte ; conversion en position. |
| `src/alert_json.c` | Message d'alerte envoyé à nRF Cloud. |
| `src/report.c`, `src/report_json.c` | Rapport de mesures envoyé après chaque alerte (essais de terrain). |
| `src/net.c` | Réseau mobile et session nRF Cloud. |
| `src/link.c` | Dialogue avec l'application (lignes JSON sur UART0). |
| `src/config.c`, `src/config_json.c` | Réglages : stockage en flash et JSON. |
| `src/text.c` | Rédaction des SMS, conversion des caractères. |
| `src/battery.c` | Niveau de batterie. |

## Limites connues du prototype

- **Bluetooth non sécurisé** : toute personne à portée peut lire et modifier
  les réglages.
- **Batterie estimée** d'après la tension : approximative, surtout pendant la
  charge ou quand le modem émet.
- **Consommation non optimisée** : la liaison série avec le nRF5340 reste
  active en permanence. Les relevés Wi-Fi toutes les 5 minutes consomment
  aussi. Estimation et pistes dans `docs/consommation.md` (environ 5 jours
  sur une batterie de 250 mAh, rien n'est encore mesuré).
- **Les numéros des contacts transitent par nRF Cloud**, dans chaque alerte.
- **SMS directs** : ils demandent une carte SIM et un réseau qui acheminent les
  SMS. Avec la SIM Proximus essayée, le bijou n'est accepté qu'en NB-IoT, où
  les SMS ne passent pas.
- **Caractères des SMS** : alphabet latin uniquement ; les émojis et autres
  alphabets deviennent « ? ».
