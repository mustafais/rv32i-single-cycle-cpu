#include "gpio.h"
#include "uart.h"

int main(void)
{
    uart_puts("rv32i shell\r\n> ");
    for (;;) {
        char c = uart_getchar();
        if ((unsigned char)c == 0x03u)
            return 0;
        if (c == 'l') {
            uart_puts("leds: ");
            uart_put_hex(switch_read());
            uart_puts("\r\n> ");
        } else {
            led_write((unsigned char)c);
            uart_putchar(c);
        }
    }
}
