# Modèle de consommation par architecture

`hestia_modele_autonomie.xlsx` estime l'autonomie du bijou (PCB nRF9151 +
ESP32-C6) selon l'architecture choisie : Bluetooth permanent ou à la demande,
fréquence des relevés Wi-Fi, GPS, SMS… Trois cas (optimiste, typique,
pessimiste) et un cas personnalisé, réglables dans l'onglet « Hypothèses ».

`modele_consommation.py` refait le même calcul indépendamment, pour vérifier
l'Excel : `python3 modele_consommation.py`.

Estimation faite le 30 novembre 2026, avant toute mesure au Power Profiler
Kit II. Le détail des hypothèses et des résultats est dans le rapport de
comparaison des architectures (hors du dépôt). Voir aussi
`docs/consommation.md`, qui décrit le Thingy:91 X.
