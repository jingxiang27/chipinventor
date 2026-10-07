# RackSentinel -- data-centre rack thermal and power guardian (RVBL-2: RV32I + Zmmul + Xicrc)
# Spec: CoreX/apps/rack_sentinel/SPEC.md
# Packets: [CMD][DATA][CRC_LO][CRC_HI], CRC-16-CCITT via crcb.
# Temperature classes from ASHRAE (rack inlet): Warm >= 27.0 C, Hot >= 32.0 C, Critical >= 35.0 C.
# Every safety setting is stored as a SECDED codeword and checked on each use:
# one flipped bit is corrected, two trip the EPO (fail safe). Each EPO trip
# leaves a protected record of its cause.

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

# Protected words (SECDED codewords, one byte each), indexed 0..8
.equ CFG_WARM,           0           # thresholds in raw units (0.5 C)
.equ CFG_HOT,            1
.equ CFG_CRIT,           2
.equ CFG_RISE,           3           # runaway limit, raw units; 0 = off
.equ CFG_VOLT,           4           # volts
.equ CFG_PLIMIT,         5           # power limit, 100 W units
.equ CFG_REC_CAUSE,      6           # trip record: cause, temperature, current
.equ CFG_REC_TEMP,       7
.equ CFG_REC_CUR,        8
.equ CFG_LAST,           8
.equ CFG_SETTINGS_MASK,  0x3F        # fault bits of the six settings

# Trip causes (bit mask)
.equ CAUSE_TEMP,         0x01        # Critical temperature
.equ CAUSE_RUNAWAY,      0x02        # thermal runaway
.equ CAUSE_LEAK,         0x04        # water leak
.equ CAUSE_CONFIG,       0x08        # uncorrectable setting

# State in DMEM (offsets from s11); all cleared at boot
.equ ST_CFG,             0x00        # 9 protected words
.equ ST_CFG_FAULT,       0x24        # bit k = protected word k is uncorrectable
.equ ST_LATEST_TEMP,     0x28        # raw (0 = none yet)
.equ ST_CLASS,           0x2C        # 0 Normal, 1 Warm, 2 Hot, 3 Critical
.equ ST_RAPID,           0x30        # thermal runaway on the latest reading
.equ ST_EPO,             0x34        # 0 = off; latched = all ones (any non-zero counts)
.equ ST_GOT_TEMP,        0x38
.equ ST_CRC_REJECTS,     0x3C
.equ ST_ECC_CORR,        0x40
.equ ST_ECC_UNCORR,      0x44
.equ ST_BTN_PREV,        0x48
.equ ST_LATEST_CURRENT,  0x4C        # raw, 0.2 A units
.equ ST_OVERLOAD,        0x50
.equ ST_ENERGY,          0x54        # 0.2 W-minutes (one CURRENT reading per minute)
.equ ST_EPO_TRIPS,       0x58
.equ ST_WORDS,           23

.equ DEF_WARM,           54          # 27.0 C: top of ASHRAE recommended range
.equ DEF_HOT,            64          # 32.0 C: ASHRAE A1 allowable maximum
.equ DEF_CRIT,           70          # 35.0 C: ASHRAE A2 allowable maximum
.equ DEF_RISE,           4           # 2.0 C per reading = cooling failure
.equ DEF_VOLTAGE,        230
.equ DEF_POWER_LIMIT,    59          # 5.9 kW = 80 % of a 32 A / 230 V feed
.equ POWER_UNITS_PER_100W, 500       # power is kept in 0.2 W units (V x 0.2 A)
.equ WH_RECIP,           0xDA740DA8  # ceil(2^40 / 300): Wh = mulhu(E, WH_RECIP) >> 8 = E / 300
.equ WH_SHIFT,           8           # (proved exact for every 32-bit E)
# Inter-byte timeout: ./emu sleeps 50 ms before every AXI access, so -t4 bytes
# arrive >= 100 ms apart. 12,500,992 loops x 20 cycles = 1.0 s at the FPGA's
# 250 MHz (10 s at 25 MHz); a single lui.
.equ RX_TIMEOUT_LOOPS,   0x00BEC000

.equ CMD_TEMP,           0x20
.equ CMD_CURRENT,        0x21
.equ CMD_FLIP_TEST,      0x31
.equ CMD_SET_WARM,       0x41
.equ CMD_SET_HOT,        0x42
.equ CMD_SET_CRIT,       0x43
.equ CMD_SET_RISE,       0x44
.equ CMD_SET_VOLTAGE,    0x45
.equ CMD_SET_POWER_LIMIT, 0x46
.equ CMD_STATUS,         0x50
.equ CMD_ENERGY,         0x51
.equ CMD_COUNTERS,       0x52
.equ CMD_TRIP_INFO,      0x53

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

    /* Clear all state; an all-zero protected word is encode(0x00) */
    mv   t0, s11
    li   t1, ST_WORDS
_boot_clear:
    sw   zero, 0(t0)
    addi t0, t0, 4
    addi t1, t1, -1
    bnez t1, _boot_clear

    /* Default settings, stored as codewords */
    li   a0, CFG_WARM
    li   a1, DEF_WARM
    jal  ra, cfg_set
    li   a0, CFG_HOT
    li   a1, DEF_HOT
    jal  ra, cfg_set
    li   a0, CFG_CRIT
    li   a1, DEF_CRIT
    jal  ra, cfg_set
    li   a0, CFG_RISE
    li   a1, DEF_RISE
    jal  ra, cfg_set
    li   a0, CFG_VOLT
    li   a1, DEF_VOLTAGE
    jal  ra, cfg_set
    li   a0, CFG_PLIMIT
    li   a1, DEF_POWER_LIMIT
    jal  ra, cfg_set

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
    li   t0, CMD_FLIP_TEST
    beq  s2, t0, cmd_flip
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
    li   t0, CMD_TRIP_INFO
    beq  s2, t0, cmd_trip_info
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

    /* All four temperature settings are read (and so checked) on every reading */
    li   a0, CFG_WARM
    jal  ra, cfg_get
    mv   s5, a0
    li   a0, CFG_HOT
    jal  ra, cfg_get
    mv   a6, a0
    li   a0, CFG_CRIT
    jal  ra, cfg_get
    mv   a7, a0
    li   a0, CFG_RISE
    jal  ra, cfg_get
    mv   t3, a0

    /* class: highest threshold with temperature >= threshold (raw units) */
    li   t2, 0
    bltu s3, s5, _tp_class_done
    li   t2, 1
    bltu s3, a6, _tp_class_done
    li   t2, 2
    bltu s3, a7, _tp_class_done
    li   t2, 3
_tp_class_done:
    sw   t2, ST_CLASS(s11)

    /* thermal runaway: raw - previous raw >= limit (limit 0 = off) */
    li   a5, 0
    lw   t0, ST_LATEST_TEMP(s11)
    beqz t0, _tp_rapid_done          # no previous reading
    beqz t3, _tp_rapid_done
    sub  t0, s3, t0
    blt  t0, t3, _tp_rapid_done      # signed: cooling is never a runaway
    li   a5, 1
_tp_rapid_done:
    sw   a5, ST_RAPID(s11)
    sw   s3, ST_LATEST_TEMP(s11)
    li   t0, 1
    sw   t0, ST_GOT_TEMP(s11)

    /* EPO causes: Critical, runaway, or a setting that could not be trusted */
    li   a0, 0
    li   t0, 3
    bne  t2, t0, _tp_c_runaway
    ori  a0, a0, CAUSE_TEMP
_tp_c_runaway:
    beqz a5, _tp_c_config
    ori  a0, a0, CAUSE_RUNAWAY
_tp_c_config:
    lw   t0, ST_CFG_FAULT(s11)
    andi t0, t0, CFG_SETTINGS_MASK
    beqz t0, _tp_c_done
    ori  a0, a0, CAUSE_CONFIG
_tp_c_done:
    beqz a0, _tp_out
    jal  ra, epo_trip
_tp_out:
    jal  ra, update_outputs
    j    reply_ok

/* ---------------------------------------------------------------- CURRENT */
# P = V x I in 0.2 W units (I raw in 0.2 A); overload if P >= limit;
# energy += P per reading (one reading per minute -> 0.2 W-minutes).
cmd_current:
    li   t0, 255
    beq  s3, t0, reply_invalid       # 255 reserved ("sensor fault"); 0 A is valid
    sw   s3, ST_LATEST_CURRENT(s11)
    li   a0, CFG_VOLT
    jal  ra, cfg_get
    mv   s5, a0
    li   a0, CFG_PLIMIT
    jal  ra, cfg_get
    mv   a6, a0
    mul  t1, s3, s5                  # power, 0.2 W units

    lw   t2, ST_ENERGY(s11)
    add  t3, t2, t1
    bgeu t3, t2, _cu_energy_ok
    li   t3, -1                      # saturate at 0xFFFFFFFF
_cu_energy_ok:
    sw   t3, ST_ENERGY(s11)

    li   t5, POWER_UNITS_PER_100W
    mul  t4, a6, t5                  # limit, 0.2 W units
    sltu t0, t1, t4
    xori t0, t0, 1                   # 1 = power >= limit
    sw   t0, ST_OVERLOAD(s11)

    lw   t0, ST_CFG_FAULT(s11)
    andi t0, t0, CFG_SETTINGS_MASK
    beqz t0, _cu_out
    li   a0, CAUSE_CONFIG
    jal  ra, epo_trip
_cu_out:
    jal  ra, update_outputs
    j    reply_ok

/* ---------------------------------------------------------------- settings */
cmd_set_rise:
    li   a0, CFG_RISE
    j    _set_store

cmd_set_voltage:
    li   t0, 180
    bltu s3, t0, reply_invalid       # 180..254 V
    li   t0, 255
    beq  s3, t0, reply_invalid
    li   a0, CFG_VOLT
    j    _set_store

cmd_set_power_limit:
    beqz s3, reply_invalid           # 1..254 x 100 W
    li   t0, 255
    beq  s3, t0, reply_invalid
    li   a0, CFG_PLIMIT
_set_store:
    mv   a1, s3
    jal  ra, cfg_set
    j    reply_ok

cmd_set_warm:
    li   s5, CFG_WARM
    j    set_threshold
cmd_set_hot:
    li   s5, CFG_HOT
    j    set_threshold
cmd_set_crit:
    li   s5, CFG_CRIT
    # fall through

# set_threshold: s5 = which threshold; commit DATA (raw, 1..254) only if
# Warm < Hot < Critical still holds with it.
set_threshold:
    beqz s3, reply_invalid
    li   t0, 255
    beq  s3, t0, reply_invalid
    mv   a6, s3                      # a6 = Warm candidate
    li   t0, CFG_WARM
    beq  s5, t0, _st_hot
    li   a0, CFG_WARM
    jal  ra, cfg_get
    mv   a6, a0
_st_hot:
    mv   a7, s3                      # a7 = Hot candidate
    li   t0, CFG_HOT
    beq  s5, t0, _st_crit
    li   a0, CFG_HOT
    jal  ra, cfg_get
    mv   a7, a0
_st_crit:
    mv   t3, s3                      # t3 = Critical candidate
    li   t0, CFG_CRIT
    beq  s5, t0, _st_check
    li   a0, CFG_CRIT
    jal  ra, cfg_get
    mv   t3, a0
_st_check:
    bgeu a6, a7, reply_invalid       # strict order: Warm < Hot < Critical
    bgeu a7, t3, reply_invalid
    mv   a0, s5
    j    _set_store

/* ---------------------------------------------------------------- FLIP_TEST */
# Built-in self-test of the protection: DATA bits 3:0 = protected word (0..8),
# bit 4 = flip two bits instead of one, bits 7:5 = 0.
cmd_flip:
    andi t0, s3, 0xE0
    bnez t0, reply_invalid
    andi t1, s3, 0x0F
    li   t0, CFG_LAST
    bltu t0, t1, reply_invalid
    slli t1, t1, 2
    add  t0, t1, s11
    lw   t1, ST_CFG(t0)
    li   t2, 0x40                    # position 6 (d2)
    andi t3, s3, 0x10
    beqz t3, _fl_apply
    li   t2, 0x840                   # positions 6 and 11 (d2, d6)
_fl_apply:
    xor  t1, t1, t2
    sw   t1, ST_CFG(t0)
    j    reply_ok

/* ---------------------------------------------------------------- STATUS */
# [flags][temperature raw][current raw][EPO trips]; flags: bits 1:0 class,
# 2 overload, 3 EPO latched, 4 leak now, 5 runaway, 6 temperature received, 7 config fault
cmd_status:
    bnez s3, reply_invalid
    lw   t0, ST_CLASS(s11)
    lw   t1, ST_OVERLOAD(s11)
    slli t1, t1, 2
    or   t0, t0, t1
    lw   t1, ST_EPO(s11)
    sltu t1, zero, t1                # any non-zero value = latched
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
    lw   t1, ST_CFG_FAULT(s11)
    andi t1, t1, CFG_SETTINGS_MASK
    sltu t1, zero, t1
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

/* ---------------------------------------------------------------- TRIP_INFO */
# [cause][temperature raw][current raw][EPO trips] of the trip that latched the
# EPO (kept after a reset, until the next trip). An unreadable byte is 0xFF.
cmd_trip_info:
    bnez s3, reply_invalid
    li   s5, CFG_REC_CAUSE
_ti_loop:
    mv   a0, s5
    jal  ra, cfg_get
    li   t0, 2
    bne  a1, t0, _ti_send
    li   a0, 0xFF
_ti_send:
    jal  ra, tx_byte
    addi s5, s5, 1
    li   t0, CFG_LAST
    bgeu t0, s5, _ti_loop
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

/* ---------------------------------------------------------------- protected words */
# cfg_get: a0 = index -> a0 = value, a1 = 0 clean / 1 corrected / 2 uncorrectable.
# A single error is corrected and the word rewritten (scrubbed). An
# uncorrectable word reads as 0 and sets its fault bit (counted once).
# Uses s6, s7, s8, a2, a3, a5, t0, t1, t4, t5, t6.
cfg_get:
    mv   s7, ra
    mv   s6, a0
    slli t0, a0, 2
    add  t0, t0, s11
    lw   a0, ST_CFG(t0)
    jal  ra, ecc_decode
    beqz a1, _cg_ret
    li   t0, 1
    bne  a1, t0, _cg_bad
    lw   t0, ST_ECC_CORR(s11)        # corrected: count (sat 255), scrub
    li   t1, 255
    bgeu t0, t1, _cg_scrub
    addi t0, t0, 1
    sw   t0, ST_ECC_CORR(s11)
_cg_scrub:
    mv   a5, a0
    jal  ra, ecc_encode
    slli t0, s6, 2
    add  t0, t0, s11
    sw   a0, ST_CFG(t0)
    mv   a0, a5
    li   a1, 1
    j    _cg_ret
_cg_bad:
    li   a0, 0                       # fail-safe value
    li   t0, 1
    sll  t0, t0, s6
    lw   t1, ST_CFG_FAULT(s11)
    and  t4, t1, t0
    bnez t4, _cg_ret                 # already known: not counted twice
    or   t1, t1, t0
    sw   t1, ST_CFG_FAULT(s11)
    lw   t0, ST_ECC_UNCORR(s11)
    li   t1, 255
    bgeu t0, t1, _cg_ret
    addi t0, t0, 1
    sw   t0, ST_ECC_UNCORR(s11)
_cg_ret:
    mv   ra, s7
    ret

# cfg_set: a0 = index, a1 = value: store encode(value), clear the fault bit.
# Uses s6, s7, s8, a2, a3, t0, t1, t5, t6.
cfg_set:
    mv   s7, ra
    mv   s6, a0
    mv   a0, a1
    jal  ra, ecc_encode
    slli t0, s6, 2
    add  t0, t0, s11
    sw   a0, ST_CFG(t0)
    li   t0, 1
    sll  t0, t0, s6
    xori t0, t0, -1
    lw   t1, ST_CFG_FAULT(s11)
    and  t1, t1, t0
    sw   t1, ST_CFG_FAULT(s11)
    mv   ra, s7
    ret

/* ---------------------------------------------------------------- outputs */
# epo_trip: a0 = cause. If the EPO is not latched yet: latch it (all ones, so
# no bit flip can unlatch it), drive the EPO pin at once, count the trip
# (sat 255) and then write the protected trip record. Uses a6, a7 and everything cfg_set uses.
epo_trip:
    lw   t0, ST_EPO(s11)
    bnez t0, _et_ret
    mv   a6, ra
    mv   a7, a0
    li   t0, -1
    sw   t0, ST_EPO(s11)
    lw   t0, GPIO_DATAOUT(s0)        # cut power first; the record comes after
    ori  t0, t0, PIN_EPO
    sw   t0, GPIO_DATAOUT(s0)
    lw   t0, ST_EPO_TRIPS(s11)
    li   t1, 255
    bgeu t0, t1, _et_record
    addi t0, t0, 1
    sw   t0, ST_EPO_TRIPS(s11)
_et_record:
    li   a0, CFG_REC_CAUSE
    mv   a1, a7
    jal  ra, cfg_set
    li   a0, CFG_REC_TEMP
    lw   a1, ST_LATEST_TEMP(s11)
    jal  ra, cfg_set
    li   a0, CFG_REC_CUR
    lw   a1, ST_LATEST_CURRENT(s11)
    jal  ra, cfg_set
    mv   ra, a6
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
# cause is gone: not Critical, no runaway on the latest reading, no leak, and
# no setting in fault.
check_inputs:
    mv   s9, ra
    lw   a4, GPIO_DATAIN(s0)         # a4 = pins (kept across the calls below)
    andi t0, a4, PIN_LEAK
    beqz t0, _ci_button
    lw   t0, ST_EPO(s11)
    bnez t0, _ci_button              # already latched
    li   a0, CAUSE_LEAK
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
    lw   t0, ST_CFG_FAULT(s11)
    andi t0, t0, CFG_SETTINGS_MASK
    bnez t0, _ci_ret                 # a setting is still in fault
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
