# KelantanFloodLink -- flood telemetry terminal (RVBL-2: RV32I + Zmmul + Xicrc)
# Spec: docs/superpowers/specs/2026-09-25-flood-terminal-design.md
# Station: Sg. Kelantan di Air Mulih (Pasir Mas); JPS thresholds 9.00/9.82/10.65 m.

.macro crcb rd, rs1, rs2
    .insn r 0x33, 0, 0x40, \rd, \rs1, \rs2
.endm

.equ GPIO_BASE,          0xF0000000
.equ GPIO_DATAOUT,       0x0
.equ GPIO_DATAIN,        0x4
.equ GPIO_DATADIR,       0x8
.equ UART_BASE,          0xF1000000
.equ UART_TXDATA,        0x0
.equ UART_RXDATA,        0x4
.equ UART_CONTROL,       0x8
.equ UART_TRANSMIT,      0x01
.equ UART_RXDONE,        0x02
.equ UART_TXDONE,        0x04
.equ DMEM_BASE,          0x10010000

# State in DMEM (offsets from s11); all cleared at boot
.equ ST_THR_ALERT,       0x00
.equ ST_THR_WARNING,     0x04
.equ ST_THR_DANGER,      0x08
.equ ST_RISE_LIMIT,      0x0C
.equ ST_STAGE,           0x10
.equ ST_STAGE_PENDING,   0x14
.equ ST_LATEST_RAW,      0x18
.equ ST_CLASS,           0x1C
.equ ST_RAPID,           0x20
.equ ST_SILENCED,        0x24
.equ ST_CLASS_AT_SIL,    0x28
.equ ST_GOT_READING,     0x2C
.equ ST_CRC_REJECTS,     0x30
.equ ST_ECC_CORR,        0x34
.equ ST_ECC_UNCORR,      0x38
.equ ST_LOG_HEAD,        0x3C
.equ ST_LOG,             0x40
.equ ST_BTN_PREV,        0x60
.equ ST_WORDS,           25

.equ DEF_ALERT,          900
.equ DEF_WARNING,        982
.equ DEF_DANGER,         1065
.equ DEF_RISE,           10
# Inter-byte timeout. ./emu sleeps 50 ms before every AXI access, so the bytes
# of one -t4 reach the chip >= 100 ms apart. 0xBEC000 = 12,500,992 polling loops
# of 20 cycles = 1.0 s at the FPGA's 250 MHz (10 s at 25 MHz); low 12 bits zero,
# so `li` is a single lui. Measured by tb_soc_flood S13c.
.equ RX_TIMEOUT_LOOPS,   0x00BEC000

.equ CMD_READING,        0x20
.equ CMD_FETCH_LOG,      0x30
.equ CMD_FLIP_TEST,      0x31
.equ CMD_STAGE_HIGH,     0x40
.equ CMD_SET_ALERT,      0x41
.equ CMD_SET_WARNING,    0x42
.equ CMD_SET_DANGER,     0x43
.equ CMD_SET_RISE,       0x44
.equ CMD_STATUS,         0x50
.equ REPLY_OK,           0xA5
.equ REPLY_BADCRC,       0x5A
.equ REPLY_INVALID,      0x3C

.globl _start
_start:
    la   s0, GPIO_BASE
    la   s1, UART_BASE
    li   s11, DMEM_BASE

    /* P3-P0 inputs, P7-P4 outputs (read-modify-write) */
    lw   t0, GPIO_DATADIR(s0)
    ori  t0, t0, 0xF0
    sw   t0, GPIO_DATADIR(s0)
    sw   zero, GPIO_DATAOUT(s0)

    /* Clear all state; an all-zero log word is encode(0x00) = "no reading" */
    mv   t0, s11
    li   t1, ST_WORDS
_boot_clear:
    sw   zero, 0(t0)
    addi t0, t0, 4
    addi t1, t1, -1
    bnez t1, _boot_clear

    li   t0, DEF_ALERT
    sw   t0, ST_THR_ALERT(s11)
    li   t0, DEF_WARNING
    sw   t0, ST_THR_WARNING(s11)
    li   t0, DEF_DANGER
    sw   t0, ST_THR_DANGER(s11)
    li   t0, DEF_RISE
    sw   t0, ST_RISE_LIMIT(s11)

/* ---------------------------------------------------------------- packets */
main_loop:
    jal  ra, rx_byte_wait            # CMD (no time limit; button polled)
    mv   s2, a0
    jal  ra, rx_byte_timeout         # DATA
    beqz a1, main_loop
    mv   s3, a0
    jal  ra, rx_byte_timeout         # CRC_LO (./emu sends LSB first)
    beqz a1, main_loop
    mv   s4, a0
    jal  ra, rx_byte_timeout         # CRC_HI
    beqz a1, main_loop
    slli a0, a0, 8
    or   s4, s4, a0

    /* CCSDS CRC-16 over [CMD, DATA] with the Xicrc instruction */
    li   t0, 0xFFFF
    crcb t0, s2, t0
    crcb t0, s3, t0
    bne  t0, s4, cmd_badcrc

    li   t0, CMD_READING
    beq  s2, t0, cmd_reading
    li   t0, CMD_FETCH_LOG
    beq  s2, t0, cmd_fetch
    li   t0, CMD_FLIP_TEST
    beq  s2, t0, cmd_flip
    li   t0, CMD_STAGE_HIGH
    beq  s2, t0, cmd_stage
    li   t0, CMD_SET_ALERT
    beq  s2, t0, cmd_set_alert
    li   t0, CMD_SET_WARNING
    beq  s2, t0, cmd_set_warning
    li   t0, CMD_SET_DANGER
    beq  s2, t0, cmd_set_danger
    li   t0, CMD_SET_RISE
    beq  s2, t0, cmd_set_rise
    li   t0, CMD_STATUS
    beq  s2, t0, cmd_status
    j    reply_invalid

reply_ok:
    li   a0, REPLY_OK
    jal  ra, tx_byte
    j    main_loop

reply_invalid:
    li   a0, REPLY_INVALID
    jal  ra, tx_byte
    j    main_loop

cmd_badcrc:
    lw   t0, ST_CRC_REJECTS(s11)
    li   t1, 255
    bgeu t0, t1, _badcrc_reply       # saturate
    addi t0, t0, 1
    sw   t0, ST_CRC_REJECTS(s11)
_badcrc_reply:
    li   a0, REPLY_BADCRC
    jal  ra, tx_byte
    j    main_loop


/* ---------------------------------------------------------------- READING */
cmd_reading:
    beqz s3, reply_invalid           # raw 0 reserved ("no reading")
    li   t0, 255
    beq  s3, t0, reply_invalid       # raw 255 reserved ("unreadable")

    /* F2 calibration: level_cm = 200 + raw * 5 (multiplier) */
    li   t0, 5
    mul  t1, s3, t0
    addi t1, t1, 200

    /* F1 class: highest threshold with level >= threshold */
    li   t2, 0
    lw   t0, ST_THR_ALERT(s11)
    blt  t1, t0, _rd_class_done
    li   t2, 1
    lw   t0, ST_THR_WARNING(s11)
    blt  t1, t0, _rd_class_done
    li   t2, 2
    lw   t0, ST_THR_DANGER(s11)
    blt  t1, t0, _rd_class_done
    li   t2, 3
_rd_class_done:
    sw   t2, ST_CLASS(s11)

    /* F6 rapid rise: rise = raw - previous raw >= limit (limit 0 = off) */
    li   t3, 0
    lw   t0, ST_LATEST_RAW(s11)
    beqz t0, _rd_rapid_done          # no previous reading
    lw   t4, ST_RISE_LIMIT(s11)
    beqz t4, _rd_rapid_done
    sub  t0, s3, t0
    blt  t0, t4, _rd_rapid_done      # signed: a falling river is never rapid
    li   t3, 1
_rd_rapid_done:
    sw   t3, ST_RAPID(s11)

    /* Siren re-arm (spec 8.5): no request -> clear; else re-arm on a
       higher class than when silenced, or on a new rapid rise */
    li   t0, 3
    beq  t2, t0, _rd_request
    bnez t3, _rd_request
    sw   zero, ST_SILENCED(s11)
    j    _rd_log
_rd_request:
    lw   t0, ST_SILENCED(s11)
    beqz t0, _rd_log
    bnez t3, _rd_rearm
    lw   t0, ST_CLASS_AT_SIL(s11)
    bge  t0, t2, _rd_log
_rd_rearm:
    sw   zero, ST_SILENCED(s11)

    /* F3 log: store encode(raw) at head, advance (8 entries, circular) */
_rd_log:
    sw   s3, ST_LATEST_RAW(s11)
    li   t0, 1
    sw   t0, ST_GOT_READING(s11)
    mv   a0, s3
    jal  ra, ecc_encode
    lw   t0, ST_LOG_HEAD(s11)
    slli t1, t0, 2
    add  t1, t1, s11
    sw   a0, ST_LOG(t1)
    addi t0, t0, 1
    andi t0, t0, 7
    sw   t0, ST_LOG_HEAD(s11)
    jal  ra, update_outputs
    j    reply_ok

cmd_set_rise:
    sw   s3, ST_RISE_LIMIT(s11)
    j    reply_ok

/* ---------------------------------------------------------------- FETCH_LOG */
cmd_fetch:
    li   t0, 1
    bltu t0, s3, reply_invalid       # data must be 0 or 1
    slli s5, s3, 2                   # first entry: 0 or 4
    addi s6, s5, 4
_fe_loop:
    lw   t0, ST_LOG_HEAD(s11)        # head = oldest entry
    add  t0, t0, s5
    andi t0, t0, 7
    slli t0, t0, 2
    add  s7, t0, s11
    lw   a0, ST_LOG(s7)
    jal  ra, ecc_decode              # a0 = byte, a1 = 0/1/2
    beqz a1, _fe_send
    li   t0, 1
    bne  a1, t0, _fe_uncorr
    lw   t0, ST_ECC_CORR(s11)        # corrected: count (sat 15), scrub
    li   t1, 15
    bgeu t0, t1, _fe_scrub
    addi t0, t0, 1
    sw   t0, ST_ECC_CORR(s11)
    j    _fe_scrub
_fe_uncorr:
    lw   t0, ST_ECC_UNCORR(s11)      # uncorrectable: count (sat 15), flag 0xFF
    li   t1, 15
    bgeu t0, t1, _fe_flag
    addi t0, t0, 1
    sw   t0, ST_ECC_UNCORR(s11)
_fe_flag:
    li   a0, 0xFF
_fe_scrub:
    mv   s2, a0                      # rewrite the word so it is not counted twice
    jal  ra, ecc_encode
    sw   a0, ST_LOG(s7)
    mv   a0, s2
_fe_send:
    jal  ra, tx_byte
    addi s5, s5, 1
    bne  s5, s6, _fe_loop
    j    main_loop

/* ---------------------------------------------------------------- FLIP_TEST */
cmd_flip:
    andi t0, s3, 0xF0
    bnez t0, reply_invalid
    lw   t0, ST_LOG_HEAD(s11)
    andi t1, s3, 7
    add  t0, t0, t1
    andi t0, t0, 7
    slli t0, t0, 2
    add  t0, t0, s11
    lw   t1, ST_LOG(t0)
    li   t2, 0x40                    # position 6 (d2)
    andi t3, s3, 8
    beqz t3, _fl_apply
    li   t2, 0x840                   # positions 6 and 11 (d2, d6)
_fl_apply:
    xor  t1, t1, t2
    sw   t1, ST_LOG(t0)
    j    reply_ok

/* ---------------------------------------------------------------- thresholds (F4) */
cmd_stage:
    slli t0, s3, 8
    sw   t0, ST_STAGE(s11)
    li   t0, 1
    sw   t0, ST_STAGE_PENDING(s11)
    j    reply_ok

cmd_set_alert:
    li   s5, ST_THR_ALERT
    j    set_threshold
cmd_set_warning:
    li   s5, ST_THR_WARNING
    j    set_threshold
cmd_set_danger:
    li   s5, ST_THR_DANGER
    # fall through

# set_threshold: s5 = offset of the threshold; commit (stage | DATA) only if
# Alert < Warning < Danger still holds. The stage is consumed either way.
set_threshold:
    lw   t0, ST_STAGE_PENDING(s11)
    sw   zero, ST_STAGE_PENDING(s11)
    beqz t0, reply_invalid
    lw   t0, ST_STAGE(s11)
    or   t0, t0, s3                  # candidate value (cm)
    lw   t1, ST_THR_ALERT(s11)
    lw   t2, ST_THR_WARNING(s11)
    lw   t3, ST_THR_DANGER(s11)
    li   t4, ST_THR_ALERT
    bne  s5, t4, _set_w
    mv   t1, t0
_set_w:
    li   t4, ST_THR_WARNING
    bne  s5, t4, _set_d
    mv   t2, t0
_set_d:
    li   t4, ST_THR_DANGER
    bne  s5, t4, _set_check
    mv   t3, t0
_set_check:
    bge  t1, t2, reply_invalid       # strict order: Alert < Warning < Danger
    bge  t2, t3, reply_invalid
    add  t4, s11, s5
    sw   t0, 0(t4)
    j    reply_ok

/* ---------------------------------------------------------------- STATUS */
cmd_status:
    bnez s3, reply_invalid
    lw   t0, ST_CLASS(s11)           # bits 1:0 class
    lw   s5, ST_LATEST_RAW(s11)
    li   t1, 40                      # raw 40 = 4.00 m = normal level
    bgeu t1, s5, _st_bit3
    ori  t0, t0, 0x04                # bit 2 above normal
_st_bit3:
    lw   t1, GPIO_DATAOUT(s0)
    andi t1, t1, 0x80
    srli t1, t1, 4
    or   t0, t0, t1                  # bit 3 siren sounding (P7)
    lw   t1, ST_SILENCED(s11)
    slli t1, t1, 4
    or   t0, t0, t1                  # bit 4 silenced
    lw   t1, ST_RAPID(s11)
    slli t1, t1, 5
    or   t0, t0, t1                  # bit 5 rapid_latest
    lw   t1, ST_GOT_READING(s11)
    slli t1, t1, 6
    or   t0, t0, t1                  # bit 6 reading received
    lw   t1, ST_STAGE_PENDING(s11)
    slli t1, t1, 7
    or   a0, t0, t1                  # bit 7 stage pending
    jal  ra, tx_byte
    mv   a0, s5
    jal  ra, tx_byte
    lw   a0, ST_CRC_REJECTS(s11)
    jal  ra, tx_byte
    lw   t0, ST_ECC_UNCORR(s11)
    slli t0, t0, 4
    lw   t1, ST_ECC_CORR(s11)
    or   a0, t0, t1
    jal  ra, tx_byte
    j    main_loop

/* ---------------------------------------------------------------- UART */
# rx_byte_wait: a0 = next byte; waits forever, polling the acknowledge button
rx_byte_wait:
    mv   s10, ra
_rxw_loop:
    lw   t0, UART_CONTROL(s1)
    andi t0, t0, UART_RXDONE
    bnez t0, _rxw_got
    jal  ra, check_button
    j    _rxw_loop
_rxw_got:
    sw   zero, UART_CONTROL(s1)      # clear RXDONE
    lw   a0, UART_RXDATA(s1)
    mv   ra, s10
    ret

# rx_byte_timeout: a0 = byte, a1 = 1; or a1 = 0 after RX_TIMEOUT_LOOPS polls
rx_byte_timeout:
    li   t1, RX_TIMEOUT_LOOPS
_rxt_loop:
    lw   t0, UART_CONTROL(s1)
    andi t0, t0, UART_RXDONE
    bnez t0, _rxt_got
    addi t1, t1, -1
    bnez t1, _rxt_loop
    li   a1, 0
    ret
_rxt_got:
    sw   zero, UART_CONTROL(s1)
    lw   a0, UART_RXDATA(s1)
    li   a1, 1
    ret

# tx_byte: send a0 (TXDATA, then CONTROL |= TRANSMIT like the organizer's uart.s)
tx_byte:
    lw   t0, UART_CONTROL(s1)
    andi t0, t0, UART_TXDONE
    beqz t0, tx_byte
    sw   a0, UART_TXDATA(s1)
    lw   t0, UART_CONTROL(s1)
    ori  t0, t0, UART_TRANSMIT
    sw   t0, UART_CONTROL(s1)
    ret

/* ---------------------------------------------------------------- outputs */
# update_outputs: P6-P4 one-hot class LED, P7 siren = request AND NOT silenced
update_outputs:
    lw   t0, ST_CLASS(s11)
    li   t2, 0
    beqz t0, _uo_siren
    addi t1, t0, 3
    li   t2, 1
    sll  t2, t2, t1                  # 1 << (3 + class)
_uo_siren:
    li   t1, 3
    beq  t0, t1, _uo_request
    lw   t1, ST_RAPID(s11)
    beqz t1, _uo_write
_uo_request:
    lw   t1, ST_SILENCED(s11)
    bnez t1, _uo_write
    ori  t2, t2, 0x80
_uo_write:
    sw   t2, GPIO_DATAOUT(s0)
    ret

# check_button: a NEW press of P0 (edge-triggered, so a held/stuck button
# cannot silence future alarms) silences a sounding siren (spec 8.5)
check_button:
    lw   t0, GPIO_DATAIN(s0)
    andi t0, t0, 1
    lw   t1, ST_BTN_PREV(s11)
    sw   t0, ST_BTN_PREV(s11)
    beqz t0, _cb_ret                 # not pressed
    bnez t1, _cb_ret                 # still held from before: not a new press
    lw   t0, ST_CLASS(s11)
    li   t1, 3
    beq  t0, t1, _cb_request
    lw   t1, ST_RAPID(s11)
    beqz t1, _cb_ret                 # nothing to silence
_cb_request:
    lw   t1, ST_SILENCED(s11)
    bnez t1, _cb_ret
    li   t1, 1
    sw   t1, ST_SILENCED(s11)
    sw   t0, ST_CLASS_AT_SIL(s11)
    mv   s9, ra
    jal  ra, update_outputs
    mv   ra, s9
_cb_ret:
    ret

/* ---------------------------------------------------------------- ECC */
# parity: a2 = parity (0/1) of the low 16 bits of a2   (leaf, uses t5)
parity:
    srli t5, a2, 8
    xor  a2, a2, t5
    srli t5, a2, 4
    xor  a2, a2, t5
    srli t5, a2, 2
    xor  a2, a2, t5
    srli t5, a2, 1
    xor  a2, a2, t5
    andi a2, a2, 1
    ret

# ecc_encode: a0 = data byte -> a0 = Hamming(12,8)+overall-parity codeword
#   data d0..d7 at positions 3,5,6,7,9,10,11,12; p1,p2,p4,p8 at 1,2,4,8; bit 0 overall
ecc_encode:
    mv   s8, ra
    andi t0, a0, 0x01
    slli a3, t0, 3                   # d0 -> 3
    andi t0, a0, 0x0E
    slli t0, t0, 4                   # d1..d3 -> 5..7
    or   a3, a3, t0
    andi t0, a0, 0xF0
    slli t0, t0, 5                   # d4..d7 -> 9..12
    or   a3, a3, t0
    li   t6, 0xAA8                   # p1: 3,5,7,9,11
    and  a2, a3, t6
    jal  ra, parity
    slli a2, a2, 1
    or   a3, a3, a2
    li   t6, 0xCC8                   # p2: 3,6,7,10,11
    and  a2, a3, t6
    jal  ra, parity
    slli a2, a2, 2
    or   a3, a3, a2
    li   t6, 0x10E0                  # p4: 5,6,7,12
    and  a2, a3, t6
    jal  ra, parity
    slli a2, a2, 4
    or   a3, a3, a2
    li   t6, 0x1E00                  # p8: 9,10,11,12
    and  a2, a3, t6
    jal  ra, parity
    slli a2, a2, 8
    or   a3, a3, a2
    mv   a2, a3                      # overall parity over bits 12:1
    jal  ra, parity
    or   a0, a3, a2
    mv   ra, s8
    ret

# ecc_decode: a0 = codeword -> a0 = data byte, a1 = 0 clean / 1 corrected / 2 uncorrectable
ecc_decode:
    mv   s8, ra
    mv   a3, a0
    li   t4, 0                       # syndrome
    li   t6, 0xAAA                   # p1 group incl. position 1
    and  a2, a3, t6
    jal  ra, parity
    or   t4, t4, a2
    li   t6, 0xCCC                   # p2 group incl. position 2
    and  a2, a3, t6
    jal  ra, parity
    slli a2, a2, 1
    or   t4, t4, a2
    li   t6, 0x10F0                  # p4 group incl. position 4
    and  a2, a3, t6
    jal  ra, parity
    slli a2, a2, 2
    or   t4, t4, a2
    li   t6, 0x1F00                  # p8 group incl. position 8
    and  a2, a3, t6
    jal  ra, parity
    slli a2, a2, 3
    or   t4, t4, a2
    li   t6, 0x1FFF                  # overall parity of all 13 bits
    and  a2, a3, t6
    jal  ra, parity
    li   a1, 0
    bnez a2, _dec_odd
    beqz t4, _dec_extract            # clean
    li   a1, 2                       # s != 0, even parity: double error
    j    _dec_extract
_dec_odd:
    li   a1, 1
    li   t0, 12
    bltu t0, t4, _dec_bad            # s > 12 cannot be a single error
    li   t0, 1
    sll  t0, t0, t4                  # s = 0 -> bit 0 (overall parity bit)
    xor  a3, a3, t0
    j    _dec_extract
_dec_bad:
    li   a1, 2
_dec_extract:
    srli t0, a3, 3
    andi a0, t0, 0x01
    srli t0, a3, 4
    andi t0, t0, 0x0E
    or   a0, a0, t0
    srli t0, a3, 5
    andi t0, t0, 0xF0
    or   a0, a0, t0
    mv   ra, s8
    ret
