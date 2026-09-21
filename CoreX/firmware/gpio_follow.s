# Block Guide Stage 3 Part 1, section 1.3.2 -- GPIO example + one-line fix.
# P0 is an input, P1 an output; the loop copies DATAIN to DATAOUT.
#
#
# Identical to gpio_example.s except for the marked slli: moving P0 (bit 0)
# up to bit 1 makes P1 follow P0, which is what the guide's comments intend.

.equ GPIO_BASE,       0xF0000000
.equ GPIO_DATAOUT,    0x0000
.equ GPIO_DATAIN,     0x0004
.equ GPIO_DATADIR,    0x0008

_start:
    la s0, GPIO_BASE

    /* Set P0 as input and P1 as output */
    lw t0, GPIO_DATADIR(s0)
    ori t0, t0, 0x2
    sw t0, GPIO_DATADIR(s0)

_loop:
    /* Read P0 */
    lw t0, GPIO_DATAIN(s0)

    slli t0, t0, 1              # FIX: P0 (bit 0) -> P1 (bit 1)

    /* Write to P1 */
    sw t0, GPIO_DATAOUT(s0)

    j _loop
