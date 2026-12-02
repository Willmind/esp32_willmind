#include "bsp/display.h"
#include "bsp/esp-bsp.h"
#include "dial.h"
#include "esp_log.h"
#include "freertos/FreeRTOS.h"
#include "freertos/queue.h"
#include "nvs_flash.h"
#include <assert.h>

LV_FONT_DECLARE(dial_han);

static QueueHandle_t updates;
static lv_obj_t *symbol, *number, *caption, *step_label, *target;
static const uint32_t phosphor = 0xc0ff70, amber = 0xffa853;
// Permanent points: LVGL retains the array passed to lv_line_set_points.
static const lv_point_precise_t paths[][6] = {
    {{8, 54}, {36, 26}, {63, 42}, {94, 11}, {94, 31}, {94, 11}},
    {{51, 75}, {51, 9}, {30, 30}, {51, 9}, {72, 30}, {51, 9}},
    {{79, 75}, {79, 32}, {23, 32}, {46, 9}, {23, 32}, {46, 55}},
    {{23, 75}, {23, 32}, {79, 32}, {56, 9}, {79, 32}, {56, 55}},
    {{14, 43}, {39, 65}, {88, 12}, {88, 12}, {88, 12}, {88, 12}},
    {{76, 72}, {76, 16}, {28, 16}, {28, 60}, {13, 45}, {28, 60}}};

static lv_obj_t *label(int y, const lv_font_t *font, uint32_t color) {
    lv_obj_t *obj = lv_label_create(lv_screen_active());
    lv_obj_set_style_text_font(obj, font, 0);
    lv_obj_set_style_text_color(obj, lv_color_hex(color), 0);
    lv_obj_align(obj, LV_ALIGN_CENTER, 0, y);
    return obj;
}
static lv_obj_t *ring(int diameter, uint32_t color) {
    lv_obj_t *obj = lv_obj_create(lv_screen_active());
    lv_obj_remove_style_all(obj);
    lv_obj_set_size(obj, diameter, diameter);
    lv_obj_set_style_radius(obj, LV_RADIUS_CIRCLE, 0);
    lv_obj_set_style_border_width(obj, 2, 0);
    lv_obj_set_style_border_color(obj, lv_color_hex(color), 0);
    lv_obj_center(obj);
    return obj;
}
static void layout(void) {
    lv_obj_set_style_bg_color(lv_screen_active(), lv_color_hex(0x08160f), 0);
    ring(444, 0x39563d);
    ring(414, 0x233e2e);
    target = lv_arc_create(lv_screen_active());
    lv_obj_remove_style_all(target);
    lv_obj_set_size(target, 432, 432);
    lv_obj_center(target);
    lv_arc_set_rotation(target, 135);
    lv_arc_set_bg_angles(target, 0, 270);
    lv_obj_set_style_arc_width(target, 5, LV_PART_INDICATOR);
    lv_obj_set_style_arc_color(target, lv_color_hex(amber), LV_PART_INDICATOR);
    lv_obj_remove_flag(target, LV_OBJ_FLAG_CLICKABLE);
    step_label = label(-140, &lv_font_montserrat_20, 0x9ec4a1);
    symbol = lv_line_create(lv_screen_active());
    lv_obj_set_size(symbol, 102, 84);
    lv_obj_align(symbol, LV_ALIGN_CENTER, 0, -58);
    lv_obj_set_style_line_width(symbol, 9, 0);
    lv_obj_set_style_line_rounded(symbol, true, 0);
    lv_obj_set_style_line_color(symbol, lv_color_hex(phosphor), 0);
    number = label(45, &lv_font_montserrat_48, 0xf4ffe9);
    caption = label(116, &dial_han, phosphor);
}
static void render(dial_frame_t f) {
    static const char *titles[] = {"READY",   "STRAIGHT", "TURN LEFT", "TURN RIGHT",
                                   "ARRIVED", "OFFLINE",  "PAUSED", "RECORD", "LOCATING", "OFF ROUTE", "U TURN"};
    static const char *headlines[] = {"准备出发", "", "",         "",         "已到达", "待机",
                                      "暂停",     "", "正在定位", "偏离路线", ""};
    static const char *prompts[] = {"点击开始演示", "继续直行",     "向左转",   "向右转",
                                    "路线完成",     "等待手机连接", "等待更新", "记录去程",
                                    "等待定位",     "请回路线",     "掉头"};
    _Static_assert(sizeof titles / sizeof *titles == U_TURN + 1, "Incomplete display states");
    bool moving = (f.turn >= STRAIGHT && f.turn <= RIGHT) || f.turn == RECORD || f.turn == U_TURN;
    lv_line_set_points(symbol, paths[f.turn == U_TURN ? 5 : (f.turn <= ARRIVED ? f.turn : 0)], 6);
    lv_obj_set_style_text_font(number, moving ? &lv_font_montserrat_48 : &dial_han, 0);
    if (moving)
        lv_label_set_text_fmt(number, "%u m", f.meters);
    else
        lv_label_set_text(number, headlines[f.turn]);
    lv_label_set_text(caption, prompts[f.turn]);
    if (f.live)
        lv_label_set_text(step_label, f.turn == RECORD ? "GPS   /   TRACK" : "GPS   /   WALK");
    else if (f.count)
        lv_label_set_text_fmt(step_label, "DEMO   %u / %u", f.step, f.count);
    else
        lv_label_set_text(step_label, "WILLMIND   /   DIAL");
    lv_arc_set_value(target, f.count ? 100 * f.step / f.count : 0);
    ESP_LOGI("dial", "display %s %s distance=%u step=%u/%u", f.live ? "GPS" : "DIAL",
             titles[f.turn], f.meters, f.step, f.count);
}
void dial_publish(dial_frame_t frame) { xQueueOverwrite(updates, &frame); }
void app_main(void) {
    ESP_ERROR_CHECK(nvs_flash_init());
    updates = xQueueCreate(1, sizeof(dial_frame_t));
    assert(updates);
    lv_display_t *display = bsp_display_start();
    ESP_ERROR_CHECK(display ? ESP_OK : ESP_FAIL);
    ESP_ERROR_CHECK(bsp_display_lock(1000));
    layout();
    render((dial_frame_t){.turn = OFFLINE});
    bsp_display_unlock();
    ESP_ERROR_CHECK(bsp_display_brightness_set(70));
    radio_start();
    dial_frame_t frame = {.turn = OFFLINE};
    for (;;) {
        bool moving = (frame.turn >= STRAIGHT && frame.turn <= RIGHT) || frame.turn == RECORD ||
                      frame.turn == U_TURN;
        if (!xQueueReceive(updates, &frame, moving ? pdMS_TO_TICKS(10000) : portMAX_DELAY))
            frame = (dial_frame_t){.turn = STALE, .live = frame.live};
        ESP_ERROR_CHECK(bsp_display_lock(1000));
        render(frame);
        bsp_display_unlock();
    }
}
