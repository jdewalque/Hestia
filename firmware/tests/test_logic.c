/*
 * Tests sur PC de la logique indépendante du matériel : lecture des réglages
 * reçus de l'application, rédaction des SMS et des messages nRF Cloud. Voir run.sh.
 */
#include <assert.h>
#include <stdint.h>
#include <stdio.h>
#include <string.h>

#include "alert_json.h"
#include "config.h"
#include "report_json.h"
#include "text.h"

static void check_str(const char *what, const char *got, const char *expected)
{
	if (strcmp(got, expected) != 0) {
		fprintf(stderr, "ÉCHEC %s\n  obtenu  : [%s]\n  attendu : [%s]\n", what, got, expected);
		assert(0);
	}
}

static int parse(const char *json, struct hestia_config *cfg)
{
	cJSON *obj = cJSON_Parse(json);
	int err = config_from_json(obj, cfg);

	cJSON_Delete(obj);
	return err;
}

static void test_config_roundtrip(void)
{
	/* Exactement ce que l'application envoie (voir docs/protocole-ble.md). */
	const char *json = "{\"name\":\"Marie Dupont\","
			   "\"message\":\"Marie a besoin d'aide.\","
			   "\"contacts\":[{\"name\":\"Paul \\\"Popol\\\" Martin\","
			   "\"phone\":\"+32470123456\"},"
			   "{\"name\":\"Zoé\",\"phone\":\"+33612345678\"}]}";
	struct hestia_config cfg;
	cJSON *back;
	char *text;

	assert(parse(json, &cfg) == 0);
	check_str("nom", cfg.name, "Marie Dupont");
	assert(cfg.contact_count == 2);
	check_str("contact 1", cfg.contacts[0].name, "Paul \"Popol\" Martin");
	check_str("téléphone 1", cfg.contacts[0].phone, "+32470123456");
	check_str("contact 2", cfg.contacts[1].name, "Zoé");

	back = config_to_json(&cfg);
	text = cJSON_PrintUnformatted(back);
	check_str("aller-retour", text, json);
	cJSON_free(text);
	cJSON_Delete(back);
}

static void test_config_rejects(void)
{
	struct hestia_config cfg;

	assert(parse("[]", &cfg) != 0);
	assert(parse("{\"name\":12}", &cfg) != 0);
	assert(parse("{\"contacts\":[{\"name\":\"A\",\"phone\":\"12345\"}]}", &cfg) != 0);
	assert(parse("{\"contacts\":[{\"name\":\"A\",\"phone\":\"+32 470 12 34 56\"}]}", &cfg) != 0);
	assert(parse("{\"contacts\":[{\"name\":\"A\"}]}", &cfg) != 0);
	/* Numéro national : refusé, un SMS ne partirait pas. */
	assert(parse("{\"contacts\":[{\"name\":\"A\",\"phone\":\"0470123456\"}]}", &cfg) != 0);
	assert(parse("{\"contacts\":[{\"phone\":\"+32470123456\"},{\"phone\":\"+32470123456\"},"
		     "{\"phone\":\"+32470123456\"},{\"phone\":\"+32470123456\"},"
		     "{\"phone\":\"+32470123456\"},{\"phone\":\"+32470123456\"}]}", &cfg) != 0);
	/* Réglages vides : acceptés (bijou remis à zéro). */
	assert(parse("{}", &cfg) == 0 && cfg.contact_count == 0 && cfg.key[0] == '\0');
}

static void test_config_key(void)
{
	/* Clé de 22 caractères, comme celles que tire l'application. */
	const char *json = "{\"name\":\"Marie\",\"message\":\"Aidez-moi\",\"contacts\":[],"
			   "\"key\":\"Ab3_-xYz0123456789KLMN\"}";
	struct hestia_config cfg;
	cJSON *back;
	char *text;

	assert(parse(json, &cfg) == 0);
	check_str("clé", cfg.key, "Ab3_-xYz0123456789KLMN");
	back = config_to_json(&cfg);
	text = cJSON_PrintUnformatted(back);
	check_str("aller-retour avec clé", text, json);
	cJSON_free(text);
	cJSON_Delete(back);

	/* Clé vide : acceptée, le bijou n'a simplement pas de cercle. */
	assert(parse("{\"key\":\"\"}", &cfg) == 0 && cfg.key[0] == '\0');
	/* 32 caractères au plus, 16 au moins, sans caractère spécial. */
	assert(parse("{\"key\":\"0123456789abcdef0123456789abcdef\"}", &cfg) == 0);
	assert(parse("{\"key\":\"0123456789abcdef0123456789abcdefX\"}", &cfg) != 0);
	assert(parse("{\"key\":\"0123456789abcde\"}", &cfg) != 0);
	assert(parse("{\"key\":\"0123456789abcdef/\"}", &cfg) != 0);
	assert(parse("{\"key\":\"0123456789abcdé01\"}", &cfg) != 0);
	assert(parse("{\"key\":12}", &cfg) != 0);
}

static void test_utf8_truncation(void)
{
	char small[6];

	/* « é » occupe deux octets : il ne doit pas être coupé en deux. */
	text_copy_utf8(small, sizeof(small), "abcdé");
	check_str("troncature", small, "abcd");
	text_copy_utf8(small, sizeof(small), "abé");
	check_str("sans troncature", small, "abé");
}

static void test_latin9(void)
{
	char out[64];

	text_utf8_to_latin9(out, sizeof(out), "Zoé à l’hôpital… 5 € “ok” 🙂");
	check_str("latin9", out, "Zo\xE9 \xE0 l'h\xF4pital... 5 \xA4 \"ok\" ?");

	/* Séquence UTF-8 invalide : remplacée, sans débordement. */
	text_utf8_to_latin9(out, sizeof(out), "a\xC3");
	check_str("invalide", out, "a?");

	text_utf8_to_latin9(out, 4, "abcdef");
	check_str("limite", out, "abc");
}

static void test_sms(void)
{
	struct hestia_config cfg = {.name = "Marie", .message = "Marie a besoin d'aide."};
	struct text_position brussels = {50.846734, 4.352468, 34.6f, 0};
	struct text_position south_west = {-33.86882, -0.5, 2400.0f, 0};
	char sms[TEXT_SMS_LEN];

	text_alert_sms(sms, sizeof(sms), &cfg, &brussels, false);
	check_str("alerte", sms,
		  "Marie a besoin d'aide.\n"
		  "Position (à environ 35 m près) : https://maps.google.com/?q=50.84673,4.35247");

	text_alert_sms(sms, sizeof(sms), &cfg, &south_west, true);
	check_str("test", sms,
		  "[TEST - pas d'urgence] Marie a besoin d'aide.\n"
		  "Position (à environ 2 km près) : https://maps.google.com/?q=-33.86882,-0.50000");

	/* Position tirée du dernier relevé mis en mémoire. */
	brussels.age_s = 7 * 60 + 59;
	text_alert_sms(sms, sizeof(sms), &cfg, &brussels, false);
	check_str("position ancienne", sms,
		  "Marie a besoin d'aide.\n"
		  "Dernière position connue, il y a 7 min (à environ 35 m près) : "
		  "https://maps.google.com/?q=50.84673,4.35247");
	brussels.age_s = 30;
	text_alert_sms(sms, sizeof(sms), &cfg, &brussels, false);
	assert(strstr(sms, "il y a moins d'une minute (") != NULL);
	brussels.age_s = 65 * 60;
	text_alert_sms(sms, sizeof(sms), &cfg, &brussels, false);
	assert(strstr(sms, "il y a 1 h 05 (") != NULL);
	brussels.age_s = 3 * 24 * 3600 + 10;
	text_alert_sms(sms, sizeof(sms), &cfg, &brussels, false);
	assert(strstr(sms, "il y a 3 j (") != NULL);
	brussels.age_s = 0;

	text_alert_sms(sms, sizeof(sms), &cfg, NULL, false);
	check_str("sans position", sms,
		  "Marie a besoin d'aide.\nPosition inconnue pour le moment.");

	cfg.message[0] = '\0';
	text_alert_sms(sms, sizeof(sms), &cfg, NULL, false);
	check_str("message par défaut", sms,
		  "Marie a appuyé sur son bouton d'urgence et a besoin d'aide.\n"
		  "Position inconnue pour le moment.");

	/* Le message le plus long possible tient dans le tampon avec la position,
	 * même ancienne de plusieurs jours.
	 */
	memset(cfg.message, 'x', sizeof(cfg.message) - 1);
	cfg.message[sizeof(cfg.message) - 1] = '\0';
	text_alert_sms(sms, sizeof(sms), &cfg, &brussels, true);
	assert(strstr(sms, "q=50.84673,4.35247") != NULL);
	brussels.age_s = 999 * 24 * 3600;
	text_alert_sms(sms, sizeof(sms), &cfg, &brussels, true);
	assert(strstr(sms, "q=50.84673,4.35247") != NULL);
}

static void check_cloud(const char *what, cJSON *msg, const char *expected)
{
	char *text = cJSON_PrintUnformatted(msg);

	check_str(what, text, expected);
	cJSON_free(text);
	cJSON_Delete(msg);
}

static void test_cloud_message(void)
{
	struct hestia_config cfg = {
		.name = "Marie",
		.message = "Marie a besoin d'aide.",
		.contact_count = 2,
		.contacts = {{.name = "Paul", .phone = "+32470123456"},
			     {.name = "Zoé", .phone = "+33612345678"}},
	};
	struct text_position brussels = {50.846734, 4.352468, 20.6f, 0};
	struct hestia_config longest;
	cJSON *msg;
	char *text;

	check_cloud("alerte réelle",
		    alert_json_build(ALERT_KIND_REAL, &cfg, &brussels, 82, 1700000000000),
		    "{\"appId\":\"HESTIA_ALERT\",\"messageType\":\"DATA\",\"ts\":1700000000000,"
		    "\"data\":{\"type\":\"real\",\"name\":\"Marie\","
		    "\"message\":\"Marie a besoin d'aide.\",\"battery\":82,"
		    "\"contacts\":[\"+32470123456\",\"+33612345678\"],"
		    "\"position\":{\"lat\":50.84673,\"lon\":4.35247,\"accuracy\":21}}}");

	/* Position tirée du dernier relevé mis en mémoire : son âge s'ajoute. */
	brussels.age_s = 420;
	check_cloud("position ancienne",
		    alert_json_build(ALERT_KIND_REAL, &cfg, &brussels, 82, 1700000000000),
		    "{\"appId\":\"HESTIA_ALERT\",\"messageType\":\"DATA\",\"ts\":1700000000000,"
		    "\"data\":{\"type\":\"real\",\"name\":\"Marie\","
		    "\"message\":\"Marie a besoin d'aide.\",\"battery\":82,"
		    "\"contacts\":[\"+32470123456\",\"+33612345678\"],"
		    "\"position\":{\"lat\":50.84673,\"lon\":4.35247,\"accuracy\":21,"
		    "\"age\":420}}}");

	/* Sans position, sans batterie et sans heure : les champs sont absents. */
	check_cloud("test sans position", alert_json_build(ALERT_KIND_TEST, &cfg, NULL, -1, 0),
		    "{\"appId\":\"HESTIA_ALERT\",\"messageType\":\"DATA\","
		    "\"data\":{\"type\":\"test\",\"name\":\"Marie\","
		    "\"message\":\"Marie a besoin d'aide.\","
		    "\"contacts\":[\"+32470123456\",\"+33612345678\"]}}");

	/* Avec une clé de cercle : elle suit les contacts. */
	strcpy(cfg.key, "Ab3_-xYz0123456789KLMN");
	check_cloud("avec clé", alert_json_build(ALERT_KIND_TEST, &cfg, NULL, -1, 0),
		    "{\"appId\":\"HESTIA_ALERT\",\"messageType\":\"DATA\","
		    "\"data\":{\"type\":\"test\",\"name\":\"Marie\","
		    "\"message\":\"Marie a besoin d'aide.\","
		    "\"contacts\":[\"+32470123456\",\"+33612345678\"],"
		    "\"key\":\"Ab3_-xYz0123456789KLMN\"}}");

	/* Le message le plus gros possible doit tenir dans un seul paquet CoAP
	 * (CONFIG_COAP_CLIENT_BLOCK_SIZE=1024).
	 */
	memset(&longest, 0, sizeof(longest));
	memset(longest.name, 'n', sizeof(longest.name) - 1);
	memset(longest.message, 'm', sizeof(longest.message) - 1);
	memset(longest.key, 'k', sizeof(longest.key) - 1);
	longest.contact_count = CFG_MAX_CONTACTS;
	for (int i = 0; i < CFG_MAX_CONTACTS; i++) {
		strcpy(longest.contacts[i].phone, "+123456789012345");
	}
	brussels.age_s = UINT32_MAX;
	msg = alert_json_build(ALERT_KIND_REAL, &longest, &brussels, 100, 1700000000000);
	text = cJSON_PrintUnformatted(msg);
	assert(strlen(text) < 1024);
	cJSON_free(text);
	cJSON_Delete(msg);
}

static struct radio_report full_report(void)
{
	struct radio_report r = {
		.seq = 3,
		.start_uptime_ms = 3600000,
		.battery = 82,
		.connected_at_start = true,
		.network_ms = 0,
		.lte_mode = "LTE-M",
		.radio = {.eval_result = 0, .rrc_connected = false,
			  .rsrp_valid = true, .rsrq_valid = true, .snr_valid = true,
			  .rsrp_dbm = -97, .rsrq_db = -12.5f, .snr_db = 6, .ce_level = 0,
			  .energy = 7, .tx_power_dbm = 10, .tx_rep = 1, .rx_rep = 1,
			  .dl_pathloss_db = 110, .band = 20, .earfcn = 6300, .pci = 123,
			  .cell_id = 0x0A1B2C3, .mcc = 222, .mnc = 10, .mnc_digits = 2},
		.position_ms = 8200,
		.position_source = "wifi",
		.wifi_aps = 7,
		.cells = 3,
		.accuracy_m = 21,
		.cloud_tried = true,
		.cloud_ms = 900,
		.cloud_at_ms = 9100,
		.sms_contacts = 2,
		.sms_sent = 0,
		.sms_ms = 31000,
		.total_ms = 40500,
	};
	return r;
}

static void test_report(void)
{
	struct radio_report r = full_report();
	cJSON *msg;
	char *text;

	/* Appui une heure après l'allumage, rapport envoyé 50 s plus tard. */
	check_cloud("rapport complet", report_json_build(&r, 1700000050000, 3650000),
		    "{\"appId\":\"HESTIA_RADIO\",\"messageType\":\"DATA\",\"ts\":1700000050000,"
		    "\"data\":{\"seq\":3,\"type\":\"real\",\"result\":\"ok\","
		    "\"alert_ts\":1700000000000,\"uptime_s\":3600,\"battery\":82,\"total_ms\":40500,"
		    "\"net\":{\"at_press\":true,\"wait_ms\":0,\"mode\":\"LTE-M\",\"plmn\":\"22210\","
		    "\"band\":20,\"earfcn\":6300,\"cell_id\":\"00A1B2C3\",\"pci\":123,\"rrc\":\"idle\"},"
		    "\"radio\":{\"rsrp\":-97,\"rsrq\":-12.5,\"snr\":6,\"ce_level\":0,\"energy\":7,"
		    "\"tx_power\":10,\"tx_rep\":1,\"rx_rep\":1,\"pathloss\":110},"
		    "\"position\":{\"ms\":8200,\"source\":\"wifi\",\"wifi_aps\":7,\"cells\":3,"
		    "\"accuracy\":21},"
		    "\"cloud\":{\"ok\":true,\"ms\":900,\"at_ms\":9100},"
		    "\"sms\":{\"contacts\":2,\"sent\":0,\"ms\":31000}}}");

	/* Pas de réseau après 2 min, heure inconnue : seules les étapes faites
	 * apparaissent, et la raison de l'échec de la mesure.
	 */
	r = (struct radio_report){
		.seq = 4, .test = true, .start_uptime_ms = 120500, .error = "no_network",
		.battery = -1, .network_ms = REPORT_NO_TIME, .radio = {.eval_result = 1},
		.position_ms = REPORT_NO_TIME, .cloud_ms = REPORT_NO_TIME,
		.cloud_at_ms = REPORT_NO_TIME, .sms_ms = REPORT_NO_TIME, .total_ms = 120000,
	};
	check_cloud("rapport sans réseau", report_json_build(&r, 0, 240500),
		    "{\"appId\":\"HESTIA_RADIO\",\"messageType\":\"DATA\","
		    "\"data\":{\"seq\":4,\"type\":\"test\",\"result\":\"no_network\","
		    "\"uptime_s\":120,\"total_ms\":120000,\"net\":{\"at_press\":false},"
		    "\"radio\":{\"error\":1}}}");

	/* Envoi à nRF Cloud raté, position par les antennes, signal partiel. */
	r = full_report();
	r.cloud_err = -116;
	r.position_source = "antennes";
	r.position_age_s = 0;
	r.radio.snr_valid = false;
	r.radio.ce_level = -1;
	msg = report_json_build(&r, 1700000050000, 3650000);
	text = cJSON_PrintUnformatted(msg);
	assert(strstr(text, "\"cloud\":{\"ok\":false,\"err\":-116,\"ms\":900}") != NULL);
	assert(strstr(text, "\"source\":\"antennes\"") != NULL);
	assert(strstr(text, "\"snr\"") == NULL && strstr(text, "\"ce_level\"") == NULL);
	cJSON_free(text);
	cJSON_Delete(msg);

	/* Le plus gros rapport possible tient dans un paquet CoAP de 1024 octets. */
	r = full_report();
	r.seq = UINT32_MAX;
	r.start_uptime_ms = INT64_C(4000000000000);
	r.error = "send_failed";
	r.cloud_err = -2147483647;
	r.position_source = "wifi_memoire";
	r.position_age_s = UINT32_MAX;
	r.lte_mode = "NB-IoT";
	r.radio.mcc = 999;
	r.radio.mnc = 999;
	r.radio.mnc_digits = 3;
	r.radio.cell_id = UINT32_MAX;
	r.radio.rsrq_db = -34.5f;
	r.radio.earfcn = 262143;
	r.network_ms = r.position_ms = r.cloud_ms = r.cloud_at_ms = r.sms_ms = r.total_ms =
		INT32_MAX;
	msg = report_json_build(&r, 1999999999999, INT64_C(4000000000000));
	text = cJSON_PrintUnformatted(msg);
	assert(strlen(text) < 1024);
	cJSON_free(text);
	cJSON_Delete(msg);
}

int main(void)
{
	test_cloud_message();
	test_report();
	test_config_roundtrip();
	test_config_rejects();
	test_config_key();
	test_utf8_truncation();
	test_latin9();
	test_sms();
	printf("Tous les tests passent.\n");
	return 0;
}
