`timescale 1ns / 1ps

// Randomized full-duplex UART test at the real 115200 baud divisor.
//
//   * bus master  : acts like firmware -- polls CONTROL, sends bytes by a
//                   TXDATA write, TXDATA + TRANSMIT, or a TRANSMIT re-send,
//                   and drains received bytes (RXDATA, then write 0).
//   * TX monitor  : decodes every frame on o_Tx at bit centres and checks it
//                   against the queue of bytes the master started.
//   * RX sender   : independent external device with a random baud error
//                   (+/-2.5%), random idle gaps (including back-to-back
//                   frames) and ~10% framing errors that must be dropped.
module testbench();

    localparam [31:0] BASE    = 32'hF100_0000;
    localparam [31:0] TXDATA  = BASE + 32'h0;
    localparam [31:0] RXDATA  = BASE + 32'h4;
    localparam [31:0] CONTROL = BASE + 32'h8;

    localparam integer CLK_NS  = 10;
    localparam integer DIVISOR = 25_000_000 / 115_200;
    localparam real    BIT_NS  = DIVISOR * CLK_NS;

    localparam integer N_TX = 250;          // bytes the master sends
    localparam integer N_RX = 250;          // frames the external device sends

    reg         i_Clk = 0;
    reg         i_Rst = 1;
    reg  [31:0] i_Address = 0;
    reg         i_We = 0;
    reg         i_Oe = 0;
    reg  [31:0] i_Data = 0;
    wire [31:0] o_Data;
    wire        o_Tx;
    reg         rx_line = 1'b1;

    top ai45 (
        .i_Clk(i_Clk), .i_Rst(i_Rst),
        .i_Address(i_Address), .i_We(i_We), .i_Oe(i_Oe),
        .i_Data(i_Data), .o_Data(o_Data),
        .o_Tx(o_Tx), .i_Rx(rx_line)
    );

    always #(CLK_NS / 2) i_Clk = ~i_Clk;

    integer checks = 0;
    integer errors = 0;
    integer seed   = 32'h0C0FFEE5;

    task check(input cond, input [8*64-1:0] what, input [31:0] got, input [31:0] want);
        begin
            checks = checks + 1;
            if (!cond) begin
                errors = errors + 1;
                if (errors <= 20)
                    $display("  [FAIL] t=%0t %0s: got 0x%0h, expected 0x%0h", $time, what, got, want);
            end
        end
    endtask

    // ---------------- bus helpers ----------------
    reg [31:0] rd;

    task bus_write(input [31:0] addr, input [31:0] data);
        begin
            @(negedge i_Clk);
            i_Address = addr; i_Data = data; i_We = 1;
            @(negedge i_Clk);
            i_We = 0;
        end
    endtask

    task bus_read(input [31:0] addr, output [31:0] data);
        begin
            @(negedge i_Clk);
            i_Address = addr; i_Oe = 1;
            #1 data = o_Data;
            i_Oe = 0;
        end
    endtask

    // ---------------- reference queues ----------------
    reg [7:0] tx_q [0:1023];  integer tx_wr = 0, tx_rd = 0;
    reg [7:0] rx_q [0:1023];  integer rx_wr = 0, rx_rd = 0;

    // ---------------- TX monitor ----------------
    // Each concurrent process needs its own loop variable -- a shared one
    // gets clobbered while the other process is suspended in a delay.
    integer mk;
    reg [7:0] mon_b;
    reg       mon_start, mon_stop;
    integer   tx_frames = 0;

    initial begin
        @(negedge i_Rst);
        forever begin
            @(negedge o_Tx);
            #(BIT_NS / 2.0) mon_start = o_Tx;
            for (mk = 0; mk < 8; mk = mk + 1) begin #(BIT_NS) mon_b[mk] = o_Tx; end
            #(BIT_NS) mon_stop = o_Tx;
            tx_frames = tx_frames + 1;
            check(mon_start === 1'b0 && mon_stop === 1'b1, "TX frame start/stop bits",
                  {mon_start, mon_stop}, 2'b01);
            if (tx_rd == tx_wr) begin
                check(1'b0, "TX frame nobody asked for", mon_b, 0);
            end else begin
                check(mon_b === tx_q[tx_rd], "TX byte", mon_b, tx_q[tx_rd]);
                tx_rd = tx_rd + 1;
            end
        end
    end

    // ---------------- RX external sender ----------------
    // rx_stop_guard is high from the stop bit's start until the frame's
    // outcome is final. A firmware CONTROL write in that window can race the
    // hardware setting RXDONE (the register is plain RW), so the master
    // avoids it -- exactly what careful firmware has to do.
    reg     rx_stop_guard = 1'b0;
    reg     rx_sender_done = 1'b0;
    integer rx_bad = 0;
    real    bit_ns;
    reg [7:0] sb;
    reg       bad;
    integer   j, sk, gap;

    initial begin
        @(negedge i_Rst);
        repeat (50) @(posedge i_Clk);
        for (j = 0; j < N_RX; j = j + 1) begin
            // baud error in [-2.5%, +2.5%]
            bit_ns = BIT_NS * (1.0 + (($random(seed) % 251) / 10000.0));
            sb  = $random(seed);
            bad = (($random(seed) & 15) == 0) || (($random(seed) & 31) == 0);

            rx_line = 1'b0; #(bit_ns);
            for (sk = 0; sk < 8; sk = sk + 1) begin rx_line = sb[sk]; #(bit_ns); end
            // Queue the expected byte as the stop bit begins: the DUT raises
            // RXDONE at the stop bit's centre, before this frame's end.
            rx_stop_guard = 1'b1;
            if (bad) rx_bad = rx_bad + 1;
            else begin rx_q[rx_wr] = sb; rx_wr = rx_wr + 1; end
            rx_line = bad ? 1'b0 : 1'b1;  #(bit_ns);
            rx_line = 1'b1;

            // Idle gap 0..3 bits (0 = back-to-back). A bad frame needs at least
            // one idle bit, or its low stop would be indistinguishable from a
            // following start bit.
            gap = ($random(seed) & 32'h7fff_ffff) % 4;
            if (bad && gap == 0) gap = 1;
            #(gap * bit_ns + BIT_NS / 2.0);
            rx_stop_guard = 1'b0;
        end
        rx_sender_done = 1'b1;
    end

    // ---------------- bus master (firmware model) ----------------
    integer tx_issued = 0, rx_got = 0, ctrl_reads = 0, busy_writes = 0, loads_only = 0;

    // Waveform: first ~20 frames only (the full run is ~15x longer).
    initial begin #(BIT_NS * 10 * 20) $dumpoff; end

    // Watchdog: every frame costs at most ~14 bit times, so twice the total
    // is far past any legitimate finish.
    initial begin
        #(BIT_NS * 14 * (N_TX + N_RX) * 2);
        $display("tb_uart: watchdog expired (tx %0d/%0d, rx queue %0d..%0d)", tx_rd, N_TX, rx_rd, rx_wr);
        $display("tb_uart FAILED");
        $finish;
    end
    reg [7:0] last_txdata;
    reg [7:0] b;
    integer   r;

    initial begin
        $dumpfile("testbench.vcd");
        $dumpvars(0, testbench);
        last_txdata = 8'h00;

        repeat (3) @(posedge i_Clk);
        @(negedge i_Clk) i_Rst = 0;

        while (!(tx_issued == N_TX && rx_sender_done && tx_rd == tx_wr && rx_rd == rx_wr)) begin
            bus_read(CONTROL, rd);
            ctrl_reads = ctrl_reads + 1;
            check(rd[31:3] == 0, "CONTROL reserved bits", rd, rd & 32'h7);
            check(rd[0] == 1'b0, "CONTROL.TRANSMIT reads 0", rd[0], 0);

            // Receive path: drain before anything else, like the echo program.
            if (rd[1]) begin
                bus_read(RXDATA, rd);
                if (rx_rd == rx_wr) begin
                    check(1'b0, "RXDONE with no valid frame sent", rd, 0);
                end else begin
                    check(rd[7:0] === rx_q[rx_rd] && rd[31:8] == 0, "RX byte", rd, rx_q[rx_rd]);
                    rx_rd = rx_rd + 1;
                end
                rx_got = rx_got + 1;
                wait (!rx_stop_guard);
                bus_write(CONTROL, 32'h0);
            end
            else if (rd[2] && tx_issued < N_TX && !rx_stop_guard) begin
                // Transmitter idle: start one byte, three different ways --
                // or only load TXDATA, which must NOT send anything (the
                // monitor flags any frame nobody asked for).
                r = ($random(seed) & 32'h7fff_ffff) % 8;
                b = $random(seed);
                if (r < 4) begin                        // organizer's uart.s:
                    bus_write(TXDATA, {24'hFFFFFF, b}); //   TXDATA (upper bits ignored),
                    bus_read(CONTROL, rd);              //   then CONTROL |= TRANSMIT
                    bus_write(CONTROL, rd | 32'h1);     //   (read-modify-write)
                end else if (r < 6) begin               // TXDATA, then CONTROL = TRANSMIT
                    bus_write(TXDATA, b);
                    bus_write(CONTROL, 32'h1);
                end else if (r < 7) begin               // TRANSMIT re-sends TXDATA
                    bus_write(CONTROL, 32'h1);
                    b = last_txdata;
                end else begin                          // load only: no frame allowed
                    bus_write(TXDATA, b);
                    loads_only = loads_only + 1;
                end
                last_txdata = b;
                if (r < 7) begin
                    tx_q[tx_wr] = b;
                    tx_wr = tx_wr + 1;
                    tx_issued = tx_issued + 1;
                end

                // Sometimes rewrite TXDATA while the frame is in flight: it
                // must neither start a second frame nor corrupt this one.
                if ((($random(seed) & 7) == 0)) begin
                    repeat (DIVISOR * 2) @(posedge i_Clk);
                    b = $random(seed);
                    bus_write(TXDATA, b);
                    last_txdata = b;
                    busy_writes = busy_writes + 1;
                    bus_read(TXDATA, rd);
                    check(rd === {24'd0, b}, "TXDATA readback", rd, b);
                end
            end
            else begin
                repeat (($random(seed) & 32'h7fff_ffff) % 40) @(posedge i_Clk);
            end
        end

        // Let the last frame drain, then prove nothing further appears.
        repeat (DIVISOR * 24) @(posedge i_Clk);

        check(tx_issued == N_TX,     "bytes started",           tx_issued, N_TX);
        check(tx_frames == N_TX,     "frames seen on o_Tx",     tx_frames, N_TX);
        check(tx_rd == tx_wr,        "TX queue drained",        tx_wr - tx_rd, 0);
        check(rx_rd == rx_wr,        "RX queue drained",        rx_wr - rx_rd, 0);
        check(rx_got == N_RX - rx_bad, "good frames received",  rx_got, N_RX - rx_bad);
        check(o_Tx === 1'b1,         "tx_o idle at end",        o_Tx, 1);

        $display("tb_uart: %0d TXDATA-only loads sent nothing (as required)", loads_only);
        $display("tb_uart: sent %0d (%0d busy TXDATA rewrites), received %0d good + dropped %0d framing errors, %0d CONTROL polls",
                 tx_frames, busy_writes, rx_got, rx_bad, ctrl_reads);
        $display("tb_uart: %0d checks, %0d failures", checks, errors);
        if (errors == 0) $display("tb_uart PASSED");
        else             $display("tb_uart FAILED");
        $finish;
    end
endmodule
