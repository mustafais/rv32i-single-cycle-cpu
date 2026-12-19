#include "gpio.h"
#include "mmio.h"

#define LED_ADDR     0x10000000u
#define SWITCH_ADDR  0x10000004u

void led_write(unsigned int value)
{
    MMIO32(LED_ADDR) = value;
}

unsigned int switch_read(void)
{
    return MMIO32(SWITCH_ADDR);
}
