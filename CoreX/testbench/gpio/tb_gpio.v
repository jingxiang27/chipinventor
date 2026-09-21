`timescale 1ns / 1ps

// Randomized GPIO regression against a cycle-accurate reference model.
// The external device only drives pins GPIO has configured as inputs, so no
// pin ever floats or contends: any x/z seen anywhere is a real bug.
module testbench();

    localparam [31:0] BASE = 32'hF000_0000;
    localparam integer CYCLES = 20000;

    reg         i_Clk = 0;
    reg         i_Rst = 1;
    reg  [31:0] i_Address = BASE;
    reg         i_We = 0;
    reg         i_Oe = 0;
    reg  [31:0] i_Data = 0;
    wire [31:0] o_Data;
    wire [7:0]  o_Pins_Out;
    wire [7:0]  o_Pins_Oe;
    wire [7:0]  pins_io;
    reg  [7:0]  ext_val = 0;

    top ai45 (
        .i_Clk(i_Clk), .i_Rst(i_Rst),
        .i_Address(i_Address), .i_We(i_We), .i_Oe(i_Oe),
        .i_Data(i_Data), .o_Data(o_Data),
        .o_Pins_Out(o_Pins_Out), .o_Pins_Oe(o_Pins_Oe),
        .i_Pins_In(pins_io)
    );

    // Reference model state
    reg [7:0] m_out, m_dir, m_in, m_s1, m_s2;

    genvar g;
    generate
        for (g = 0; g < 8; g = g + 1) begin : g_pad
            assign pins_io[g] = o_Pins_Oe[g] ? o_Pins_Out[g] : 1'bz;
            assign pins_io[g] = m_dir[g]     ? 1'bz          : ext_val[g];
        end
    endgenerate

    always #5 i_Clk = ~i_Clk;

    integer checks = 0, fails = 0, cyc, i;
    reg [31:0] want;

    // Spec semantics, written per bit: in output mode the input buffer is
    // isolated and DATAIN holds; in input mode DATAIN takes the synchronized pin.
    always @(posedge i_Clk) begin
        if (i_Rst) begin
            m_out <= 0; m_dir <= 0; m_in <= 0; m_s1 <= 0; m_s2 <= 0;
        end else begin
            m_s1 <= pins_io;
            m_s2 <= m_s1;
            for (i = 0; i < 8; i = i + 1)
                if (!m_dir[i]) m_in[i] <= m_s2[i];
            if (i_We && i_Address[11:2] == 10'd0) m_out <= i_Data[7:0];
            if (i_We && i_Address[11:2] == 10'd2) m_dir <= i_Data[7:0];
        end
    end

    function [31:0] model_read(input [31:0] a);
        case (a[11:2])
            10'd0:   model_read = {24'd0, m_out};
            10'd1:   model_read = {24'd0, m_in};
            10'd2:   model_read = {24'd0, m_dir};
            default: model_read = 32'd0;
        endcase
    endfunction

    task chk(input [31:0] got, input [31:0] exp, input [8*24-1:0] what);
        begin
            checks = checks + 1;
            if (got !== exp) begin
                fails = fails + 1;
                if (fails <= 10)
                    $display("FAIL %0s @cyc %0d: addr=%h got %h want %h", what, cyc, i_Address, got, exp);
            end
        end
    endtask

    // Mostly the three real registers, sometimes unaligned or reserved offsets.
    function [31:0] rand_addr(input integer r);
        case (r % 8)
            0, 1: rand_addr = BASE + 32'h0;
            2, 3: rand_addr = BASE + 32'h4;
            4, 5: rand_addr = BASE + 32'h8;
            6:    rand_addr = BASE + ($random & 32'hF);     // unaligned / 0xC reserved
            default: rand_addr = BASE + ($random & 32'hFFC); // anywhere in the 4KB window
        endcase
    endfunction

    initial begin
        $dumpfile("testbench.vcd");
        $dumpvars(0, testbench);
        repeat (2) @(posedge i_Clk);
        @(negedge i_Clk); i_Rst = 0;

        for (cyc = 0; cyc < CYCLES; cyc = cyc + 1) begin
            @(negedge i_Clk);
            i_We = 0; i_Oe = 0; i_Rst = 0;
            if ($random % 4 == 0) ext_val = $random;

            case ($unsigned($random) % 100)
                0:          i_Rst = 1;                                   // occasional reset
                1,2,3,4,5,6,7,8,9,10,11,12,13,14,15,16,17,18,19,20,
                21,22,23,24,25,26,27,28,29,30,31,32,33,34,35: begin      // write
                    i_Address = rand_addr($unsigned($random));
                    i_Data = $random; i_We = 1;
                end
                default: begin                                           // read / idle
                    i_Address = rand_addr($unsigned($random));
                    i_Oe = ($random % 2 == 0);
                end
            endcase

            #1;
            chk({24'd0, o_Pins_Oe},  {24'd0, m_dir}, "pin output enables");
            chk({24'd0, o_Pins_Out}, {24'd0, m_out}, "pin output values");
            if (i_Oe) chk(o_Data, model_read(i_Address), "read data");
            else      chk(o_Data, 32'd0, "idle read bus");
            for (i = 0; i < 8; i = i + 1)
                if (m_dir[i]) chk(pins_io[i], m_out[i], "driven pad level");
        end

        $display("tb_gpio: %0d checks, %0d failures", checks, fails);
        if (fails != 0) $display("tb_gpio FAILED");
        else            $display("tb_gpio PASSED");
        $finish;
    end
endmodule
