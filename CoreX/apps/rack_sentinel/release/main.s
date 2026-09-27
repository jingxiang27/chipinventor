# RackSentinel -- data-centre rack thermal and power guardian (RVBL-2: RV32I + Zmmul + Xicrc)
# Spec: CoreX/apps/rack_sentinel/SPEC.md
# Same packet protocol as the flood terminal: [CMD][DATA][CRC_LO][CRC_HI], CRC-16-CCITT via crcb.
# Temperature classes from ASHRAE (rack inlet): Warm >= 27.0 C, Hot >= 32.0 C, Critical >= 35.0 C.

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

# Pins: P4 fan boost (Warm), P5 fans max (Hot/Critical), P6 overload, P7 EPO;
#       P0 operator reset (edge), P1 water-leak sensor (1 = water)
.equ PIN_FAN_BOOST,      0x10
.equ PIN_FAN_MAX,        0x20
.equ PIN_OVERLOAD,       0x40
.equ PIN_EPO,            0x80
.equ PIN_RESET,          0x01
.equ PIN_LEAK,           0x02

# State in DMEM (offsets from s11); all cleared at boot
.equ ST_THR_WARM,        0x00        # thresholds in 0.1 C
.equ ST_THR_HOT,         0x04
.equ ST_THR_CRIT,        0x08
.equ ST_RISE_LIMIT,      0x0C        # raw units (0.5 C); 0 = off
.equ ST_STAGE,           0x10
.equ ST_STAGE_PENDING,   0x14
.equ ST_LATEST_TEMP,     0x18        # raw (0 = none yet)
.equ ST_CLASS,           0x1C        # 0 Normal, 1 Warm, 2 Hot, 3 Critical
.equ ST_RAPID,           0x20        # thermal runaway on the latest reading
.equ ST_EPO,             0x24        # emergency power-off latched
.equ ST_GOT_TEMP,        0x28
.equ ST_CRC_REJECTS,     0x2C
.equ ST_ECC_CORR,        0x30
.equ ST_ECC_UNCORR,      0x34
.equ ST_LOG_HEAD,        0x38
.equ ST_VOLTAGE,         0x3C        # volts
.equ ST_LOG,             0x40        # 8 words: ECC codewords of temperature raws
.equ ST_BTN_PREV,        0x60
.equ ST_LATEST_CURRENT,  0x64        # raw, 0.2 A units
.equ ST_OVERLOAD,        0x68
.equ ST_POWER_LIMIT,     0x6C        # 100 W units
.equ ST_ENERGY,          0x70        # 0.2 W-minutes (one CURRENT reading per minute)
.equ ST_EPO_TRIPS,       0x74
.equ ST_WORDS,           30

.equ DEF_WARM,           270         # 27.0 C: top of ASHRAE recommended range
.equ DEF_HOT,            320         # 32.0 C: ASHRAE A1 allowable maximum
.equ DEF_CRIT,           350         # 35.0 C: ASHRAE A2 allowable maximum
.equ DEF_RISE,           4           # 2.0 C per reading = cooling failure
.equ DEF_VOLTAGE,        230
.equ DEF_POWER_LIMIT,    59          # 5.9 kW = 80 % of a 32 A / 230 V feed
.equ POWER_UNITS_PER_100W, 500       # power is kept in 0.2 W units (V x 0.2 A)
.equ WH_RECIP,           0xDA740DA8  # ceil(2^40 / 300): Wh = mulhu(E, WH_RECIP) >> 8 = E / 300
.equ WH_SHIFT,           8           # (proved exact for every 32-bit E)
# Inter-byte timeout, as in the flood terminal: ./emu sleeps 50 ms before every
# AXI access, so -t4 bytes arrive >= 100 ms apart. 12,500,992 loops x 20 cycles
# = 1.0 s at the FPGA's 250 MHz (10 s at 25 MHz); a single lui.
.equ RX_TIMEOUT_LOOPS,   0x00BEC000

.equ CMD_TEMP,           0x20
.equ CMD_CURRENT,        0x21
.equ CMD_FETCH_LOG,      0x30
.equ CMD_FLIP_TEST,      0x31
.equ CMD_STAGE_HIGH,     0x40
.equ CMD_SET_WARM,       0x41
.equ CMD_SET_HOT,        0x42
.equ CMD_SET_CRIT,       0x43
.equ CMD_SET_RISE,       0x44
.equ CMD_SET_VOLTAGE,    0x45
.equ CMD_SET_POWER_LIMIT, 0x46
.equ CMD_STATUS,         0x50
.equ CMD_ENERGY,         0x51
.equ CMD_COUNTERS,       0x52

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

    li   t0, DEF_WARM
    sw   t0, ST_THR_WARM(s11)
    li   t0, DEF_HOT
    sw   t0, ST_THR_HOT(s11)
    li   t0, DEF_CRIT
    sw   t0, ST_THR_CRIT(s11)
    li   t0, DEF_RISE
    sw   t0, ST_RISE_LIMIT(s11)
    li   t0, DEF_VOLTAGE
    sw   t0, ST_VOLTAGE(s11)
    li   t0, DEF_POWER_LIMIT
    sw   t0, ST_POWER_LIMIT(s11)

/* ---------------------------------------------------------------- packets */
main_loop:
    jal  ra, rx_byte_wait            # CMD (no time limit; P0/P1 polled)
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

    li   t0, CMD_TEMP
    beq  s2, t0, cmd_temp
    li   t0, CMD_CURRENT
    beq  s2, t0, cmd_current
    li   t0, CMD_FETCH_LOG
    beq  s2, t0, cmd_fetch
    li   t0, CMD_FLIP_TEST
    beq  s2, t0, cmd_flip
    li   t0, CMD_STAGE_HIGH
    beq  s2, t0, cmd_stage
    li   t0, CMD_SET_WARM
    beq  s2, t0, cmd_set_warm
    li   t0, CMD_SET_HOT
    beq  s2, t0, cmd_set_hot
    li   t0, CMD_SET_CRIT
    beq  s2, t0, cmd_set_crit
    li   t0, CMD_SET_RISE
    beq  s2, t0, cmd_set_rise
    li   t0, CMD_SET_VOLTAGE
    beq  s2, t0, cmd_set_voltage
    li   t0, CMD_SET_POWER_LIMIT
    beq  s2, t0, cmd_set_power_limit
    li   t0, CMD_STATUS
    beq  s2, t0, cmd_status
    li   t0, CMD_ENERGY
    beq  s2, t0, cmd_energy
    li   t0, CMD_COUNTERS
    beq  s2, t0, cmd_counters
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

/* ---------------------------------------------------------------- TEMP */
cmd_temp:
    beqz s3, reply_invalid           # raw 0 reserved ("no reading")
    li   t0, 255
    beq  s3, t0, reply_invalid       # raw 255 reserved ("sensor fault")

    /* calibration: temperature in 0.1 C = 5 x raw (0.5 C steps) */
    li   t0, 5
    mul  t1, s3, t0

    /* class: highest threshold with temperature >= threshold */
    li   t2, 0
    lw   t0, ST_THR_WARM(s11)
    blt  t1, t0, _tp_class_done
    li   t2, 1
    lw   t0, ST_THR_HOT(s11)
    blt  t1, t0, _tp_class_done
    li   t2, 2
    lw   t0, ST_THR_CRIT(s11)
    blt  t1, t0, _tp_class_done
    li   t2, 3
_tp_class_done:
    sw   t2, ST_CLASS(s11)

    /* thermal runaway: raw - previous raw >= limit (limit 0 = off) */
    li   t3, 0
    lw   t0, ST_LATEST_TEMP(s11)
    beqz t0, _tp_rapid_done          # no previous reading
    lw   t4, ST_RISE_LIMIT(s11)
    beqz t4, _tp_rapid_done
    sub  t0, s3, t0
    blt  t0, t4, _tp_rapid_done      # signed: cooling is never a runaway
    li   t3, 1
_tp_rapid_done:
    sw   t3, ST_RAPID(s11)
    sw   s3, ST_LATEST_TEMP(s11)
    li   t0, 1
    sw   t0, ST_GOT_TEMP(s11)

    /* EPO on Critical or thermal runaway (latches; see check_inputs) */
    li   t0, 3
    beq  t2, t0, _tp_trip
    beqz t3, _tp_log
_tp_trip:
    jal  ra, epo_trip

    /* log: store encode(raw) at head, advance (8 entries, circular) */
_tp_log:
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

/* ---------------------------------------------------------------- CURRENT */
# P = V x I in 0.2 W units (I raw in 0.2 A); overload if P >= limit;
# energy += P per reading (one reading per minute -> 0.2 W-minutes).
cmd_current:
    li   t0, 255
    beq  s3, t0, reply_invalid       # 255 reserved ("sensor fault"); 0 A is valid
    sw   s3, ST_LATEST_CURRENT(s11)
    lw   t0, ST_VOLTAGE(s11)
    mul  t1, s3, t0                  # power, 0.2 W units

    lw   t2, ST_ENERGY(s11)
    add  t3, t2, t1
    bgeu t3, t2, _cu_energy_ok
    li   t3, -1                      # saturate at 0xFFFFFFFF
_cu_energy_ok:
    sw   t3, ST_ENERGY(s11)

    lw   t4, ST_POWER_LIMIT(s11)
    li   t5, POWER_UNITS_PER_100W
    mul  t4, t4, t5                  # limit, 0.2 W units
    sltu t0, t1, t4
    xori t0, t0, 1                   # 1 = power >= limit
    sw   t0, ST_OVERLOAD(s11)
    jal  ra, update_outputs
    j    reply_ok

/* ---------------------------------------------------------------- settings */
cmd_set_rise:
    sw   s3, ST_RISE_LIMIT(s11)
    j    reply_ok

cmd_set_voltage:
    li   t0, 180
    bltu s3, t0, reply_invalid       # 180..254 V
    li   t0, 255
    beq  s3, t0, reply_invalid
    sw   s3, ST_VOLTAGE(s11)
    j    reply_ok

cmd_set_power_limit:
    beqz s3, reply_invalid           # 1..254 x 100 W
    li   t0, 255
    beq  s3, t0, reply_invalid
    sw   s3, ST_POWER_LIMIT(s11)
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
    lw   t0, ST_ECC_CORR(s11)        # corrected: count (sat 255), scrub
    li   t1, 255
    bgeu t0, t1, _fe_scrub
    addi t0, t0, 1
    sw   t0, ST_ECC_CORR(s11)
    j    _fe_scrub
_fe_uncorr:
    lw   t0, ST_ECC_UNCORR(s11)      # uncorrectable: count (sat 255), flag 0xFF
    li   t1, 255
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

/* ---------------------------------------------------------------- thresholds */
cmd_stage:
    slli t0, s3, 8
    sw   t0, ST_STAGE(s11)
    li   t0, 1
    sw   t0, ST_STAGE_PENDING(s11)
    j    reply_ok

cmd_set_warm:
    li   s5, ST_THR_WARM
    j    set_threshold
cmd_set_hot:
    li   s5, ST_THR_HOT
    j    set_threshold
cmd_set_crit:
    li   s5, ST_THR_CRIT
    # fall through

# set_threshold: s5 = offset of the threshold; commit (stage | DATA) only if
# Warm < Hot < Critical still holds. The stage is consumed either way.
set_threshold:
    lw   t0, ST_STAGE_PENDING(s11)
    sw   zero, ST_STAGE_PENDING(s11)
    beqz t0, reply_invalid
    lw   t0, ST_STAGE(s11)
    or   t0, t0, s3                  # candidate value (0.1 C)
    lw   t1, ST_THR_WARM(s11)
    lw   t2, ST_THR_HOT(s11)
    lw   t3, ST_THR_CRIT(s11)
    li   t4, ST_THR_WARM
    bne  s5, t4, _set_h
    mv   t1, t0
_set_h:
    li   t4, ST_THR_HOT
    bne  s5, t4, _set_c
    mv   t2, t0
_set_c:
    li   t4, ST_THR_CRIT
    bne  s5, t4, _set_check
    mv   t3, t0
_set_check:
    bge  t1, t2, reply_invalid       # strict order: Warm < Hot < Critical
    bge  t2, t3, reply_invalid
    add  t4, s11, s5
    sw   t0, 0(t4)
    j    reply_ok

/* ---------------------------------------------------------------- STATUS */
# [flags][temperature raw][current raw][EPO trips]; flags: bits 1:0 class,
# 2 overload, 3 EPO latched, 4 leak now, 5 runaway, 6 temperature received, 7 stage pending
cmd_status:
    bnez s3, reply_invalid
    lw   t0, ST_CLASS(s11)
    lw   t1, ST_OVERLOAD(s11)
    slli t1, t1, 2
    or   t0, t0, t1
    lw   t1, ST_EPO(s11)
    slli t1, t1, 3
    or   t0, t0, t1
    lw   t1, GPIO_DATAIN(s0)
    andi t1, t1, PIN_LEAK
    slli t1, t1, 3                   # P1 -> bit 4
    or   t0, t0, t1
    lw   t1, ST_RAPID(s11)
    slli t1, t1, 5
    or   t0, t0, t1
    lw   t1, ST_GOT_TEMP(s11)
    slli t1, t1, 6
    or   t0, t0, t1
    lw   t1, ST_STAGE_PENDING(s11)
    slli t1, t1, 7
    or   a0, t0, t1
    jal  ra, tx_byte
    lw   a0, ST_LATEST_TEMP(s11)
    jal  ra, tx_byte
    lw   a0, ST_LATEST_CURRENT(s11)
    jal  ra, tx_byte
    lw   a0, ST_EPO_TRIPS(s11)
    jal  ra, tx_byte
    j    main_loop

/* ---------------------------------------------------------------- ENERGY */
# Wh = E / 300 (E in 0.2 W-minutes) by reciprocal multiplication: Zmmul has
# no divider. Sent least-significant byte first, so ./emu -r4 reads the number.
cmd_energy:
    bnez s3, reply_invalid
    lw   t0, ST_ENERGY(s11)
    li   t1, WH_RECIP
    mulhu t0, t0, t1
    srli s5, t0, WH_SHIFT
    li   s6, 4
_en_loop:
    andi a0, s5, 0xFF
    jal  ra, tx_byte
    srli s5, s5, 8
    addi s6, s6, -1
    bnez s6, _en_loop
    j    main_loop

/* ---------------------------------------------------------------- COUNTERS */
# [CRC rejects][ECC corrected][ECC uncorrectable][0], each saturating at 255
cmd_counters:
    bnez s3, reply_invalid
    lw   a0, ST_CRC_REJECTS(s11)
    jal  ra, tx_byte
    lw   a0, ST_ECC_CORR(s11)
    jal  ra, tx_byte
    lw   a0, ST_ECC_UNCORR(s11)
    jal  ra, tx_byte
    li   a0, 0
    jal  ra, tx_byte
    j    main_loop

/* ---------------------------------------------------------------- UART */
# rx_byte_wait: a0 = next byte; waits forever, polling the reset button and leak sensor
rx_byte_wait:
    mv   s10, ra
_rxw_loop:
    lw   t0, UART_CONTROL(s1)
    andi t0, t0, UART_RXDONE
    bnez t0, _rxw_got
    jal  ra, check_inputs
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
# epo_trip: latch the EPO; count a new trip (sat 255)   (leaf, uses t0, t1)
epo_trip:
    lw   t0, ST_EPO(s11)
    bnez t0, _et_ret
    li   t0, 1
    sw   t0, ST_EPO(s11)
    lw   t0, ST_EPO_TRIPS(s11)
    li   t1, 255
    bgeu t0, t1, _et_ret
    addi t0, t0, 1
    sw   t0, ST_EPO_TRIPS(s11)
_et_ret:
    ret

# update_outputs: P4 Warm, P5 Hot/Critical, P6 overload, P7 EPO
update_outputs:
    lw   t0, ST_CLASS(s11)
    li   t2, 0
    beqz t0, _uo_overload
    li   t2, PIN_FAN_BOOST
    li   t1, 1
    beq  t0, t1, _uo_overload
    li   t2, PIN_FAN_MAX
_uo_overload:
    lw   t1, ST_OVERLOAD(s11)
    beqz t1, _uo_epo
    ori  t2, t2, PIN_OVERLOAD
_uo_epo:
    lw   t1, ST_EPO(s11)
    beqz t1, _uo_write
    ori  t2, t2, PIN_EPO
_uo_write:
    sw   t2, GPIO_DATAOUT(s0)
    ret

# check_inputs: a leak on P1 trips the EPO at once. A NEW press of P0 (edge,
# so a held or stuck button never acts) clears a latched EPO only when every
# cause is gone: not Critical, no runaway on the latest reading, no leak.
check_inputs:
    mv   s9, ra
    lw   a4, GPIO_DATAIN(s0)         # a4 = pins: update_outputs clobbers t0..t2
    andi t0, a4, PIN_LEAK
    beqz t0, _ci_button
    lw   t0, ST_EPO(s11)
    bnez t0, _ci_button              # already latched
    jal  ra, epo_trip
    jal  ra, update_outputs
_ci_button:
    andi t0, a4, PIN_RESET
    lw   t1, ST_BTN_PREV(s11)
    sw   t0, ST_BTN_PREV(s11)
    beqz t0, _ci_ret                 # not pressed
    bnez t1, _ci_ret                 # still held: not a new press
    lw   t0, ST_EPO(s11)
    beqz t0, _ci_ret                 # nothing to reset
    andi t0, a4, PIN_LEAK
    bnez t0, _ci_ret                 # leak still present
    lw   t0, ST_CLASS(s11)
    li   t1, 3
    beq  t0, t1, _ci_ret             # still Critical
    lw   t0, ST_RAPID(s11)
    bnez t0, _ci_ret                 # latest reading still a runaway
    sw   zero, ST_EPO(s11)
    jal  ra, update_outputs
_ci_ret:
    mv   ra, s9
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
