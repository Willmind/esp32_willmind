#include "dial.h"
#include "esp_check.h"
#include "esp_log.h"
#include "host/ble_hs.h"
#include "nimble/nimble_port.h"
#include "nimble/nimble_port_freertos.h"
#include "nvs.h"
#include "services/gap/ble_svc_gap.h"
#include "services/gatt/ble_svc_gatt.h"
#include <string.h>

#define DIAL_UUID(suffix)                                                                          \
    BLE_UUID128_INIT(suffix, 0x7c, 0x11, 0xfe, 0xd7, 0x3c, 0x3d, 0xa2, 0x2b, 0x4b, 0xf3, 0x45,     \
                     0x52, 0x91, 0x22, 0x6d)
static const ble_uuid128_t service = DIAL_UUID(0x10), cue = DIAL_UUID(0x11);
static struct ble_npl_callout retry;
static bool connected;

// Give this GATT database its own persistent identity on a reflashed board.
static void set_identity(void) {
    nvs_handle_t storage;
    ESP_ERROR_CHECK(nvs_open("ride_dial", NVS_READWRITE, &storage));
    ble_addr_t address;
    size_t size = sizeof address.val;
    esp_err_t rc = nvs_get_blob(storage, "ble_address", address.val, &size);
    if (rc == ESP_ERR_NVS_NOT_FOUND) {
        ESP_ERROR_CHECK(ble_hs_id_gen_rnd(0, &address));
        ESP_ERROR_CHECK(nvs_set_blob(storage, "ble_address", address.val, sizeof address.val));
        ESP_ERROR_CHECK(nvs_commit(storage));
    } else {
        ESP_ERROR_CHECK(rc);
        ESP_ERROR_CHECK(size == sizeof address.val ? ESP_OK : ESP_ERR_INVALID_SIZE);
    }
    nvs_close(storage);
    ESP_ERROR_CHECK(ble_hs_id_set_rnd(address.val));
}

static int receive(uint16_t conn, uint16_t attr, struct ble_gatt_access_ctxt *ctx, void *arg) {
    uint8_t b[6];
    uint16_t size;
    if (OS_MBUF_PKTLEN(ctx->om) != sizeof b ||
        ble_hs_mbuf_to_flat(ctx->om, b, sizeof b, &size) != 0)
        return BLE_ATT_ERR_INVALID_ATTR_VALUE_LEN;
    bool live = b[0] == 2;
    bool valid_turn = b[1] <= ARRIVED || (live && b[1] >= RECORD && b[1] <= U_TURN);
    if ((!live && b[0] != 1) || !valid_turn || b[4] > b[5] || (!live && b[1] != READY && b[4] == 0))
        return BLE_ATT_ERR_VALUE_NOT_ALLOWED;
    dial_publish((dial_frame_t){
        .turn = b[1], .meters = b[2] | (b[3] << 8), .step = b[4], .count = b[5], .live = live});
    return 0;
}
static const struct ble_gatt_chr_def chars[] = {
    {.uuid = &cue.u, .access_cb = receive, .flags = BLE_GATT_CHR_F_WRITE}, {0}};
static const struct ble_gatt_svc_def services[] = {
    {.type = BLE_GATT_SVC_TYPE_PRIMARY, .uuid = &service.u, .characteristics = chars}, {0}};

static void advertise(void);
static int gap_event(struct ble_gap_event *event, void *arg) {
    switch (event->type) {
    case BLE_GAP_EVENT_CONNECT:
        if (!event->connect.status) {
            connected = true;
            dial_publish((dial_frame_t){.turn = READY});
        } else
            advertise();
        break;
    case BLE_GAP_EVENT_DISCONNECT:
        connected = false;
        ESP_LOGI("dial_ble", "disconnected reason=%d", event->disconnect.reason);
        dial_publish((dial_frame_t){.turn = OFFLINE});
        advertise();
        break;
    case BLE_GAP_EVENT_ADV_COMPLETE:
        advertise();
        break;
    }
    return 0;
}
static void advertise(void) {
    if (connected || ble_gap_adv_active())
        return;
    struct ble_hs_adv_fields fields = {.flags = BLE_HS_ADV_F_DISC_GEN | BLE_HS_ADV_F_BREDR_UNSUP,
                                       .uuids128 = (ble_uuid128_t *)&service,
                                       .num_uuids128 = 1,
                                       .uuids128_is_complete = 1};
    const char *name = ble_svc_gap_device_name();
    struct ble_hs_adv_fields scan = {
        .name = (uint8_t *)name, .name_len = strlen(name), .name_is_complete = 1};
    struct ble_gap_adv_params settings = {.conn_mode = BLE_GAP_CONN_MODE_UND,
                                          .disc_mode = BLE_GAP_DISC_MODE_GEN};
    ESP_ERROR_CHECK(ble_gap_adv_set_fields(&fields));
    ESP_ERROR_CHECK(ble_gap_adv_rsp_set_fields(&scan));
    int rc =
        ble_gap_adv_start(BLE_OWN_ADDR_RANDOM, NULL, BLE_HS_FOREVER, &settings, gap_event, NULL);
    if (rc != 0 && rc != BLE_HS_EALREADY) {
        ESP_LOGW("dial_ble", "advertising deferred rc=%d", rc);
        ble_npl_callout_reset(&retry, ble_npl_time_ms_to_ticks32(350));
    }
}
static void retry_advertising(struct ble_npl_event *event) { advertise(); }
static void synced(void) {
    connected = false;
    set_identity();
    advertise();
}
static void host(void *unused) {
    nimble_port_run();
    nimble_port_freertos_deinit();
}
void radio_start(void) {
    ESP_ERROR_CHECK(nimble_port_init());
    ble_svc_gap_init();
    ble_svc_gatt_init();
    ESP_ERROR_CHECK(ble_svc_gap_device_name_set("Willmind Dial"));
    ESP_ERROR_CHECK(ble_gatts_count_cfg(services));
    ESP_ERROR_CHECK(ble_gatts_add_svcs(services));
    ble_npl_callout_init(&retry, nimble_port_get_dflt_eventq(), retry_advertising, NULL);
    ble_hs_cfg.sync_cb = synced;
    nimble_port_freertos_init(host);
}
