# Liste des composants et fiches techniques à récupérer

But : rassembler les fiches techniques nécessaires au calcul théorique de la consommation de la batterie.

Source : nomenclature réellement commandée chez JLCPCB ([jlcpcb/bom_jlcpcb.csv](jlcpcb/bom_jlcpcb.csv)). Pour trouver une fiche, taper le numéro LCSC (C…) dans la recherche de lcsc.com. Si la page de la pièce n'a pas de lien « Fiche technique » (cas du nRF9151), aller sur le site du fabricant.

## Colonne « Remplaçable »

Un remplaçant doit toujours avoir **la même empreinte** (même taille, mêmes pattes aux mêmes endroits), sinon il faut modifier la carte.

| Niveau | Signification |
|---|---|
| **Non remplaçable** | Choix de conception. Un autre composant oblige à refaire la carte (et parfois le logiciel). En cas de rupture de stock, attendre ou commander ailleurs (Mouser, DigiKey) plutôt que chercher un substitut. |
| **Avec précaution** | Des équivalents existent, mais il faut comparer les fiches techniques (brochage, caractéristiques) avant de remplacer. |
| **Pièce standard** | Se remplace librement en gardant la valeur, la taille et les caractéristiques indiquées. |

## 1. À analyser pour le calcul de consommation

| Réf. | Composant | Fabricant | Référence | LCSC | Valeur à relever | Remplaçable |
|---|---|---|---|---|---|---|
| U1 | Modem LTE-M + processeur | Nordic | nRF9151-LACA-R7 | C22397843 | Courant en PSM, en eDRX, en émission et en réception LTE-M | **Non remplaçable** : aucun équivalent direct ; un autre modem demande de refaire la carte et le logiciel |
| U2 | Module Wi-Fi + Bluetooth | Espressif | ESP32-C6-MINI-1-N4 | C5736265 | Courant quand EN est à 0, pendant un scan Wi-Fi, en BLE | **Non remplaçable** : les autres modules MINI-1 (ex. ESP32-C3) ont la même taille mais un autre brochage ; la version -1U prend une antenne externe |
| U3 | Convertisseur 3,3 V | Texas Instruments | TPS63900DSKR | C1518762 | Courant de repos (Iq), courbe de rendement | **Non remplaçable** : choisi pour son Iq de 75 nA, sans équivalent broche à broche aussi économe |
| U4 | Chargeur de batterie | Microchip | MCP73832T-2ACI/OT | C38066 | Courant tiré de la batterie sans chargeur branché (fiche « MCP73831/2 ») | **Avec précaution** : même ordre des pattes en SOT-23-5, broche d'état à drain ouvert, même formule de résistance PROG, faible courant de fuite batterie |
| MK1 | Micro | Knowles | SPH0641LU4H-1 | C2879853 | Courant en fonctionnement | **Avec précaution** : autres micros PDM en 3,5 × 2,65 mm, mais brochage et position du trou à comparer |
| D1 | LED RGB | Würth | 150080M153000 | C6785001 | Tension directe de chaque couleur | **Avec précaution** : LED RGB 0805 à anode commune, même brochage ; recalculer R7 à R9 si les tensions directes diffèrent |
| U5 | eSIM | à choisir (1NCE ?) | — | pas de LCSC | Courant au repos (fiche à demander à l'opérateur) | **Pièce standard** : format MFF2 normalisé, même taille et même brochage pour toutes ; seul l'opérateur change |
| BT1 | Batterie LiPo | selon le vendeur | type LP502025 | pas de LCSC | Capacité réelle, autodécharge, consommation du circuit de protection | **Avec précaution** : vérifier les dimensions exactes, la présence du circuit de protection et sa consommation |

Documents conseillés pour le nRF9151 (sur docs.nordicsemi.com) :

- **nRF9151 Product Specification** : chapitre *Current consumption*, et schéma de référence (pour savoir si C15 sur DEC0 est nécessaire).
- **Online Power Profiler for LTE** de Nordic : calcule la consommation moyenne du modem à partir de l'usage (veille PSM, messages, taille des envois).

Le nRF9151 était affiché en rupture de stock sur LCSC le 24 novembre 2026 : vérifier le stock chez JLCPCB avant de commander.

Le circuit de protection intégré à la batterie consomme en permanence, souvent quelques µA. Ne pas l'oublier : en veille, il peut peser autant que le reste de la carte.

## 2. Retirés du calcul : ils ne consomment pas, mais restent utiles pour vérifier la carte

| Réf. | Composant | Fabricant | Référence | LCSC | Ce qu'on vérifie dans la fiche | Remplaçable |
|---|---|---|---|---|---|---|
| SW1 | Bouton | C&K | KSC641J LFS | C226344 | Force d'appui, hauteur | **Avec précaution** : même empreinte 6,2 × 6,2 mm, mais force d'appui et hauteur variables (la hauteur compte pour le boîtier) |
| L1 | Inductance 2,2 µH | Murata | DFE201612E-2R2M=P2 | C337893 | Empreinte (comparer avec la DFE201610P), résistance série (DCR) | **Avec précaution** : nombreux équivalents en 2016 ; vérifier courant de saturation et DCR (modèles recommandés dans la fiche TI du TPS63900) |
| D2 | Diode Schottky | Nexperia | PMEG3005EJ,115 | C552853 | Sens de montage, chute de tension | **Pièce standard** : boîtier SOD-323F, courant et tension suffisants, faible chute de tension |
| D3 | Protection contre les décharges électrostatiques | Techpublic | TPESD5V0S1UL | C2905616 | Sens de montage, tension de claquage | **Pièce standard** : boîtier SOD-882, 5 V, unidirectionnelle (attention au sens) |
| J1 | Connecteur d'antenne U.FL (non monté) | Hirose | U.FL-R-SMT-1(10) | — | Empreinte | **Pièce standard** : les compatibles I-PEX MHF1 et copies ont la même empreinte |

Pourquoi ils ne comptent pas :

- **SW1** : contact ouvert au repos. Pendant un appui, le courant passe par la résistance de tirage interne du nRF9151 (~250 µA pendant une ou deux secondes), une valeur donnée par la fiche du nRF9151.
- **L1** : ses pertes sont déjà comptées dans la courbe de rendement du TPS63900.
- **D2, D3** : placées sur l'entrée de charge, elles ne sont sous tension que lorsqu'un chargeur est branché.
- **J1** : pièce mécanique, non montée.

## 3. Passifs : seule la fuite des gros condensateurs compte, et c'est facultatif

Tous les passifs sont des **pièces standard** : on les remplace en gardant la valeur, la taille (0402, 0603, 0805), une tension égale ou supérieure et, pour les condensateurs, un diélectrique X5R ou X7R.

| Réf. | Composant | Référence | LCSC | Pour la batterie | Remplaçable |
|---|---|---|---|---|---|
| C1, C2 | Condensateur 47 µF | Murata GRM21BR60J476ME15L | C77072 | Fuite (résistance d'isolement) : à regarder en priorité | **Pièce standard** |
| C3, C5 | Condensateur 10 µF | Samsung CL10A106KP8NNNC | C19702 | Fuite, faible | **Pièce standard** |
| C4 | Condensateur 22 µF | Samsung CL21A226MAQNNNE | C45783 | Fuite, faible | **Pièce standard** |
| C6, C7 | Condensateur 4,7 µF | Samsung CL10A475KO8NNNC | C19666 | Négligeable | **Pièce standard** |
| C8 à C13 | Condensateur 100 nF | Samsung CL05B104KO5NNNC | C1525 | Négligeable | **Pièce standard** |
| C14 | Condensateur 1 µF | Samsung CL05A105KA5NQNC | C52923 | Négligeable | **Pièce standard** |
| R1, R4, R5, R6 | Résistance 10 kΩ | UNI-ROYAL 0402WGF1002TCE | C25744 | Aucun courant en veille | **Pièce standard** (garder 1 % pour R1) |
| R2 | Résistance 36,5 kΩ | UNI-ROYAL 0402WGF3652TCE | C25887 | Aucun courant en veille | **Pièce standard** (garder 1 %) |
| R3 | Résistance 100 kΩ | UNI-ROYAL 0402WGF1003TCE | C25741 | Aucun courant en veille | **Pièce standard** |
| R7 | Résistance 470 Ω (LED rouge) | UNI-ROYAL 0402WGF4700TCE | C25117 | Sert à calculer le courant de la LED | **Pièce standard** |
| R8, R9 | Résistance 220 Ω (LED verte et bleue) | UNI-ROYAL 0402WGF2200TCE | C25091 | Sert à calculer le courant de la LED | **Pièce standard** |
| R10 | Résistance 100 Ω (alimentation du micro) | UNI-ROYAL 0402WGF1000TCE | C25076 | Négligeable | **Pièce standard** |
| Z2, Z4 | Résistance 0 Ω (pont sur la ligne d'antenne) | UNI-ROYAL 0402WGF0000TCE | C17168 | Aucun | **Pièce standard** |
| C15, Z1, Z3, Z5 | Emplacements non montés | — | — | Aucun | — |

Les fiches des résistances ne sont pas nécessaires : leurs valeurs, données ci-dessus, suffisent au calcul.

À propos de la fuite des condensateurs : les fiches ne garantissent qu'une résistance d'isolement minimale, souvent du type « 50 Ω·F ». Pour C1 (47 µF) sous 4 V, cela autorise jusqu'à ~4 µA. Pour l'ensemble des condensateurs sur VBAT, le pire cas garanti approche 9 µA. En pratique, la fuite réelle est presque toujours bien plus faible (quelques dizaines de nA) ; seule une mesure sur la carte le confirmera.
