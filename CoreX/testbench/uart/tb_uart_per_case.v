`timescale 1ns / 1ps

module testbench();

    localparam [31:0] BASE    = 32'hF100_0000;
    localparam [31:0] TXDATA  = BASE + 32'h0;
    localparam [31:0] RXDATA  = BASE + 32'h4;
    localparam [31:0] CONTROL = BASE + 32'h8;

    // Real divisor: 25 MHz / 115200 = 217 clocks per bit, 10 ns clock.
    localparam integer CLK_NS  = 10;
    localparam integer DIVISOR = 25_000_000 / 115_200;
    localparam real    BIT_NS  = DIVISOR * CLK_NS;

    reg         i_Clk = 0;
    reg         i_Rst = 1;
    reg  [31:0] i_Address = 0;
    reg         i_We = 0;
    reg         i_Oe = 0;
    reg  [31:0] i_Data = 0;
    wire [31:0] o_Data;
    wire        o_Tx;

    reg  rx_line  = 1'b1;     // external transmitter, idles high
    reg  loopback = 1'b0;     // 1: tie o_Tx straight back into i_Rx
    wire rx_in    = loopback ? o_Tx : rx_line;

    top ai45 (
        .i_Clk(i_Clk), .i_Rst(i_Rst),
        .i_Address(i_Address), .i_We(i_We), .i_Oe(i_Oe),
        .i_Data(i_Data), .o_Data(o_Data),
        .o_Tx(o_Tx), .i_Rx(rx_in)
    );

    always #(CLK_NS / 2) i_Clk = ~i_Clk;

    integer checks = 0;
    integer errors = 0;
    reg [31:0] rd;
    reg [7:0]  rb;
    reg        ok;
    realtime   t0;

    task check32(input [31:0] got, input [31:0] want, input [8*80-1:0] name);
        begin
            checks = checks + 1;
            if (got !== want) begin
                errors = errors + 1;
                $display("FAIL: %0s (got 0x%08h, expected 0x%08h)", name, got, want);
            end else
                $display("PASS: %0s (0x%08h)", name, got);
        end
    endtask

    task check1(input got, input want, input [8*80-1:0] name);
        begin
            checks = checks + 1;
            if (got !== want) begin
                errors = errors + 1;
                $display("FAIL: %0s (got %b, expected %b)", name, got, want);
            end else
                $display("PASS: %0s (%b)", name, got);
        end
    endtask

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

    task do_reset;
        begin
            i_Rst = 1; loopback = 0; rx_line = 1;
            repeat (3) @(posedge i_Clk);
            @(negedge i_Clk);
            i_Rst = 0;
        end
    endtask

    // External transmitter: one 8-N-1 frame, LSB first. stop_level=0 makes a
    // framing error; bit_ns lets the sender run fast or slow on purpose.
    task ext_send(input [7:0] b, input real bit_ns, input stop_level);
        integer k;
        begin
            rx_line = 1'b0; #(bit_ns);
            for (k = 0; k < 8; k = k + 1) begin rx_line = b[k]; #(bit_ns); end
            rx_line = stop_level; #(bit_ns);
            rx_line = 1'b1;
        end
    endtask

    // External receiver: waits for a start edge on o_Tx, then samples every
    // bit at its centre. ok = a real frame arrived with start 0 and stop 1.
    task ext_recv(output [7:0] b, output ok);
        integer k, waited;
        reg st, sp;
        begin
            ok = 1'b0; b = 8'hxx; waited = 0;
            while (o_Tx !== 1'b0 && waited < 4 * 10 * DIVISOR) begin
                @(posedge i_Clk); waited = waited + 1;
            end
            if (o_Tx === 1'b0) begin
                #(BIT_NS / 2.0) st = o_Tx;
                for (k = 0; k < 8; k = k + 1) begin #(BIT_NS) b[k] = o_Tx; end
                #(BIT_NS) sp = o_Tx;
                ok = (st === 1'b0) && (sp === 1'b1);
                #(BIT_NS / 2.0);
            end
        end
    endtask

    // Line must stay idle (high) for dur_ns: proves no extra frame was sent.
    task expect_idle(input real dur_ns, input [8*80-1:0] name);
        reg seen_low;
        realtime t_end;
        begin
            seen_low = 1'b0;
            t_end = $realtime + dur_ns;
            while ($realtime < t_end) begin
                @(posedge i_Clk);
                if (o_Tx !== 1'b1) seen_low = 1'b1;
            end
            check1(seen_low, 1'b0, name);
        end
    endtask

    task wait_rxdone(output ok);
        integer n;
        begin
            ok = 1'b0;
            for (n = 0; n < 400 && !ok; n = n + 1) begin
                bus_read(CONTROL, rd);
                if (rd[1]) ok = 1'b1;
                else repeat (DIVISOR / 4) @(posedge i_Clk);
            end
        end
    endtask

    // Sends a clock-aligned 0x5E frame while counting falling clock edges.
    // wr_at < 0 : calibration -- poll CONTROL every cycle, record in n_set the
    //             first edge at which RXDONE reads 1.
    // wr_at >= 0: write CONTROL = 0 on edge wr_at (sampled by the next rising
    //             edge), then return RXDONE as read on the following edge.
    integer n_set = 0;
    task collide_run(input integer wr_at, output res);
        integer n;
        reg done;
        begin
            bus_write(CONTROL, 32'h0);
            repeat (DIVISOR) @(posedge i_Clk);
            res = 1'bx; done = 1'b0; n = 0;
            @(posedge i_Clk); #1;
            fork
                ext_send(8'h5E, BIT_NS, 1'b1);
                while (!done) begin
                    @(negedge i_Clk);
                    if (wr_at < 0) begin
                        i_Address = CONTROL; i_Oe = 1;
                        #1 if (o_Data[1]) begin n_set = n; done = 1'b1; end
                        i_Oe = 0;
                    end else if (n == wr_at) begin
                        i_Address = CONTROL; i_Data = 32'h0; i_We = 1;
                    end else if (n == wr_at + 1) begin
                        i_We = 0; i_Oe = 1;
                        #1 res = o_Data[1];
                        i_Oe = 0; done = 1'b1;
                    end
                    n = n + 1;
                    if (n > 20 * DIVISOR) done = 1'b1;   // safety net
                end
            join
            #(BIT_NS);
        end
    endtask

    initial begin
        $dumpfile("testbench.vcd");
        $dumpvars(0, testbench);
        $display("Starting UART Verification (divisor %0d, bit period %0.0f ns)...", DIVISOR, BIT_NS);

        // -------------------------------------------------------------
        // Test 1: reset state
        // -------------------------------------------------------------
        do_reset;
        bus_read(CONTROL, rd);
        check32(rd, 32'h4, "Test 1a - Reset CONTROL: TXDONE=1 (ready), RXDONE=0, TRANSMIT=0");
        bus_read(RXDATA, rd);
        check32(rd, 32'h0, "Test 1b - Reset RXDATA = 0");
        check1(o_Tx, 1'b1, "Test 1c - tx_o idles high");

        // -------------------------------------------------------------
        // Test 2: writing TXDATA only loads the byte; setting TRANSMIT sends
        // it (guide 2.2.1 -- the lecture rules out auto-send on a TXDATA write)
        // -------------------------------------------------------------
        bus_write(TXDATA, 32'h5A);
        expect_idle(BIT_NS * 12, "Test 2a - TXDATA write alone starts no frame");
        bus_read(CONTROL, rd);
        check1(rd[2], 1'b1, "Test 2b - TXDONE still 1 (nothing started)");
        fork
            bus_write(CONTROL, 32'h1);
            ext_recv(rb, ok);
            begin
                #(BIT_NS * 4);
                bus_read(CONTROL, rd);
                check1(rd[2], 1'b0, "Test 2c - TXDONE = 0 while the frame is on the wire");
            end
        join
        check1(ok, 1'b1, "Test 2d - TRANSMIT: frame has start bit 0 and stop bit 1");
        check32(rb, 32'h5A, "Test 2e - received byte 0x5A");
        bus_read(CONTROL, rd);
        check1(rd[2], 1'b1, "Test 2f - TXDONE = 1 after the frame completes");

        // -------------------------------------------------------------
        // Test 3: TXDATA is read/write
        // -------------------------------------------------------------
        bus_read(TXDATA, rd);
        check32(rd, 32'h5A, "Test 3 - TXDATA reads back 0x5A");

        // -------------------------------------------------------------
        // Test 4: setting TRANSMIT sends the byte held in TXDATA
        // -------------------------------------------------------------
        fork
            bus_write(CONTROL, 32'h1);
            ext_recv(rb, ok);
            begin
                repeat (3) @(posedge i_Clk);
                bus_read(CONTROL, rd);
                check1(rd[0], 1'b0, "Test 4a - TRANSMIT reads 0 (self-cleared after the write)");
            end
        join
        check1(ok, 1'b1, "Test 4b - TRANSMIT produced a valid frame");
        check32(rb, 32'h5A, "Test 4c - TRANSMIT re-sent TXDATA 0x5A");

        // -------------------------------------------------------------
        // Test 5: spec-style TXDATA then TRANSMIT sends exactly one byte
        // -------------------------------------------------------------
        fork
            begin
                bus_write(TXDATA, 32'h3C);
                bus_write(CONTROL, 32'h1);
            end
            ext_recv(rb, ok);
        join
        check32(rb, 32'h3C, "Test 5a - TXDATA + TRANSMIT delivered 0x3C");
        expect_idle(BIT_NS * 20, "Test 5b - no duplicate frame (line idle for 2 frame times)");

        // -------------------------------------------------------------
        // Test 6: bit period is exactly 217 clocks (115200 baud @ 25 MHz)
        // -------------------------------------------------------------
        bus_write(TXDATA, 32'h01);          // start bit 0, then data bit 0 = 1
        bus_write(CONTROL, 32'h1);
        @(negedge o_Tx); t0 = $realtime;
        @(posedge o_Tx);
        check32($rtoi($realtime - t0), $rtoi(BIT_NS), "Test 6 - start bit lasts exactly one bit period (ns)");
        #(BIT_NS * 10);                     // let the frame finish

        // -------------------------------------------------------------
        // Test 7: receive a byte -> RXDONE set, RXDATA holds it
        // -------------------------------------------------------------
        ext_send(8'hC3, BIT_NS, 1'b1);
        wait_rxdone(ok);
        check1(ok, 1'b1, "Test 7a - RXDONE set after reception");
        bus_read(RXDATA, rd);
        check32(rd, 32'hC3, "Test 7b - RXDATA = 0xC3");

        // -------------------------------------------------------------
        // Test 8: writing 0 to CONTROL clears RXDONE only (guide §2.3.2)
        // -------------------------------------------------------------
        bus_write(CONTROL, 32'h0);
        bus_read(CONTROL, rd);
        check1(rd[1], 1'b0, "Test 8a - RXDONE cleared by writing 0");
        check1(rd[2], 1'b1, "Test 8b - TXDONE unaffected by the write");
        bus_read(RXDATA, rd);
        check32(rd, 32'hC3, "Test 8c - RXDATA retained after clearing RXDONE");

        // -------------------------------------------------------------
        // Test 9: RXDATA is read-only
        // -------------------------------------------------------------
        bus_write(RXDATA, 32'hFF);
        bus_read(RXDATA, rd);
        check32(rd, 32'hC3, "Test 9 - write to RXDATA ignored");

        // -------------------------------------------------------------
        // Test 10: full duplex -- transmit and receive at the same time
        // -------------------------------------------------------------
        fork
            ext_send(8'h96, BIT_NS, 1'b1);
            begin bus_write(TXDATA, 32'h69); bus_write(CONTROL, 32'h1); end
            ext_recv(rb, ok);
        join
        check32(rb, 32'h69, "Test 10a - transmitted 0x69 while receiving");
        wait_rxdone(ok);
        bus_read(RXDATA, rd);
        check32(rd, 32'h96, "Test 10b - received 0x96 while transmitting");
        bus_write(CONTROL, 32'h0);

        // -------------------------------------------------------------
        // Test 11: loopback -- our transmitter feeds our own receiver
        // -------------------------------------------------------------
        loopback = 1;
        bus_write(TXDATA, 32'hA7);
        bus_write(CONTROL, 32'h1);
        wait_rxdone(ok);
        check1(ok, 1'b1, "Test 11a - loopback frame received");
        bus_read(RXDATA, rd);
        check32(rd, 32'hA7, "Test 11b - loopback RXDATA = TXDATA 0xA7");
        loopback = 0;
        bus_write(CONTROL, 32'h0);

        // -------------------------------------------------------------
        // Test 12: centre sampling tolerates a sender running +/-3% off
        // -------------------------------------------------------------
        ext_send(8'h3C, BIT_NS * 1.03, 1'b1);
        wait_rxdone(ok);
        bus_read(RXDATA, rd);
        check32(rd, 32'h3C, "Test 12a - sender 3% slow: 0x3C received");
        bus_write(CONTROL, 32'h0);
        ext_send(8'hC3, BIT_NS * 0.97, 1'b1);
        wait_rxdone(ok);
        bus_read(RXDATA, rd);
        check32(rd, 32'hC3, "Test 12b - sender 3% fast: 0xC3 received");
        bus_write(CONTROL, 32'h0);

        // -------------------------------------------------------------
        // Test 13: framing error is dropped and the receiver recovers
        // -------------------------------------------------------------
        ext_send(8'hE7, BIT_NS, 1'b0);          // stop bit 0
        rx_line = 1'b0; #(BIT_NS * 2);          // line held low (break)...
        rx_line = 1'b1; #(BIT_NS * 2);          // ...then back to idle
        bus_read(CONTROL, rd);
        check1(rd[1], 1'b0, "Test 13a - bad stop bit: RXDONE not set");
        bus_read(RXDATA, rd);
        check32(rd, 32'hC3, "Test 13b - bad frame did not overwrite RXDATA");
        ext_send(8'h81, BIT_NS, 1'b1);
        wait_rxdone(ok);
        bus_read(RXDATA, rd);
        check32(rd, 32'h81, "Test 13c - next valid byte 0x81 received (resynchronized)");
        bus_write(CONTROL, 32'h0);

        // -------------------------------------------------------------
        // Test 14: a glitch shorter than half a bit is not a start bit
        // -------------------------------------------------------------
        rx_line = 1'b0; #(BIT_NS / 4.0);
        rx_line = 1'b1; #(BIT_NS * 12);
        bus_read(CONTROL, rd);
        check1(rd[1], 1'b0, "Test 14a - quarter-bit glitch ignored");
        ext_send(8'h42, BIT_NS, 1'b1);
        wait_rxdone(ok);
        bus_read(RXDATA, rd);
        check32(rd, 32'h42, "Test 14b - byte after the glitch received 0x42");
        bus_write(CONTROL, 32'h0);

        // -------------------------------------------------------------
        // Test 15: reserved offset reads 0 and a write there sends nothing
        // -------------------------------------------------------------
        bus_read(BASE + 32'hC, rd);
        check32(rd, 32'h0, "Test 15a - reserved offset 0xC reads 0");
        bus_write(BASE + 32'hC, 32'hFFFFFFFF);
        expect_idle(BIT_NS * 12, "Test 15b - write to reserved offset starts no frame");

        // -------------------------------------------------------------
        // Test 16: o_Data stays 0 unless the decoder asserts i_Oe
        // -------------------------------------------------------------
        @(negedge i_Clk);
        i_Oe = 0;
        i_Address = RXDATA;  #1 check32(o_Data, 32'h0, "Test 16a - RXDATA not driven while i_Oe = 0");
        i_Address = CONTROL; #1 check32(o_Data, 32'h0, "Test 16b - CONTROL not driven while i_Oe = 0");

        // -------------------------------------------------------------
        // Test 17: software clear vs. hardware set in the same cycle.
        // RXDONE is plain RW, so a "write 0" landing on the exact clock
        // edge where a byte completes must not lose that byte.
        // Calibrate: find the edge where RXDONE rises for a clock-aligned
        // frame. Replay the identical frame twice, writing 0 on that edge
        // (hardware must win -> 1), then one edge later (software clears
        // a flag it could have seen -> 0). The second case proves the
        // replay really hit the boundary rather than an earlier cycle.
        // -------------------------------------------------------------
        collide_run(-1, rd[0]);                 // calibration run, sets n_set
        check1(n_set > 100, 1'b1, "Test 17a - calibration found the RXDONE edge");
        collide_run(n_set - 1, rd[0]);
        check1(rd[0], 1'b1, "Test 17b - clear on the same edge as completion: byte kept");
        collide_run(n_set, rd[0]);
        check1(rd[0], 1'b0, "Test 17c - clear one edge later: RXDONE cleared (alignment proven)");

        // -------------------------------------------------------------
        // Test 18: reset in the middle of a frame returns the line to idle
        // -------------------------------------------------------------
        bus_write(TXDATA, 32'h00);              // data bits all low
        bus_write(CONTROL, 32'h1);
        #(BIT_NS * 3);
        check1(o_Tx, 1'b0, "Test 18a - mid-frame, line is low");
        do_reset;
        check1(o_Tx, 1'b1, "Test 18b - reset returns tx_o to idle high");
        bus_read(CONTROL, rd);
        check32(rd, 32'h4, "Test 18c - reset restores CONTROL to 0x4");

        $display("");
        if (errors == 0)
            $display("UART Verification Completed. All %0d checks passed with 0 errors!", checks);
        else
            $display("UART Verification FAILED: %0d of %0d checks failed.", errors, checks);
        $finish;
    end
endmodule
