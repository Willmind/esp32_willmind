#pragma once
#include <stdbool.h>
#include <stdint.h>

typedef enum {
    READY,
    STRAIGHT,
    LEFT,
    RIGHT,
    ARRIVED,
    OFFLINE,
    STALE,
    RECORD,
    LOCATING,
    OFF_ROUTE,
    U_TURN
} maneuver_t;
typedef struct {
    maneuver_t turn;
    uint16_t meters;
    uint8_t step;
    uint8_t count;
    bool live;
} dial_frame_t;

void dial_publish(dial_frame_t frame);
void radio_start(void);
