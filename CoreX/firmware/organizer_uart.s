# Organizer's uart.s (UART echo), transcribed from the Stage 3 kickoff lecture
# (Class/Video.mp4, 42:09-44:26, repo RVBL-2-AWS-FPGA/assembly/src/uart.s).
# Same as guide 2.3.3 plus the "Send data" block the printed guide omits:
# after loading TXDATA it sets CONTROL.TRANSMIT with a read-modify-write.
# Replace with the official file when the organizer releases it.

.equ UART_BASE,                0xF1000000
.equ UART_TXDATA,              0x0000
.equ UART_RXDATA,              0x0004
.equ UART_CONTROL,             0x0008

.equ UART_CONTROL_TRANSMIT,    0x01
.equ UART_CONTROL_RXDONE,      0x02
.equ UART_CONTROL_TXDONE,      0x04

_start:
    la s0, UART_BASE

_check_rxdone:
    lw t0, UART_CONTROL(s0)
    andi t0, t0, UART_CONTROL_RXDONE
    beq t0, zero, _check_rxdone
    sw zero, UART_CONTROL(s0)

    /* Receive data */
    lw t1, UART_RXDATA(s0)

_check_txdone:
    lw t0, UART_CONTROL(s0)
    andi t0, t0, UART_CONTROL_TXDONE
    beq t0, zero, _check_txdone

    /* Data to send */
    sw t1, UART_TXDATA(s0)

    /* Send data */
    lw t0, UART_CONTROL(s0)
    ori t0, t0, UART_CONTROL_TRANSMIT
    sw t0, UART_CONTROL(s0)

    j _check_rxdone
