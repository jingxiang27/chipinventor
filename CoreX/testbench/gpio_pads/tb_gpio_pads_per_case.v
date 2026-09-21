`timescale 1ns / 1ps

module testbench();

    reg  [7:0] i_Pins_Out = 0;
    reg  [7:0] i_Pins_Oe  = 0;
    wire [7:0] o_Pins_In;
    wire [7:0] pins_io;

    // External device on the board: drives a pin only where ext_en is 1.
    reg  [7:0] ext_en  = 0;
    reg  [7:0] ext_val = 0;
    genvar g;
    generate for (g = 0; g < 8; g = g + 1) begin : ext
        assign pins_io[g] = ext_en[g] ? ext_val[g] : 1'bz;
    end endgenerate

    top ai45 (
        .i_Pins_Out(i_Pins_Out), .i_Pins_Oe(i_Pins_Oe),
        .o_Pins_In(o_Pins_In), .pins_io(pins_io)
    );

    integer checks = 0, errors = 0, group_err, i, j;
    reg [7:0] want;
    reg [7:0] outs [0:3];

    task check8(input [7:0] got, input [7:0] exp, input [8*60-1:0] name);
        begin
            checks = checks + 1;
            if (got !== exp) begin
                errors = errors + 1; group_err = group_err + 1;
                if (errors <= 20)
                    $display("FAIL: %0s oe=%b out=%b ext_en=%b ext=%b: got %b, expected %b",
                             name, i_Pins_Oe, i_Pins_Out, ext_en, ext_val, got, exp);
            end
        end
    endtask

    task group_done(input [8*80-1:0] name);
        begin
            if (group_err == 0) $display("PASS: %0s", name);
            group_err = 0;
        end
    endtask

    // Per-pin model of a pad with two possible drivers.
    function [7:0] pad(input [7:0] oe, input [7:0] out, input [7:0] een, input [7:0] ev);
        integer b;
        begin
            for (b = 0; b < 8; b = b + 1)
                case ({oe[b], een[b]})
                    2'b00: pad[b] = 1'bz;
                    2'b10: pad[b] = out[b];
                    2'b01: pad[b] = ev[b];
                    2'b11: pad[b] = (out[b] == ev[b]) ? out[b] : 1'bx;
                endcase
        end
    endfunction

    initial begin
        $dumpfile("testbench.vcd");
        $dumpvars(0, testbench);
        $display("Starting GPIO_PADS Verification...");
        group_err = 0;
        outs[0] = 8'h00; outs[1] = 8'hFF; outs[2] = 8'hA5; outs[3] = 8'h5A;

        // Test 1: nothing drives -> every pin floats
        i_Pins_Oe = 0; i_Pins_Out = 8'hFF; ext_en = 0; #1;
        check8(pins_io, 8'hzz, "all inputs, undriven");
        group_done("Test 1 - All pins inputs and undriven: pins_io = zzzzzzzz (not 0)");

        // Test 2: all outputs
        i_Pins_Oe = 8'hFF;
        for (j = 0; j < 4; j = j + 1) begin
            i_Pins_Out = outs[j]; #1;
            check8(pins_io,   outs[j], "all outputs pin");
            check8(o_Pins_In, outs[j], "all outputs readback");
        end
        group_done("Test 2 - All pins outputs: pins_io and readback follow DATAOUT");

        // Test 3: all inputs, external device drives
        i_Pins_Oe = 0; i_Pins_Out = 8'hFF; ext_en = 8'hFF;
        for (j = 0; j < 4; j = j + 1) begin
            ext_val = outs[j]; #1;
            check8(pins_io,   outs[j], "all inputs pin");
            check8(o_Pins_In, outs[j], "all inputs readback");
        end
        ext_en = 0;
        group_done("Test 3 - All pins inputs: external value reaches o_Pins_In, DATAOUT ignored");

        // Test 4: the case the canvas Inout Pin gets wrong -- mixed directions
        i_Pins_Oe = 8'h0F; i_Pins_Out = 8'hFF; ext_en = 8'h00; #1;
        check8(pins_io, 8'bzzzz1111, "oe=0F out=FF");
        group_done("Test 4 - DATADIR=0x0F, DATAOUT=0xFF: pins_io = zzzz1111 (per-pin enable)");

        // Test 5: exhaustive -- every DATADIR value x 4 DATAOUT patterns, with
        // the external device driving exactly the input pins (no contention)
        for (i = 0; i < 256; i = i + 1)
            for (j = 0; j < 4; j = j + 1) begin
                i_Pins_Oe = i; i_Pins_Out = outs[j];
                ext_en = ~i[7:0]; ext_val = ~outs[j] ^ i[7:0];
                #1;
                want = pad(i_Pins_Oe, i_Pins_Out, ext_en, ext_val);
                check8(pins_io,   want, "exhaustive pin");
                check8(o_Pins_In, want, "exhaustive readback");
            end
        group_done("Test 5 - All 256 DATADIR values x 4 patterns: each pin independent");

        // Test 6: exhaustive -- every DATADIR value with NO external driver:
        // input pins must float, never be pulled to 0
        ext_en = 0;
        for (i = 0; i < 256; i = i + 1) begin
            i_Pins_Oe = i; i_Pins_Out = 8'hA5; #1;
            want = pad(i_Pins_Oe, i_Pins_Out, 8'h00, 8'h00);
            check8(pins_io, want, "floating inputs");
        end
        group_done("Test 6 - All 256 DATADIR values, no external driver: input pins stay z");

        // Test 7: contention (output pin also driven externally) is visible as
        // x on the pad -- GPIO's DATAIN freeze is what protects the core
        i_Pins_Oe = 8'hFF; i_Pins_Out = 8'h0F; ext_en = 8'hFF; ext_val = 8'h00; #1;
        check8(pins_io, 8'b0000xxxx, "contention");   // bits 3:0 disagree (1 vs 0)
        ext_en = 0;
        group_done("Test 7 - Contention on an output pin shows as x (agreeing bits stay valid)");

        $display("");
        if (errors == 0)
            $display("GPIO_PADS Verification Completed. All %0d checks passed with 0 errors!", checks);
        else
            $display("GPIO_PADS Verification FAILED: %0d of %0d checks failed.", errors, checks);
        $finish;
    end
endmodule
