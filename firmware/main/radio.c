#include "dial.h"
#include "esp_check.h"
#include "host/ble_hs.h"
#include "nimble/nimble_port.h"
#include "nimble/nimble_port_freertos.h"
#include "services/gap/ble_svc_gap.h"
#include "services/gatt/ble_svc_gatt.h"
#include <string.h>

#define DIAL_UUID(suffix)                                                                          \
    BLE_UUID128_INIT(suffix, 0x7c, 0x11, 0xfe, 0xd7, 0x3c, 0x3d, 0xa2, 0x2b, 0x4b, 0xf3, 0x45,     \
                     0x52, 0x91, 0x22, 0x6d)
static const ble_uuid128_t service = DIAL_UUID(0x10), cue = DIAL_UUID(0x11);
static uint8_t addr_type;

static int receive(uint16_t conn, uint16_t attr, struct ble_gatt_access_ctxt *ctx, void *arg) {
    uint8_t b[6];
    uint16_t size;
    if (OS_MBUF_PKTLEN(ctx->om) != sizeof b ||
        ble_hs_mbuf_to_flat(ctx->om, b, sizeof b, &size) != 0)
        return BLE_ATT_ERR_INVALID_ATTR_VALUE_LEN;
    if (b[0] != 1 || b[1] > ARRIVED || b[4] > b[5] || (b[1] != READY && b[4] == 0))
        return BLE_ATT_ERR_VALUE_NOT_ALLOWED;
    dial_publish((dial_frame_t){b[1], b[2] | (b[3] << 8), b[4], b[5]});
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
        if (!event->connect.status)
            dial_publish((dial_frame_t){.turn = READY});
        else
            advertise();
        break;
    case BLE_GAP_EVENT_DISCONNECT:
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
    ESP_ERROR_CHECK(ble_gap_adv_start(addr_type, NULL, BLE_HS_FOREVER, &settings, gap_event, NULL));
}
static void synced(void) {
    ESP_ERROR_CHECK(ble_hs_id_infer_auto(0, &addr_type));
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
    ble_hs_cfg.sync_cb = synced;
    nimble_port_freertos_init(host);
}
