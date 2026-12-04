/*
 * Rapport de mesures envoyé à nRF Cloud après chaque alerte, pour les essais
 * de terrain : qualité du signal, durée de chaque étape, voie qui a marché.
 */
#ifndef HESTIA_REPORT_JSON_H_
#define HESTIA_REPORT_JSON_H_

#include <stdbool.h>
#include <stdint.h>

#include <cJSON.h>

/* Identifiant des rapports dans nRF Cloud (distinct des alertes : le serveur
 * d'alertes ne traite que HESTIA_ALERT et ignore ces messages).
 */
#define REPORT_APP_ID "HESTIA_RADIO"

/* Durée inconnue : l'étape n'a pas eu lieu. */
#define REPORT_NO_TIME (-1)

/* Mesures de la cellule faites par le modem (AT%CONEVAL), déjà converties. */
struct report_radio {
	/* 0 si les mesures sont valides, sinon le code du modem : 1 aucune
	 * cellule, 3 cellules interdites, 6 pas inscrit sur le réseau…
	 * Négatif si la commande elle-même a échoué.
	 */
	int eval_result;
	bool rrc_connected;
	/* Valeurs absentes du rapport si elles sont inconnues. */
	bool rsrp_valid, rsrq_valid, snr_valid;
	int rsrp_dbm;
	float rsrq_db;
	int snr_db;
	int ce_level;      /* 0 à 3 ; négatif si inconnu */
	int energy;        /* 5 (mauvais) à 9 (excellent) ; négatif si inconnu */
	int tx_power_dbm;
	int tx_rep;
	int rx_rep;
	int dl_pathloss_db;
	int band;          /* 0 si inconnue */
	int earfcn;
	int pci;
	uint32_t cell_id;
	int mcc, mnc;
	int mnc_digits;    /* 2 ou 3, pour écrire le PLMN (22210, 310410…) */
};

struct radio_report {
	/* Numéro du rapport depuis l'allumage, pour repérer un rapport perdu. */
	uint32_t seq;
	bool test;
	/* Heure de l'appui, en millisecondes depuis l'allumage. */
	int64_t start_uptime_ms;
	/* NULL si l'alerte est partie, sinon son code d'erreur (no_network…). */
	const char *error;
	int battery;                 /* négatif si inconnu */

	bool connected_at_start;     /* déjà inscrit sur le réseau à l'appui */
	int32_t network_ms;          /* attente du réseau ; REPORT_NO_TIME si jamais trouvé */
	const char *lte_mode;        /* "LTE-M", "NB-IoT" ; NULL si inconnu */
	struct report_radio radio;

	int32_t position_ms;         /* durée de la localisation ; REPORT_NO_TIME si pas tentée */
	const char *position_source; /* "wifi", "wifi_memoire"… ; NULL si pas de position */
	int wifi_aps;                /* bornes Wi-Fi vues pendant l'alerte */
	int cells;                   /* antennes vues pendant l'alerte (actuelle comprise) */
	int accuracy_m;
	uint32_t position_age_s;

	bool cloud_tried;
	int cloud_err;               /* 0 : nRF Cloud a accusé réception */
	int32_t cloud_ms;            /* durée de l'envoi à nRF Cloud */
	int32_t cloud_at_ms;         /* de l'appui à l'accusé de réception de nRF Cloud */

	int sms_contacts;
	int sms_sent;
	int32_t sms_ms;              /* REPORT_NO_TIME si pas tenté */

	int32_t total_ms;            /* de l'appui à la fin de l'alerte */
};

/*
 * Construit le message nRF Cloud :
 *
 *   {"appId":"HESTIA_RADIO","messageType":"DATA","ts":…,
 *    "data":{"seq":3,"type":"real","result":"ok","alert_ts":…,"uptime_s":…,
 *            "battery":82,"total_ms":…,
 *            "net":{"at_press":true,"wait_ms":…,"mode":"LTE-M","plmn":"22210",
 *                   "band":20,"earfcn":6300,"cell_id":"0A1B2C3","pci":123,"rrc":"idle"},
 *            "radio":{"rsrp":-97,"rsrq":-12.5,"snr":6,"ce_level":0,"energy":7,
 *                     "tx_power":10,"tx_rep":1,"rx_rep":1,"pathloss":110},
 *            "position":{"ms":…,"source":"wifi","wifi_aps":7,"cells":3,"accuracy":21},
 *            "cloud":{"ok":true,"ms":…,"at_ms":…},
 *            "sms":{"contacts":2,"sent":0,"ms":…}}}
 *
 * @p now_ms est l'heure actuelle (millisecondes depuis 1970, 0 si inconnue) et
 * @p now_uptime_ms le temps depuis l'allumage au même moment : ils servent à
 * dater l'appui (alert_ts), même si l'heure n'était pas encore connue à ce
 * moment-là. Les champs inconnus sont absents.
 *
 * Retourne NULL s'il n'y a plus de mémoire. L'appelant libère l'objet.
 */
cJSON *report_json_build(const struct radio_report *report, int64_t now_ms,
			 int64_t now_uptime_ms);

#endif /* HESTIA_REPORT_JSON_H_ */
