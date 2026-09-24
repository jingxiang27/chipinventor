# Organizer's gpio.s, transcribed from the Stage 3 kickoff lecture
# (Class/Video.mp4, 32:58, repo RVBL-2-AWS-FPGA/assembly/src/gpio.s).
# P3-P0 inputs, P7-P4 outputs; the loop copies the low nibble to the high
# nibble. Lines 1-5 (.equ block) were off screen; values are the guide's.
# Replace with the official file when the organizer releases it.

.equ GPIO_BASE,       0xF0000000
.equ GPIO_DATAOUT,    0x0000
.equ GPIO_DATAIN,     0x0004
.equ GPIO_DATADIR,    0x0008

_start:
    la s0, GPIO_BASE

    /* Set P3-0 as input and P7-4 as output (read-modify-write) */
    lw t0, GPIO_DATADIR(s0)
    ori t0, t0, 0xF0
    sw t0, GPIO_DATADIR(s0)

_loop:
    /* Read P0 */
    lw t0, GPIO_DATAIN(s0)

    slli t0, t0, 4

    /* Write to P1 */
    sw t0, GPIO_DATAOUT(s0)

    j _loop
