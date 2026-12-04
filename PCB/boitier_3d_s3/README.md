# Trois bijoux pour la carte S3 : maquettes à imprimer en 3D

Ces maquettes servent à juger la taille et la forme en main. Elles visent la carte **S3** : nRF9151, nRF7000 et une puce Bluetooth Nordic, sans le module ESP32. Cette carte n'existe pas encore. Ses dimensions sont les estimations du dossier, et les positions du bouton, de la LED, du micro et des contacts de charge sont supposées.

| Bijou | Carte supposée | Corps | Encombrement total | Rendu |
|---|---|---|---|---|
| 1. Pendentif galet | ovale 26,5 × 34 mm | 33,5 × 41 × 10,5 mm | 33,5 × 49 mm avec la bélière | [rendu](apercus/rendu_pendentif.png), [plan](apercus/pendentif.png) |
| 2. Bracelet | rectangle 25 × 30 mm | 32 × 37 × 10,5 mm | 32 × 52 mm avec les anses | [rendu](apercus/rendu_bracelet.png), [plan](apercus/bracelet.png) |
| 3. Broche papillon | ovale 26,5 × 34 mm | 33,5 × 41 × 10,5 mm | 77 × 60 mm, ailes et antennes comprises | [rendu](apercus/rendu_papillon.png), [plan](apercus/papillon.png) |

À titre de comparaison, le galet actuel avec le module ESP32 mesure 35 × 45 × 12 mm.

## Fichiers

| Dossier | Contenu |
|---|---|
| `pendentif/`, `bracelet/`, `papillon/` | `*_coque_arriere.stl` (dos, paroi, appuis, logement d'antenne) et `*_face_avant.stl` (couvercle, déjà retourné pour l'impression) |
| `communs/bague_bouton.stl` | Bague à coller autour du trou du bouton, la même pour les trois bijoux |
| `communs/gabarit_*.stl` | Fausses cartes S3 (ovale, rectangle) et fausse batterie LP502025, pour un essai de montage à blanc |
| `apercus/` | Plans (`<bijou>.png` : intérieur vu de face, coupe, vues 3D) et rendus Blender (`rendu_<bijou>.png`) |
| `bijoux_s3.py` | Génère tous les STL et les plans. Toutes les cotes sont des paramètres en tête du script. |
| `rendu_blender_s3.py` | Rendus Blender à partir des STL |

Régénérer : `pip install manifold3d trimesh numpy matplotlib`, puis `python bijoux_s3.py`. Ensuite, pour les rendus : `/Applications/Blender.app/Contents/MacOS/Blender -b -P rendu_blender_s3.py`.

Le script vérifie à chaque génération que les pièces sont fermées, qu'aucune pièce n'en traverse une autre (coque, face avant, carte, batterie), que les appuis tombent sur la carte et hors de la batterie, et que la lèvre de l'emboîtement est assez épaisse.

## Empilement dans l'épaisseur (10,5 mm au lieu de 12)

| Couche | Épaisseur | Remarque |
|---|---|---|
| Dos | 1,0 mm | |
| Batterie et isolant | 5,2 mm | LP502025, épaisseur réelle à mesurer |
| Composants sous la carte | 1,3 mm | nRF9151 ~1,1 mm |
| Carte | 0,8 mm | |
| Composants sur la carte | 1,2 mm | Puces radio et LED, au lieu des 2,7 mm du module ESP32 |
| Face avant | 1,0 mm | |
| **Bague du bouton** | **+1,5 mm, localement** | Le bouton C&K KSC6 dépasse : son corps traverse la face avant |

**Le bouton est maintenant la pièce la plus haute.** Sans le module ESP32, le corps du KSC6 (2,5 mm) et son poussoir (3,4 mm) dépassent de la face avant. Ils passent dans un trou de 9,4 mm, entouré d'une bague de 1,5 mm qui protège aussi des appuis involontaires. Le bijou fait donc 10,5 mm partout, mais 12 mm à la bague. Un bouton plus bas, d'au plus 2,2 mm, supprimerait la bague.

## Antenne LTE

C'est le même principe que pour le galet (voir `../DESIGN.md` § 3 et `../boitier_3d/bijou_galet.html`) :

- **Élément rayonnant** : un ruban de cuivre adhésif ou un circuit souple de 3 à 4 mm de haut, collé dans un logement de 0,4 mm creusé dans la paroi intérieure, sous la carte. Il est placé à hauteur de la batterie pour le galet et le papillon (2,2 à 6,2 mm du dos). Pour le bracelet, il est un peu plus haut (3 à 7 mm), pour l'éloigner de la peau, car le poignet absorbe beaucoup à 800 MHz.
- **Départ** : en haut à droite, au droit de la pastille d'antenne de la carte. Sur les 3 premiers millimètres, le logement remonte jusqu'à la carte, pour plier le bout du ruban vers le contact ressort.
- **Longueur** : 80 mm dans le sens des aiguilles d'une montre. C'est un point de départ, à raccourcir à l'analyseur de réseau, bijou fermé et porté.

| Bijou | Tour intérieur | Ruban | Partie sans ruban |
|---|---|---|---|
| Pendentif, papillon | 105 mm | 80 mm | 25 mm, en haut à gauche |
| Bracelet | 118 mm | 80 mm | 38 mm, en haut à gauche |

**Antenne Wi-Fi / Bluetooth de la carte S3** : je conseille de la placer dans la partie sans ruban, en haut à gauche de la carte (étoile violette sur les plans). Sur le galet actuel, le ruban passait juste à côté de l'antenne du module ESP32 ; ce compromis disparaît.

**Aucun métal près du ruban :**

- **Pendentif** : la bélière est en plastique, à porter sur un cordon (pas de chaîne).
- **Bracelet** : les anses sont des barres fixes en plastique, pour un bracelet textile de 20 mm (type NATO ou velcro) qu'on passe dedans. Les barrettes à ressort métalliques des montres seraient à 3 mm du ruban.
- **Broche** : l'épingle métallique se colle au dos, dans une zone de 22 × 5 mm marquée derrière la batterie, à plus de 3 mm de la paroi. Prendre une épingle de 20 à 22 mm, pas plus longue.

## Choix faits sans la carte réelle

- **Contacts de charge au dos**, dans la marge sous la batterie, par deux contacts à ressort qui descendent de la carte. Sur la carte actuelle, ils sont sur la face avant et restent visibles. La carte S3 étant de toute façon à redessiner, autant les passer au dos.
- **Positions supposées** du bouton (au centre ou presque), de la LED (au-dessus), du micro et des appuis. Elles sont toutes dans le script (`OVAL_FRONT` et la définition de `bracelet`), à recaler sur le placement KiCad de la carte S3.
- **Batterie centrée.** Dans le galet et le papillon, ses coins passent à environ 0,7 mm de la paroi, donc du ruban. C'est le point le plus défavorable pour l'antenne. Dans le bracelet, il reste 4 mm.

## Impression

- PLA ou PETG, couches de 0,12 à 0,2 mm, **sans support**. Les coques s'impriment dos sur le plateau. Les faces avant et la bague sont déjà orientées, face visible contre le plateau.
- **Emboîtement** : il tient par frottement avec 0,15 mm de jeu (`FIT`). À ajuster selon l'imprimante.
- **Ailes du papillon** : 2,2 mm d'épaisseur. Imprimées en PLA, elles sont rigides. Les antennes du papillon (1,4 mm) sont fragiles.
- **Le papillon est grand** (77 × 60 mm), parce que les ailes doivent dépasser franchement d'un corps de 33,5 × 41 mm pour qu'on lise un papillon. Pour le réduire, modifier les points `UPPER` et `LOWER` dans le script.

## Non vérifié

Rien n'a été imprimé, simulé ni mesuré. Restent à confirmer : les dimensions de la carte S3 (des estimations à ±2 mm), les hauteurs de composants (bouton 3,4 mm, nRF9151 1,1 mm, puces radio ≤ 1 mm), l'épaisseur réelle de la batterie, et le rendement de l'antenne dans chaque bijou, surtout au poignet.
