#include "mmio.h"
#include "uart.h"

/* Destructive: the final sweep overwrites every word of the 128 MiB map. */
#define DDR_BASE 0x80000000u
#define DDR_BYTES 0x08000000u
#define DDR_WORDS (DDR_BYTES / 4u)
#define CYCLES MMIO32(0x10000020u)
#define CPU_HZ 50000000u
#define BLOCK 1024u
#define STRESS_PASSES 64u
#define COUNT(a) (sizeof(a) / sizeof((a)[0]))

typedef unsigned int u32;
static volatile u32 *const ddr = (volatile u32 *)DDR_BASE;
_Static_assert(sizeof(u32) == 4 && sizeof(short) == 2, "RV32 data widths required");
_Static_assert(DDR_BASE % 8 == 0 && DDR_BASE + DDR_BYTES - 1 == 0x87ffffffu,
               "Check DDR window against memory_bus");
_Static_assert(BLOCK <= DDR_WORDS && (BLOCK & (BLOCK - 1)) == 0, "Invalid block");

static void check(u32 address, u32 actual, u32 expected)
{
    if (actual == expected)
        return;
    uart_puts("DDR3 FAIL at ");
    uart_put_hex(address);
    uart_puts(" expected ");
    uart_put_hex(expected);
    uart_puts(" got ");
    uart_put_hex(actual);
    uart_puts("\r\n");
    for (;;) {}
}

static void check_word(u32 i, u32 expected)
{
    check(DDR_BASE + 4u * i, ddr[i], expected);
}

static void lanes(void)
{
    volatile unsigned char *bytes = (volatile unsigned char *)DDR_BASE;
    volatile unsigned short *halves = (volatile unsigned short *)DDR_BASE;
    u32 expected[2] = {0xdeadbeefu, 0x12345678u};

    uart_puts("Adjacent words, byte and halfword lanes\r\n");
    ddr[0] = expected[0];
    ddr[1] = expected[1];
    for (u32 i = 0; i < 2; ++i) {
        check_word(i, expected[i]);
        expected[i] = ~expected[i];
        ddr[i] = expected[i];
        check_word(0, expected[0]);
        check_word(1, expected[1]);
    }

    /* Check both complete words after each partial write, including the
       other half of the AXI beat. Negative values distinguish LB/LH from LBU/LHU. */
    for (u32 i = 0; i < 8; ++i) {
        u32 v = 0x80u + i, shift = (i & 3u) << 3;
        bytes[i] = v;
        expected[i >> 2] = (expected[i >> 2] & ~(0xffu << shift)) | (v << shift);
        /* GCC may otherwise use LBU and a pair of shifts for a signed read. */
        u32 signed_value;
        __asm__ volatile ("lb %0, 0(%1)" : "=r"(signed_value) : "r"(bytes + i) : "memory");
        check(DDR_BASE + i, signed_value, 0xffffff00u | v);
        check(DDR_BASE + i, bytes[i], v);
        check_word(0, expected[0]);
        check_word(1, expected[1]);
    }
    for (u32 i = 0; i < 4; ++i) {
        u32 v = 0x9001u + i, shift = (i & 1u) << 4;
        halves[i] = v;
        expected[i >> 1] = (expected[i >> 1] & ~(0xffffu << shift)) | (v << shift);
        u32 signed_value;
        __asm__ volatile ("lh %0, 0(%1)" : "=r"(signed_value) : "r"(halves + i) : "memory");
        check(DDR_BASE + 2*i, signed_value, 0xffff0000u | v);
        check(DDR_BASE + 2*i, halves[i], v);
        check_word(0, expected[0]);
        check_word(1, expected[1]);
    }
}

static void alias_test(void)
{
    uart_puts("Address lines and last word\r\n");
    ddr[0] = 0x55aa55aau;
    for (u32 i = 1; i < DDR_WORDS; i <<= 1)
        ddr[i] = DDR_BASE + 4*i;
    ddr[DDR_WORDS - 1] = 0xaa55aa55u;
    check_word(0, 0x55aa55aau);
    for (u32 i = 1; i < DDR_WORDS; i <<= 1)
        check_word(i, DDR_BASE + 4*i);
    check_word(DDR_WORDS - 1, 0xaa55aa55u);
}

static u32 pattern(u32 index, u32 seed)
{
    u32 x = (DDR_BASE + 4*index) ^ seed;
    x ^= x << 13;
    x ^= x >> 17;
    return x ^ (x << 5);
}

static void sweep(u32 first, u32 words, u32 seed)
{
    for (u32 i = first; i < first + words; ++i)
        ddr[i] = pattern(i, seed);
    if (words == DDR_WORDS)
        uart_puts("Full write complete; verifying all words...\r\n");
    for (u32 i = first; i < first + words; ++i)
        check_word(i, pattern(i, seed));
}

static void stress(void)
{
    static const u32 values[] = {0, ~0u, 0xaaaaaaaau, 0x55555555u,
                                 0xa5a5a5a5u, 0x5a5a5a5au};
    uart_puts("Sequential fixed patterns\r\n");
    for (u32 p = 0; p < COUNT(values); ++p) {
        for (u32 i = 0; i < BLOCK; ++i)
            ddr[i] = values[p];
        for (u32 i = 0; i < BLOCK; ++i)
            check_word(i, values[p]);
    }

    uart_puts("Repeated stress: 64 passes across DDR3\r\n");
    for (u32 pass = 0; pass < STRESS_PASSES; ++pass) {
        u32 first = pass * (DDR_WORDS / STRESS_PASSES);
        sweep(first, BLOCK, 0x13579bdfu ^ pass);
        sweep(first, BLOCK, ~(0x13579bdfu ^ pass));
    }
}

static void decimal(u32 n)
{
    char digits[10];
    u32 count = 0;
    do {
        digits[count++] = '0' + n % 10u;
        n /= 10u;
    } while (n);
    while (count)
        uart_putchar(digits[--count]);
}

static void rate(const char *name, u32 ticks)
{
    uart_puts(name);
    decimal(ticks);
    uart_puts(" cycles, ");
    decimal((BLOCK * 4u * (CPU_HZ / 1000u)) / ticks);
    uart_puts(" kB/s\r\n");
}

static int benchmark(void)
{
    /* All timed sections exclude UART. Measurements include CPU loop,
       MMIO timestamp and bridge overhead, not just the DRAM device. */
    uart_puts("CPU-visible benchmark (4096 bytes)\r\n");
    u32 start = CYCLES;
    for (u32 i = 0; i < BLOCK; ++i)
        ddr[i] = i;
    u32 writes = CYCLES - start;

    u32 sum = 0;
    start = CYCLES;
    for (u32 i = 0; i < BLOCK; ++i)
        sum += ddr[i];
    u32 reads = CYCLES - start;

    /* Odd stride visits every entry once. Mask even corrupted indices
       so a bad read cannot redirect a later access outside the buffer. */
    for (u32 i = 0; i < BLOCK; ++i)
        ddr[i] = (i + 257u) & (BLOCK - 1);
    u32 index = 0;
    start = CYCLES;
    for (u32 i = 0; i < BLOCK; ++i)
        index = ddr[index] & (BLOCK - 1);
    u32 latency = CYCLES - start;
    if (!writes || !reads || !latency) {
        uart_puts("DDR3 FAIL: cycle counter unavailable; update FPGA bitstream\r\n");
        return 0;
    }
    if (sum != BLOCK * (BLOCK - 1) / 2 || index != 0) {
        uart_puts("DDR3 FAIL: benchmark data mismatch\r\n");
        return 0;
    }
    rate("Write: ", writes);
    rate("Read: ", reads);
    uart_puts("Dependent load: ");
    decimal(latency / BLOCK);
    uart_puts(" cycles/load\r\n");
    return 1;
}

int main(void)
{
    uart_puts("Starting destructive DDR3 test (128 MiB)\r\n");
    lanes();
    alias_test();
    stress();
    int timed = benchmark();
    uart_puts("Full DDR3 address-pattern write then read: 0x80000000-0x87FFFFFF\r\n");
    sweep(0, DDR_WORDS, 0xcafebabeu);
    if (!timed)
        return 1;
    uart_puts("DDR3 PASS\r\n");
    return 0;
}
