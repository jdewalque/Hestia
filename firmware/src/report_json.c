#include <math.h>
#include <stdio.h>

#include "report_json.h"

/* Ajouts successifs : le premier échec (mémoire pleine) est retenu dans @p ok. */
static void add_num(cJSON *obj, const char *name, double value, bool *ok)
{
	if (*ok && (obj == NULL || cJSON_AddNumberToObject(obj, name, value) == NULL)) {
		*ok = false;
	}
}

static void add_str(cJSON *obj, const char *name, const char *value, bool *ok)
{
	if (*ok && (obj == NULL || cJSON_AddStringToObject(obj, name, value) == NULL)) {
		*ok = false;
	}
}

static void add_bool(cJSON *obj, const char *name, bool value, bool *ok)
{
	if (*ok && (obj == NULL || cJSON_AddBoolToObject(obj, name, value) == NULL)) {
		*ok = false;
	}
}

static cJSON *add_obj(cJSON *obj, const char *name, bool *ok)
{
	cJSON *child = *ok && obj != NULL ? cJSON_AddObjectToObject(obj, name) : NULL;

	if (child == NULL) {
		*ok = false;
	}
	return child;
}

static void add_time(cJSON *obj, const char *name, int32_t ms, bool *ok)
{
	if (ms != REPORT_NO_TIME) {
		add_num(obj, name, ms, ok);
	}
}

static void add_net(cJSON *data, const struct radio_report *r, bool *ok)
{
	const struct report_radio *radio = &r->radio;
	cJSON *net = add_obj(data, "net", ok);
	char buf[24];

	add_bool(net, "at_press", r->connected_at_start, ok);
	add_time(net, "wait_ms", r->network_ms, ok);
	if (r->lte_mode != NULL) {
		add_str(net, "mode", r->lte_mode, ok);
	}
	if (radio->eval_result != 0) {
		return;
	}
	if (radio->mcc > 0) {
		snprintf(buf, sizeof(buf), "%03d%0*d", radio->mcc,
			 radio->mnc_digits == 3 ? 3 : 2, radio->mnc);
		add_str(net, "plmn", buf, ok);
	}
	if (radio->band > 0) {
		add_num(net, "band", radio->band, ok);
	}
	add_num(net, "earfcn", radio->earfcn, ok);
	/* Identifiant de cellule en hexadécimal, comme dans AT%XMONITOR. */
	snprintf(buf, sizeof(buf), "%08X", (unsigned int)radio->cell_id);
	add_str(net, "cell_id", buf, ok);
	add_num(net, "pci", radio->pci, ok);
	add_str(net, "rrc", radio->rrc_connected ? "connected" : "idle", ok);
}

static void add_radio(cJSON *data, const struct report_radio *radio, bool *ok)
{
	cJSON *obj = add_obj(data, "radio", ok);

	if (radio->eval_result != 0) {
		/* Mesure impossible : le code dit pourquoi (pas de cellule…). */
		add_num(obj, "error", radio->eval_result, ok);
		return;
	}
	if (radio->rsrp_valid) {
		add_num(obj, "rsrp", radio->rsrp_dbm, ok);
	}
	if (radio->rsrq_valid) {
		add_num(obj, "rsrq", round((double)radio->rsrq_db * 2.0) / 2.0, ok);
	}
	if (radio->snr_valid) {
		add_num(obj, "snr", radio->snr_db, ok);
	}
	if (radio->ce_level >= 0) {
		add_num(obj, "ce_level", radio->ce_level, ok);
	}
	if (radio->energy >= 0) {
		add_num(obj, "energy", radio->energy, ok);
	}
	add_num(obj, "tx_power", radio->tx_power_dbm, ok);
	add_num(obj, "tx_rep", radio->tx_rep, ok);
	add_num(obj, "rx_rep", radio->rx_rep, ok);
	add_num(obj, "pathloss", radio->dl_pathloss_db, ok);
}

static void add_position(cJSON *data, const struct radio_report *r, bool *ok)
{
	cJSON *obj;

	if (r->position_ms == REPORT_NO_TIME) {
		return;
	}
	obj = add_obj(data, "position", ok);
	add_num(obj, "ms", r->position_ms, ok);
	add_str(obj, "source", r->position_source != NULL ? r->position_source : "none", ok);
	add_num(obj, "wifi_aps", r->wifi_aps, ok);
	add_num(obj, "cells", r->cells, ok);
	if (r->position_source != NULL) {
		add_num(obj, "accuracy", r->accuracy_m, ok);
		if (r->position_age_s > 0) {
			add_num(obj, "age", r->position_age_s, ok);
		}
	}
}

cJSON *report_json_build(const struct radio_report *r, int64_t now_ms, int64_t now_uptime_ms)
{
	cJSON *msg = cJSON_CreateObject();
	cJSON *data;
	bool ok = msg != NULL;

	add_str(msg, "appId", REPORT_APP_ID, &ok);
	add_str(msg, "messageType", "DATA", &ok);
	if (now_ms > 0) {
		add_num(msg, "ts", (double)now_ms, &ok);
	}

	data = add_obj(msg, "data", &ok);
	add_num(data, "seq", r->seq, &ok);
	add_str(data, "type", r->test ? "test" : "real", &ok);
	add_str(data, "result", r->error != NULL ? r->error : "ok", &ok);
	if (now_ms > 0) {
		/* Heure de l'appui, retrouvée à partir de l'heure actuelle. */
		add_num(data, "alert_ts", (double)(now_ms - (now_uptime_ms - r->start_uptime_ms)),
			&ok);
	}
	add_num(data, "uptime_s", (double)(r->start_uptime_ms / 1000), &ok);
	if (r->battery >= 0) {
		add_num(data, "battery", r->battery, &ok);
	}
	add_time(data, "total_ms", r->total_ms, &ok);

	add_net(data, r, &ok);
	add_radio(data, &r->radio, &ok);
	add_position(data, r, &ok);

	if (r->cloud_tried) {
		cJSON *cloud = add_obj(data, "cloud", &ok);

		add_bool(cloud, "ok", r->cloud_err == 0, &ok);
		if (r->cloud_err != 0) {
			add_num(cloud, "err", r->cloud_err, &ok);
		}
		add_time(cloud, "ms", r->cloud_ms, &ok);
		if (r->cloud_err == 0) {
			add_time(cloud, "at_ms", r->cloud_at_ms, &ok);
		}
	}

	if (r->sms_ms != REPORT_NO_TIME) {
		cJSON *sms = add_obj(data, "sms", &ok);

		add_num(sms, "contacts", r->sms_contacts, &ok);
		add_num(sms, "sent", r->sms_sent, &ok);
		add_num(sms, "ms", r->sms_ms, &ok);
	}

	if (!ok) {
		cJSON_Delete(msg);
		return NULL;
	}
	return msg;
}
