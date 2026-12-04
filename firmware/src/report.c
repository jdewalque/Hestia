#include <errno.h>
#include <math.h>
#include <stdlib.h>
#include <string.h>

#include <zephyr/kernel.h>
#include <zephyr/logging/log.h>

#include <cJSON.h>
#include <cJSON_os.h>
#include <date_time.h>
#include <modem/lte_lc.h>
#include <modem/modem_info.h>
#include <net/nrf_cloud_coap.h>

#include "battery.h"
#include "net.h"
#include "position.h"
#include "report.h"
#include "report_json.h"

LOG_MODULE_REGISTER(report, LOG_LEVEL_INF);

/* Rapports gardés en attendant le réseau. Au-delà, le plus ancien est perdu
 * (le numéro seq permet de le voir).
 */
#define PENDING_MAX 16
/* Nouvel essai d'envoi des rapports en attente. */
#define RETRY_PERIOD K_MINUTES(2)

/* Indice SNR du modem : 127 = inconnu. */
#define SNR_INVALID 127

static struct radio_report current;
static int64_t step_start;
static uint32_t next_seq = 1;

static struct radio_report pending[PENDING_MAX];
static int pending_first;
static int pending_count;

static int32_t since(int64_t start_ms)
{
	return (int32_t)(k_uptime_get() - start_ms);
}

void report_begin(bool test)
{
	if (!IS_ENABLED(CONFIG_HESTIA_RADIO_REPORT)) {
		return;
	}
	memset(&current, 0, sizeof(current));
	current.seq = next_seq++;
	current.test = test;
	current.start_uptime_ms = k_uptime_get();
	current.battery = battery_percent();
	current.connected_at_start = net_lte_state() == NET_LTE_CONNECTED;
	current.network_ms = REPORT_NO_TIME;
	current.position_ms = REPORT_NO_TIME;
	current.cloud_ms = REPORT_NO_TIME;
	current.cloud_at_ms = REPORT_NO_TIME;
	current.sms_ms = REPORT_NO_TIME;
	current.total_ms = REPORT_NO_TIME;
	/* Pas encore mesuré. */
	current.radio.eval_result = -EAGAIN;
	step_start = current.start_uptime_ms;
}

void report_network(bool connected)
{
	if (!IS_ENABLED(CONFIG_HESTIA_RADIO_REPORT)) {
		return;
	}
	if (connected) {
		current.network_ms = since(current.start_uptime_ms);
	}
	step_start = k_uptime_get();
}

void report_position(const struct text_position *position)
{
	struct position_stats stats;

	if (!IS_ENABLED(CONFIG_HESTIA_RADIO_REPORT)) {
		return;
	}
	current.position_ms = since(step_start);
	position_stats_get(&stats);
	current.position_source = position != NULL ? stats.source : NULL;
	current.wifi_aps = stats.wifi_aps;
	current.cells = stats.cells;
	if (position != NULL) {
		current.accuracy_m = (int)lroundf(position->accuracy);
		current.position_age_s = position->age_s;
	}
	step_start = k_uptime_get();
}

void report_cloud(int err)
{
	if (!IS_ENABLED(CONFIG_HESTIA_RADIO_REPORT)) {
		return;
	}
	current.cloud_tried = true;
	current.cloud_err = err;
	current.cloud_ms = since(step_start);
	current.cloud_at_ms = since(current.start_uptime_ms);
	step_start = k_uptime_get();
}

void report_sms_start(int contacts)
{
	if (!IS_ENABLED(CONFIG_HESTIA_RADIO_REPORT)) {
		return;
	}
	current.sms_contacts = contacts;
	step_start = k_uptime_get();
}

void report_sms_done(int sent)
{
	if (!IS_ENABLED(CONFIG_HESTIA_RADIO_REPORT)) {
		return;
	}
	current.sms_sent = sent;
	current.sms_ms = since(step_start);
}

void report_measure_radio(void)
{
	struct lte_lc_conn_eval_params params = {0};
	struct report_radio *radio = &current.radio;
	enum lte_lc_lte_mode mode;
	int err;

	if (!IS_ENABLED(CONFIG_HESTIA_RADIO_REPORT)) {
		return;
	}

	if (lte_lc_lte_mode_get(&mode) == 0) {
		current.lte_mode = mode == LTE_LC_LTE_MODE_LTEM ? "LTE-M" :
				   mode == LTE_LC_LTE_MODE_NBIOT ? "NB-IoT" : NULL;
	}

	err = lte_lc_conn_eval_params_get(&params);
	radio->eval_result = err;
	if (err != 0) {
		LOG_WRN("Mesure du signal impossible (%d)", err);
		return;
	}

	radio->rrc_connected = params.rrc_state == LTE_LC_RRC_MODE_CONNECTED;
	radio->rsrp_valid = params.rsrp != LTE_LC_CELL_RSRP_INVALID && params.rsrp != 0;
	radio->rsrp_dbm = RSRP_IDX_TO_DBM(params.rsrp);
	radio->rsrq_valid = params.rsrq != LTE_LC_CELL_RSRQ_INVALID && params.rsrq != 0;
	radio->rsrq_db = RSRQ_IDX_TO_DB(params.rsrq);
	/* Indice 1 : -24 dB <= SNR < -23 dB, on garde la borne basse comme pour le RSRP. */
	radio->snr_valid = params.snr != SNR_INVALID;
	radio->snr_db = params.snr - 25;
	radio->ce_level = params.ce_level <= LTE_LC_CE_LEVEL_3 ? (int)params.ce_level : -1;
	radio->energy = params.energy_estimate >= LTE_LC_ENERGY_CONSUMPTION_EXCESSIVE ?
				(int)params.energy_estimate : -1;
	radio->tx_power_dbm = params.tx_power;
	radio->tx_rep = params.tx_rep;
	radio->rx_rep = params.rx_rep;
	radio->dl_pathloss_db = params.dl_pathloss;
	radio->band = params.band;
	radio->earfcn = params.earfcn;
	radio->pci = params.phy_cid;
	radio->cell_id = params.cell_id;
	radio->mcc = params.mcc;
	radio->mnc = params.mnc;
	radio->mnc_digits = params.mnc >= 100 ? 3 : 2;

	LOG_INF("Signal : RSRP %d dBm, RSRQ %d.%d dB, SNR %d dB, CE %d, bande %d, %s",
		radio->rsrp_dbm, (int)radio->rsrq_db, abs((int)(radio->rsrq_db * 10)) % 10,
		radio->snr_db, radio->ce_level, radio->band,
		current.lte_mode != NULL ? current.lte_mode : "?");
}

void report_end(const char *error)
{
	if (!IS_ENABLED(CONFIG_HESTIA_RADIO_REPORT)) {
		return;
	}
	current.error = error;
	current.total_ms = since(current.start_uptime_ms);

	if (pending_count == PENDING_MAX) {
		LOG_WRN("File des rapports pleine : le plus ancien est perdu");
		pending_first = (pending_first + 1) % PENDING_MAX;
		pending_count--;
	}
	pending[(pending_first + pending_count) % PENDING_MAX] = current;
	pending_count++;
	LOG_INF("Rapport %u mis en file (%d en attente)", current.seq, pending_count);
}

/* Envoie un rapport. Retourne 0 si nRF Cloud l'a reçu. */
static int send_one(const struct radio_report *report)
{
	int64_t now_ms = 0;
	cJSON *msg;
	char *text;
	int err;

	(void)date_time_now(&now_ms);
	msg = report_json_build(report, now_ms, k_uptime_get());
	text = msg ? cJSON_PrintUnformatted(msg) : NULL;
	cJSON_Delete(msg);
	if (text == NULL) {
		return -ENOMEM;
	}

	err = nrf_cloud_coap_json_message_send(text, false, true);
	cJSON_FreeString(text);
	return err;
}

void report_flush(void)
{
	if (!IS_ENABLED(CONFIG_HESTIA_RADIO_REPORT) || pending_count == 0) {
		return;
	}
	if (net_lte_state() != NET_LTE_CONNECTED || net_cloud_ensure() != 0) {
		LOG_INF("%d rapport(s) en attente du réseau", pending_count);
		return;
	}

	while (pending_count > 0) {
		const struct radio_report *report = &pending[pending_first];
		int err = send_one(report);

		if (err == -ENOMEM) {
			LOG_ERR("Rapport %u : mémoire insuffisante, abandonné", report->seq);
		} else if (err) {
			LOG_WRN("Rapport %u : envoi à nRF Cloud impossible (%d)", report->seq, err);
			net_cloud_invalidate();
			return;
		} else {
			LOG_INF("Rapport %u reçu par nRF Cloud", report->seq);
		}
		pending_first = (pending_first + 1) % PENDING_MAX;
		pending_count--;
	}
}

k_timeout_t report_retry_timeout(void)
{
	return IS_ENABLED(CONFIG_HESTIA_RADIO_REPORT) && pending_count > 0 ? RETRY_PERIOD :
									     K_FOREVER;
}
