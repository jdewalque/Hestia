# Essais de signal en situation réelle

`hestia_tests_signal.xlsx` suit les essais d'alerte faits dans la vie de tous
les jours (rue, tram, métro, cinéma, logement…) :

- **Tests** : un essai par ligne (lieu, catégorie, situation, réseau, signal,
  réussite, délais) ;
- **Statistiques** : taux de succès, délais et signal par famille de lieu,
  catégorie, lieu, environnement, mouvement, port du bijou et réseau, tout en
  formules ;
- **Graphiques** et **Référence** (listes des menus déroulants, seuils de
  qualité du signal).

Avec le firmware qui envoie un rapport `HESTIA_RADIO` après chaque alerte
(voir « Rapport de mesures » dans `firmware/README.md`), les mesures de
signal se recopient depuis l'historique des messages de nRF Cloud.

Les positions GPS des essais ne sont pas publiées ici.

Scripts : `construire_classeur.py` recrée le classeur vide,
`ajouter_tests.py` ajoute des essais décrits en JSON.
