#include "uart.h"

int main(void)
{
    uart_puts("echo> ");
    for (;;) {
        char c = uart_getchar();
        if ((unsigned char)c == 0x03u)
            break;
        uart_putchar(c);
    }
    return 0;
}
