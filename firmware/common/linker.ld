ENTRY(_start)

/* Match the 4096-word instruction and data memories in the RTL. */
IMEM_WORDS = 4096;
DMEM_WORDS = 4096;

MEMORY
{
    IMEM (rx) : ORIGIN = 0x00000000,
                LENGTH = IMEM_WORDS * 4

    DMEM (rw) : ORIGIN = 0x00000000,
                LENGTH = DMEM_WORDS * 4
}

PHDRS
{
    text PT_LOAD FLAGS(5);
    data PT_LOAD FLAGS(6);
}

SECTIONS
{
    .text 0 :
    {
        KEEP(*(.text.start))
        *(.text .text.*)
        . = ALIGN(4);
    } > IMEM :text

    .data 0 : AT(LENGTH(IMEM))
    {
        *(.rodata .rodata.*)
        *(.srodata .srodata.*)
        *(.data .data.*)
        *(.sdata .sdata.*)
        . = ALIGN(4);
    } > DMEM :data

    .bss (NOLOAD) :
    {
        *(.bss .bss.*)
        *(.sbss .sbss.*)
        *(COMMON)
        . = ALIGN(4);
    } > DMEM :data

    __stack_top = (ORIGIN(DMEM) + LENGTH(DMEM)) & ~15;

    ASSERT(
        ADDR(.bss) + SIZEOF(.bss) + 16 <= __stack_top,
        "Not enough DMEM for stack"
    )
}
