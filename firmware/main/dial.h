#pragma once
#include <stdint.h>

typedef enum { READY, STRAIGHT, LEFT, RIGHT, ARRIVED, OFFLINE, STALE } maneuver_t;
typedef struct {
    maneuver_t turn;
    uint16_t meters;
    uint8_t step;
    uint8_t count;
} dial_frame_t;

void dial_publish(dial_frame_t frame);
void radio_start(void);
