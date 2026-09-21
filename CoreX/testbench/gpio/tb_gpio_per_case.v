`timescale 1ns / 1ps

module testbench();

    localparam [31:0] BASE    = 32'hF000_0000;
    localparam [31:0] DATAOUT = BASE + 32'h0;
    localparam [31:0] DATAIN  = BASE + 32'h4;
    localparam [31:0] DATADIR = BASE + 32'h8;

    reg         i_Clk = 0;
    reg         i_Rst = 1;
    reg  [31:0] i_Address = 0;
    reg         i_We = 0;
    reg         i_Oe = 0;
    reg  [31:0] i_Data = 0;
    wire [31:0] o_Data;
    wire [7:0]  o_Pins_Out;
    wire [7:0]  o_Pins_Oe;
    wire [7:0]  pins_io;

    // External device driving the pads (ext_en[i]=1 means it drives pin i).
    reg  [7:0]  ext_en  = 8'h00;
    reg  [7:0]  ext_val = 8'h00;

    top ai45 (
        .i_Clk(i_Clk), .i_Rst(i_Rst),
        .i_Address(i_Address), .i_We(i_We), .i_Oe(i_Oe),
        .i_Data(i_Data), .o_Data(o_Data),
        .o_Pins_Out(o_Pins_Out), .o_Pins_Oe(o_Pins_Oe),
        .i_Pins_In(pins_io)
    );

    // Pad model matching ChipInventor's INOUT primitive:
    //   assign pin = C ? D : 1'bZ;  and the raw net is read back.
    // Both sides driving the same pin resolve to x -- that is contention.
    genvar g;
    generate
        for (g = 0; g < 8; g = g + 1) begin : g_pad
            assign pins_io[g] = o_Pins_Oe[g] ? o_Pins_Out[g] : 1'bz;
            assign pins_io[g] = ext_en[g]    ? ext_val[g]    : 1'bz;
        end
    endgenerate

    always #5 i_Clk = ~i_Clk;

    integer checks = 0;
    integer errors = 0;
    reg [31:0] rd;

    task check32(input [31:0] got, input [31:0] want, input [8*72-1:0] name);
        begin
            checks = checks + 1;
            if (got !== want) begin
                errors = errors + 1;
                $display("FAIL: %0s (got 0x%08h, expected 0x%08h)", name, got, want);
            end else
                $display("PASS: %0s (0x%08h)", name, got);
        end
    endtask

    task check8(input [7:0] got, input [7:0] want, input [8*72-1:0] name);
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

    // Pin -> DATAIN latency: 2 synchronizer flops + the DATAIN register.
    task settle_inputs;
        begin
            repeat (3) @(posedge i_Clk);
            @(negedge i_Clk);
        end
    endtask

    task do_reset(input [7:0] drive);
        begin
            ext_en = 8'hFF; ext_val = drive;   // inputs never float during reset
            i_Rst = 1;
            repeat (2) @(posedge i_Clk);
            @(negedge i_Clk);
            i_Rst = 0;
            settle_inputs;
        end
    endtask

    initial begin
        $dumpfile("testbench.vcd");
        $dumpvars(0, testbench);
        $display("Starting GPIO Verification...");

        // -------------------------------------------------------------
        // Test 1: reset state -- all registers 0, every pin an input
        // -------------------------------------------------------------
        do_reset(8'h00);
        bus_read(DATAOUT, rd); check32(rd, 32'h0, "Test 1a - Reset DATAOUT = 0");
        bus_read(DATADIR, rd); check32(rd, 32'h0, "Test 1b - Reset DATADIR = 0 (all inputs)");
        check8(o_Pins_Oe, 8'h00, "Test 1c - Reset drives no pins (all output enables low)");

        // -------------------------------------------------------------
        // Test 2: DATAOUT is read/write, but drives nothing while DATADIR=0
        // -------------------------------------------------------------
        do_reset(8'h00);
        ext_en = 8'h00;                        // release the pads
        bus_write(DATAOUT, 32'hA5);
        bus_read(DATAOUT, rd); check32(rd, 32'hA5, "Test 2a - DATAOUT write/read back 0xA5");
        check8(pins_io, 8'bzzzzzzzz, "Test 2b - Pins stay high-Z while DATADIR = 0");

        // -------------------------------------------------------------
        // Test 3: output mode -- DATADIR=1 drives DATAOUT onto the pins
        // -------------------------------------------------------------
        bus_write(DATADIR, 32'hFF);
        #1 check8(pins_io, 8'hA5, "Test 3 - DATADIR = 0xFF drives 0xA5 onto pins_io");

        // -------------------------------------------------------------
        // Test 4: input mode -- DATAIN reflects the externally driven level
        // -------------------------------------------------------------
        do_reset(8'h00);
        ext_val = 8'h3C;
        settle_inputs;
        bus_read(DATAIN, rd); check32(rd, 32'h3C, "Test 4 - DATAIN reads external 0x3C");

        // -------------------------------------------------------------
        // Test 5: mixed direction -- low nibble output, high nibble input
        // -------------------------------------------------------------
        do_reset(8'h00);
        bus_write(DATAOUT, 32'h05);
        ext_en = 8'hF0; ext_val = 8'hA0;       // external drives the high nibble only
        bus_write(DATADIR, 32'h0F);
        settle_inputs;
        check8(pins_io, 8'hA5, "Test 5a - pins_io = {ext 0xA, DATAOUT 0x5}");
        bus_read(DATAIN, rd);
        check32(rd[7:4], 4'hA, "Test 5b - DATAIN[7:4] samples the input pins");

        // -------------------------------------------------------------
        // Test 6: guide §1.3.1 -- DATAIN is isolated from a pin in output mode
        // -------------------------------------------------------------
        do_reset(8'h01);                       // pin 0 is an input reading 1
        bus_read(DATAIN, rd); check32(rd[0], 1'b1, "Test 6a - pin 0 as input: DATAIN[0] = 1");
        bus_write(DATAOUT, 32'h00);            // will drive 0 once pin 0 is an output
        bus_write(DATADIR, 32'h01);
        ext_en = 8'hFE;                        // external lets go of pin 0
        settle_inputs;
        check8(pins_io[0], 1'b0, "Test 6b - pin 0 now driven to 0 (readback net = 0)");
        bus_read(DATAIN, rd);
        check32(rd[0], 1'b1, "Test 6c - DATAIN[0] held at 1, not its own driven 0");

        // -------------------------------------------------------------
        // Test 7: bus contention -- pad goes x, but DATAIN is protected
        // -------------------------------------------------------------
        do_reset(8'h00);
        bus_read(DATAIN, rd);                  // DATAIN[3] = 0 before contention
        bus_write(DATAOUT, 32'h08);            // drive pin 3 high...
        bus_write(DATADIR, 32'h08);
        ext_en = 8'hFF; ext_val = 8'h00;       // ...while the external device drives it low
        settle_inputs;
        check8(pins_io[3], 1'bx, "Test 7a - contention on pin 3 is visible as x on the pad");
        bus_read(DATAIN, rd);
        check32(rd[3], 1'b0, "Test 7b - DATAIN[3] not corrupted by the contended pad");

        // -------------------------------------------------------------
        // Test 8: DATAIN is read-only
        // -------------------------------------------------------------
        do_reset(8'h5A);
        bus_write(DATAIN, 32'hFF);
        bus_read(DATAIN, rd);  check32(rd, 32'h5A, "Test 8a - write to DATAIN ignored");
        bus_read(DATAOUT, rd); check32(rd, 32'h00, "Test 8b - DATAIN write did not leak into DATAOUT");
        bus_read(DATADIR, rd); check32(rd, 32'h00, "Test 8c - DATAIN write did not leak into DATADIR");

        // -------------------------------------------------------------
        // Test 9: reserved bits [31:8] read as 0
        // -------------------------------------------------------------
        do_reset(8'h00);
        bus_write(DATAOUT, 32'hFFFF_FF5A);
        bus_read(DATAOUT, rd); check32(rd, 32'h5A, "Test 9 - bits [31:8] reserved, read as 0");

        // -------------------------------------------------------------
        // Test 10: the two lower address bits are ignored
        // -------------------------------------------------------------
        do_reset(8'h00);
        bus_write(BASE + 32'h3, 32'h77);       // offset 0x3 -> DATAOUT
        bus_read(DATAOUT, rd); check32(rd, 32'h77, "Test 10a - write to 0xF0000003 lands in DATAOUT");
        bus_write(BASE + 32'hA, 32'h0F);       // offset 0xA -> DATADIR
        bus_read(DATADIR, rd); check32(rd, 32'h0F, "Test 10b - write to 0xF000000A lands in DATADIR");

        // -------------------------------------------------------------
        // Test 11: reserved offsets read 0 and ignore writes (no aliasing)
        // -------------------------------------------------------------
        do_reset(8'h00);
        bus_write(BASE + 32'hC,   32'hFF);
        bus_write(BASE + 32'h100, 32'hFF);     // would alias onto DATAOUT if only [3:2] decoded
        bus_read(BASE + 32'hC, rd);   check32(rd, 32'h0, "Test 11a - reserved offset 0xC reads 0");
        bus_read(DATAOUT, rd);        check32(rd, 32'h0, "Test 11b - reserved writes left DATAOUT alone");
        bus_read(DATADIR, rd);        check32(rd, 32'h0, "Test 11c - reserved writes left DATADIR alone");

        // -------------------------------------------------------------
        // Test 12: nothing is written unless i_We is asserted
        // -------------------------------------------------------------
        do_reset(8'h00);
        @(negedge i_Clk); i_Address = DATAOUT; i_Data = 32'hEE; i_We = 0;
        repeat (3) @(posedge i_Clk);
        bus_read(DATAOUT, rd); check32(rd, 32'h0, "Test 12 - no write without i_We");

        // -------------------------------------------------------------
        // Test 13: input path latency is exactly 3 clocks (2-flop synchronizer)
        // -------------------------------------------------------------
        do_reset(8'h00);
        @(negedge i_Clk); ext_val = 8'hC3;
        repeat (2) @(posedge i_Clk);
        #1 i_Address = DATAIN; i_Oe = 1;
        #1 check32(o_Data, 32'h00, "Test 13a - DATAIN unchanged after 2 clocks");
        @(posedge i_Clk);
        #1 check32(o_Data, 32'hC3, "Test 13b - DATAIN updated on the 3rd clock");
        i_Oe = 0;

        // -------------------------------------------------------------
        // Test 14: mid-run reset clears registers and releases the pins
        // -------------------------------------------------------------
        do_reset(8'h00);
        ext_en = 8'h00;
        bus_write(DATAOUT, 32'hFF);
        bus_write(DATADIR, 32'hFF);
        @(negedge i_Clk); i_Rst = 1;
        @(negedge i_Clk); i_Rst = 0;
        #1 check8(o_Pins_Oe, 8'h00, "Test 14a - reset releases every pin");
        bus_read(DATAOUT, rd); check32(rd, 32'h0, "Test 14b - reset clears DATAOUT");

        $display("");
        if (errors == 0)
            $display("GPIO Verification Completed. All %0d checks passed with 0 errors!", checks);
        else
            $display("GPIO Verification FAILED: %0d of %0d checks failed.", errors, checks);
        $finish;
    end
endmodule
