#include "uart.h"

static const char message[] = "Hello World!\r\n";

int main(void)
{
    uart_puts(message);

    // Ctrl+C is ASCII ETX.  Keep the CPU available for a host-side stop
    // command after the greeting has been transmitted.
    for (;;) {
        if (uart_rx_available() && (unsigned char)uart_getchar() == 0x03u)
            break;
    }

    return 0;
}
