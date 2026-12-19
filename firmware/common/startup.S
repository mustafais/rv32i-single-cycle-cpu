.section .text.start
.global _start

_start:
    # Initialize stack pointer (x2)
    lui  sp, %hi(__stack_top)
    addi sp, sp, %lo(__stack_top)
    jal  ra, main

halt:
    jal  x0, halt
