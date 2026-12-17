#ifndef FIRMWARE_COMMON_UART_H
#define FIRMWARE_COMMON_UART_H

void uart_putchar(char c);
char uart_getchar(void);
int uart_rx_available(void);
void uart_puts(const char *str);
void uart_put_hex(unsigned int value);

#endif
