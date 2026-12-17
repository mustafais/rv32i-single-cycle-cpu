#include "gpio.h"
#include "uart.h"

static volatile unsigned int global_value;

static __attribute__((noinline)) int nested_leaf(int value)
{
    return value * 3 + 1;
}

static __attribute__((noinline)) int nested_middle(int value)
{
    return nested_leaf(value - 2) + 5;
}

static __attribute__((noinline)) int nested_calls(int value)
{
    return nested_middle(value) - 4;
}

static __attribute__((noinline)) int recursive_sum(int value)
{
    if (value <= 0)
        return 0;
    return value + recursive_sum(value - 1);
}

static __attribute__((noinline)) unsigned int stack_and_array_test(void)
{
    int local[4] = { 3, 5, 7, 11 };
    int *pointer = local;
    unsigned int result = 0;

    for (unsigned int i = 0; i < 4; i++)
        result += pointer[i];
    local[1] = (int)result;
    return (unsigned int)local[1];
}

static __attribute__((noinline)) int signed_unsigned_test(void)
{
    int signed_value = -7;
    unsigned int unsigned_value = 3u;

    if (signed_value >= 0)
        return 0;
    if ((unsigned int)signed_value <= unsigned_value)
        return 0;
    if ((unsigned_value << 2) != 12u)
        return 0;
    return 1;
}

static __attribute__((noinline)) int byte_halfword_test(void)
{
    volatile signed char signed_byte = -128;
    volatile unsigned char bytes[4];
    volatile signed short signed_halfword = -32767;
    volatile unsigned short halfwords[2];
    const char string[] = "RV32I";
    const char *pointer = string;
    unsigned int hash = 0;

    bytes[0] = 0x80u;
    bytes[1] = 0x7fu;
    bytes[2] = 0xa5u;
    bytes[3] = 0x5au;
    halfwords[0] = 0x8001u;
    halfwords[1] = 0x7fffu;

    // These accesses must compile to SB/LB/LBU/SH/LH/LHU, not word-only
    // accesses or 32-bit character arrays.
    if (signed_byte >= 0)
        return 0;
    if ((unsigned char)bytes[2] != 0xa5u)
        return 0;
    if (halfwords[0] != 0x8001u || halfwords[1] != 0x7fffu)
        return 0;

    while (*pointer != '\0')
        hash = hash * 33u + (unsigned char)*pointer++;
    if (signed_halfword >= 0)
        return 0;
    return hash == 0x05fbe196u;
}

static __attribute__((noinline)) int dependency_and_branch_test(void)
{
    unsigned int values[3] = { 2u, 4u, 8u };
    unsigned int value = values[0];
    value = value + values[1];
    values[2] = value;

    if (values[2] != 6u)
        return 0;
    if (values[0] < values[1])
        return values[2] == 6u;
    return 0;
}

static void report_failure(unsigned int test_number)
{
    led_write(test_number);
    uart_puts("CPU TEST FAIL ");
    uart_put_hex(test_number);
    uart_puts("\r\n");
    for (;;) {
    }
}

int main(void)
{
    static const char ordinary_string[] = "ordinary C string\r\n";

    uart_puts(ordinary_string);

    if (nested_calls(9) != 23)
        report_failure(1);
    if (recursive_sum(8) != 36)
        report_failure(2);
    if (stack_and_array_test() != 26u)
        report_failure(3);
    if (!signed_unsigned_test())
        report_failure(4);
    if (!byte_halfword_test())
        report_failure(5);
    if (!dependency_and_branch_test())
        report_failure(6);

    global_value = nested_calls(recursive_sum(4));
    if (global_value != 26u)
        report_failure(7);

    led_write(0x600du);
    uart_puts("CPU TEST PASS\r\n");
    for (;;) {
        if (uart_rx_available() && (unsigned char)uart_getchar() == 0x03u)
            return 0;
    }
}
