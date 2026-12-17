#include "mmio.h"
#include "uart.h"

#define UART_TX_ADDR       0x10000008u
#define UART_RX_ADDR       0x1000000Cu
#define UART_STATUS_ADDR   0x10000010u
#define UART_TX_BUSY       (1u << 0)
#define UART_RX_AVAILABLE  (1u << 1)

static const char hex_digits[] = "0123456789ABCDEF";

void uart_putchar(char c)
{
    while (MMIO32(UART_STATUS_ADDR) & UART_TX_BUSY) {
    }
    MMIO32(UART_TX_ADDR) = (unsigned char)c;
}

char uart_getchar(void)
{
    while (!uart_rx_available()) {
    }
    return (char)(MMIO32(UART_RX_ADDR) & 0xffu);
}

int uart_rx_available(void)
{
    return (MMIO32(UART_STATUS_ADDR) & UART_RX_AVAILABLE) != 0;
}

void uart_puts(const char *str)
{
    while (*str != '\0') {
        uart_putchar(*str++);
    }
}

void uart_put_hex(unsigned int value)
{
    unsigned int shift;

    uart_puts("0x");
    for (shift = 28; ; shift -= 4) {
        uart_putchar(hex_digits[(value >> shift) & 0xfu]);
        if (shift == 0)
            break;
    }
}
