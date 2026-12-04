/*
 * Rapports de mesures pour les essais de terrain.
 *
 * Après chaque alerte (bouton ou essai depuis l'application), le bijou envoie
 * à nRF Cloud un second message, HESTIA_RADIO, qui décrit comment l'alerte
 * s'est passée : qualité du signal (AT%CONEVAL), attente du réseau, durée de
 * la localisation et de l'envoi, voie qui a marché. Si le rapport ne peut pas
 * partir (pas de réseau), il est gardé en mémoire et renvoyé plus tard.
 *
 * Désactivable avec CONFIG_HESTIA_RADIO_REPORT=n. Toutes ces fonctions sont
 * appelées depuis la tâche des alertes uniquement.
 */
#ifndef HESTIA_REPORT_H_
#define HESTIA_REPORT_H_

#include <stdbool.h>

#include <zephyr/kernel.h>

#include "text.h"

/* Commence le rapport d'une alerte, au moment de l'appui. */
void report_begin(bool test);

/* Fin de l'attente du réseau mobile. */
void report_network(bool connected);

/* Fin de la localisation. @p position vaut NULL si elle a échoué. */
void report_position(const struct text_position *position);

/* Fin de l'envoi à nRF Cloud, @p err valant 0 s'il a réussi. */
void report_cloud(int err);

/* Juste avant les SMS. */
void report_sms_start(int contacts);
void report_sms_done(int sent);

/* Mesure le signal de la cellule (AT%CONEVAL) et le type de réseau. */
void report_measure_radio(void);

/*
 * Termine le rapport (@p error : NULL si l'alerte est partie) et le met dans
 * la file d'envoi.
 */
void report_end(const char *error);

/* Envoie à nRF Cloud les rapports en attente, si le réseau le permet. */
void report_flush(void);

/* Délai avant de réessayer d'envoyer les rapports en attente (K_FOREVER s'il n'y en a pas). */
k_timeout_t report_retry_timeout(void);

#endif /* HESTIA_REPORT_H_ */
