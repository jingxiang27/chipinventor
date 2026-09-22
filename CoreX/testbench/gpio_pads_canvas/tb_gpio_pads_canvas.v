`timescale 1ns / 1ps

// Per-block test for GPIO_PADS through the canvas-friendly wrapper
// (modules/GPIO_PADS_CANVAS.v). Same coverage as tb_gpio_pads_per_case.v,
// but with no tristate in the testbench, so it also runs on ChipInventor:
// the external device is driven through i_Ext_En / i_Ext_Val and the pad
// state is read back from o_Pad_Value / o_Pad_Float / o_Pad_Conflict.
module testbench();

    reg  [7:0] i_Pins_Out = 0;
    reg  [7:0] i_Pins_Oe  = 0;
    reg  [7:0] i_Ext_En   = 0;
    reg  [7:0] i_Ext_Val  = 0;
    wire [7:0] o_Pins_In;
    wire [7:0] o_Pad_Value, o_Pad_Float, o_Pad_Conflict;

    top ai45 (
        .i_Pins_Out(i_Pins_Out), .i_Pins_Oe(i_Pins_Oe),
        .i_Ext_En(i_Ext_En), .i_Ext_Val(i_Ext_Val),
        .o_Pins_In(o_Pins_In),
        .o_Pad_Value(o_Pad_Value), .o_Pad_Float(o_Pad_Float),
        .o_Pad_Conflict(o_Pad_Conflict)
    );

    integer checks = 0, errors = 0, group_err = 0, i, j;
    reg [7:0] exp_val, exp_float, exp_conf, outs [0:3];

    task check8(input [7:0] got, input [7:0] exp, input [8*40-1:0] name);
        begin
            checks = checks + 1;
            if (got !== exp) begin
                errors = errors + 1; group_err = group_err + 1;
                if (errors <= 20)
                    $display("FAIL: %0s oe=%b out=%b ext_en=%b ext_val=%b: got %b, expected %b",
                             name, i_Pins_Oe, i_Pins_Out, i_Ext_En, i_Ext_Val, got, exp);
            end
        end
    endtask

    task group_done(input [8*80-1:0] name);
        begin
            if (group_err == 0) $display("PASS: %0s", name);
            group_err = 0;
        end
    endtask

    // Expected pad state, one pin at a time.
    task model(input [7:0] oe, input [7:0] out, input [7:0] een, input [7:0] ev);
        integer b;
        begin
            for (b = 0; b < 8; b = b + 1) begin
                exp_float[b] = (!oe[b] && !een[b]);
                exp_conf[b]  = (oe[b] && een[b] && (out[b] !== ev[b]));
                exp_val[b]   = exp_float[b] || exp_conf[b] ? 1'b0
                             : (oe[b] ? out[b] : ev[b]);
            end
        end
    endtask

    task apply_and_check(input [8*40-1:0] name);
        begin
            #1;
            model(i_Pins_Oe, i_Pins_Out, i_Ext_En, i_Ext_Val);
            check8(o_Pad_Float,    exp_float, name);
            check8(o_Pad_Conflict, exp_conf,  name);
            check8(o_Pad_Value,    exp_val,   name);
            // GPIO sees the pad: its own value where it drives, the board's
            // where it does not. Float/contention are not 0/1, so only the
            // well-defined pins are compared here.
            check8(o_Pins_In & ~(exp_float | exp_conf),
                   exp_val & ~(exp_float | exp_conf), name);
        end
    endtask

    initial begin
        $dumpfile("testbench.vcd");
        $dumpvars(0, testbench);
        $display("Starting GPIO_PADS (canvas wrapper) Verification...");
        outs[0] = 8'h00; outs[1] = 8'hFF; outs[2] = 8'hA5; outs[3] = 8'h5A;

        // Test 1: nobody drives -> every pin floats (not 0)
        i_Pins_Oe = 8'h00; i_Pins_Out = 8'hFF; i_Ext_En = 8'h00;
        apply_and_check("all inputs, undriven");
        check8(o_Pad_Float, 8'hFF, "all pins float");
        group_done("Test 1 - All pins inputs and undriven: all 8 float (not driven to 0)");

        // Test 2: all pins outputs
        i_Pins_Oe = 8'hFF;
        for (j = 0; j < 4; j = j + 1) begin
            i_Pins_Out = outs[j];
            apply_and_check("all outputs");
        end
        group_done("Test 2 - All pins outputs: pad and readback follow DATAOUT");

        // Test 3: all pins inputs, board drives
        i_Pins_Oe = 8'h00; i_Pins_Out = 8'hFF; i_Ext_En = 8'hFF;
        for (j = 0; j < 4; j = j + 1) begin
            i_Ext_Val = outs[j];
            apply_and_check("all inputs");
        end
        i_Ext_En = 8'h00;
        group_done("Test 3 - All pins inputs: board value reaches o_Pins_In, DATAOUT ignored");

        // Test 4: the case the built-in Inout Pin gets wrong
        i_Pins_Oe = 8'h0F; i_Pins_Out = 8'hFF; i_Ext_En = 8'h00;
        apply_and_check("oe=0F out=FF");
        check8(o_Pad_Value, 8'h0F, "pins 3:0 driven high");
        check8(o_Pad_Float, 8'hF0, "pins 7:4 float");
        group_done("Test 4 - DATADIR=0x0F, DATAOUT=0xFF: pins 3:0 high, 7:4 floating");

        // Test 5: exhaustive -- every DATADIR value x 4 patterns, board
        // driving exactly the input pins (no contention)
        for (i = 0; i < 256; i = i + 1)
            for (j = 0; j < 4; j = j + 1) begin
                i_Pins_Oe = i; i_Pins_Out = outs[j];
                i_Ext_En = ~i[7:0]; i_Ext_Val = ~outs[j] ^ i[7:0];
                apply_and_check("exhaustive");
            end
        group_done("Test 5 - All 256 DATADIR values x 4 patterns: each pin independent");

        // Test 6: exhaustive with no board driver -- input pins must float
        i_Ext_En = 8'h00;
        for (i = 0; i < 256; i = i + 1) begin
            i_Pins_Oe = i; i_Pins_Out = 8'hA5;
            apply_and_check("floating inputs");
            check8(o_Pad_Float, ~i[7:0], "input pins float");
        end
        group_done("Test 6 - All 256 DATADIR values, no board driver: every input pin floats");

        // Test 7: contention on an output pin
        i_Pins_Oe = 8'hFF; i_Pins_Out = 8'h0F; i_Ext_En = 8'hFF; i_Ext_Val = 8'h00;
        apply_and_check("contention");
        check8(o_Pad_Conflict, 8'h0F, "pins 3:0 conflict");
        check8(o_Pad_Value,    8'h00, "pins 7:4 agree on 0");
        group_done("Test 7 - Chip and board disagree on pins 3:0: conflict flagged, 7:4 still valid");

        $display("");
        if (errors == 0)
            $display("GPIO_PADS_CANVAS Verification Completed. All %0d checks passed with 0 errors!", checks);
        else
            $display("GPIO_PADS_CANVAS Verification FAILED: %0d of %0d checks failed.", errors, checks);
        $finish;
    end
endmodule
