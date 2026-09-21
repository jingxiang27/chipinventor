# Block Guide Stage 3 Part 1, section 1.3.2 -- GPIO example, verbatim.
# P0 is an input, P1 an output; the loop copies DATAIN to DATAOUT.
#
# NOTE: despite the comments, P1 does NOT follow P0 here. DATAIN bit 0 (P0)
# is written to DATAOUT bit 0, and P1 gets DATAIN bit 1 -- its own input
# value, frozen when it became an output (guide 1.3.1). So P1 holds the
# level it had before configuration. firmware/gpio_follow.s is the fix.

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

    /* Write to P1 */
    sw t0, GPIO_DATAOUT(s0)

    j _loop
