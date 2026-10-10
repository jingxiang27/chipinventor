// AWS FPGA integration blocks for the organizer's Stage 4 top.sv, which
// instantiates   RISCV riscvtop (.i_Rx_Serial, .i_Clk, .i_nRst, .o_Tx_Serial, .io_Pins)
// reads          riscvtop.e_PROCESSOR.w_PC_Output
// and needs      Transmitter / Receiver (its side of the serial link, 2170 clocks per bit).
// With these names top.sv is used exactly as provided.

// ---------------------------------------------------------------------------
// RISCV: the processor as top.sv sees it. i_Clk is the 250 MHz AWS main clock.
// The multicycle core closes timing near 30 MHz, so it runs on i_Clk / CLK_DIV
// (CLK_DIV = 8 -> 31.25 MHz); CLK_DIV = 1 connects the clock directly.
// ---------------------------------------------------------------------------
module RISCV #(
    parameter integer MAIN_HZ = 250_000_000,
    parameter integer CLK_DIV = 8                  // 1, 2, 4 or 8
) (
    input  wire       i_Rx_Serial,
    input  wire       i_Clk,
    input  wire       i_nRst,                      // active low
    output wire       o_Tx_Serial,
    inout  wire [7:0] io_Pins
);
    wire w_Core_Clk;
    generate
        if (CLK_DIV == 1) begin : g_direct
            assign w_Core_Clk = i_Clk;
        end else begin : g_divided
            reg [2:0] r_Div = 3'd0;
            always @(posedge i_Clk) r_Div <= r_Div + 3'd1;
            (* clock_buffer_type = "BUFG" *) wire w_Div_Clk = r_Div[$clog2(CLK_DIV) - 1];
            assign w_Core_Clk = w_Div_Clk;
        end
    endgenerate

    // Reset into the core clock domain (the core's reset is synchronous, active high)
    reg r_Rst_Meta = 1'b1, r_Rst = 1'b1;
    always @(posedge w_Core_Clk) begin
        r_Rst_Meta <= ~i_nRst;
        r_Rst      <= r_Rst_Meta;
    end

    RVBL2_AWS e_PROCESSOR (
        .i_Clk   (w_Core_Clk),
        .i_Rst   (r_Rst),
        .i_Rx    (i_Rx_Serial),
        .o_Tx    (o_Tx_Serial),
        .io_Pins (io_Pins)
    );
endmodule

// The ChipInventor canvas design (module rvbl2_soc: eight scalar GPIO pins),
// with the program counter exposed under the name top.sv reads.
module RVBL2_AWS (
    input  wire       i_Clk,
    input  wire       i_Rst,
    input  wire       i_Rx,
    output wire       o_Tx,
    inout  wire [7:0] io_Pins
);
    wire [31:0] w_PC_Output;
    rvbl2_soc u_soc (
        .clk_i (i_Clk), .rst_i (i_Rst), .rx_i (i_Rx), .tx_o (o_Tx),
        .o_PC (w_PC_Output), .o_State (), .o_RD_We (),
        .pins_io_0 (io_Pins[0]), .pins_io_1 (io_Pins[1]), .pins_io_2 (io_Pins[2]), .pins_io_3 (io_Pins[3]),
        .pins_io_4 (io_Pins[4]), .pins_io_5 (io_Pins[5]), .pins_io_6 (io_Pins[6]), .pins_io_7 (io_Pins[7])
    );
endmodule

// ---------------------------------------------------------------------------
// Transmitter: top.sv's side of the link (host -> processor). A one-cycle
// i_Tx_Transmit sends i_Tx_Byte, 8-N-1, LSB first. o_Tx_Done is 1 whenever no
// frame is in progress (./emu polls it after each write).
// ---------------------------------------------------------------------------
module Transmitter #(
    parameter integer p_CLKS_PER_BIT = 2170
) (
    input  wire       i_Clk,
    input  wire       i_Rst,
    input  wire       i_Tx_Transmit,
    input  wire [7:0] i_Tx_Byte,
    output wire       o_Tx_Serial,
    output wire       o_Tx_Done
);
    reg        r_Busy;
    reg [9:0]  r_Frame;                            // {stop, data, start}
    reg [3:0]  r_Bits_Left;
    reg [15:0] r_Count;

    assign o_Tx_Serial = r_Busy ? r_Frame[0] : 1'b1;
    assign o_Tx_Done   = !r_Busy;

    always @(posedge i_Clk) begin
        if (i_Rst) begin
            r_Busy <= 1'b0; r_Frame <= 10'h3FF; r_Bits_Left <= 4'd0; r_Count <= 16'd0;
        end else if (!r_Busy) begin
            if (i_Tx_Transmit) begin
                r_Busy <= 1'b1; r_Frame <= {1'b1, i_Tx_Byte, 1'b0};
                r_Bits_Left <= 4'd10; r_Count <= 16'd0;
            end
        end else if (r_Count == p_CLKS_PER_BIT - 1) begin
            r_Count <= 16'd0;
            r_Frame <= {1'b1, r_Frame[9:1]};
            r_Bits_Left <= r_Bits_Left - 4'd1;
            if (r_Bits_Left == 4'd1) r_Busy <= 1'b0;
        end else begin
            r_Count <= r_Count + 16'd1;
        end
    end
endmodule

// ---------------------------------------------------------------------------
// Receiver: top.sv's side of the link (processor -> host). Synchronizes the
// line, samples each bit once at its centre, and pulses o_Rx_Done for exactly
// one clock with o_Rx_Byte valid (top.sv advances its FIFO on that pulse).
// A frame whose stop bit is low is dropped.
// ---------------------------------------------------------------------------
module Receiver #(
    parameter integer p_CLKS_PER_BIT = 2170
) (
    input  wire       i_Clk,
    input  wire       i_Rst,
    input  wire       i_Rx_Serial,
    output reg        o_Rx_Done,
    output reg  [7:0] o_Rx_Byte
);
    localparam [1:0] S_IDLE = 2'd0, S_START = 2'd1, S_DATA = 2'd2, S_STOP = 2'd3;
    reg [1:0]  r_State;
    reg        r_Sync1, r_Sync2;
    reg [15:0] r_Count;
    reg [2:0]  r_Bit;
    reg [7:0]  r_Shift;

    always @(posedge i_Clk) begin
        r_Sync1 <= i_Rx_Serial;
        r_Sync2 <= r_Sync1;
        o_Rx_Done <= 1'b0;
        if (i_Rst) begin
            r_State <= S_IDLE; r_Count <= 16'd0; r_Bit <= 3'd0; r_Shift <= 8'd0; o_Rx_Byte <= 8'd0;
        end else begin
            case (r_State)
                S_IDLE: begin
                    r_Count <= 16'd0;
                    if (!r_Sync2) r_State <= S_START;
                end
                S_START: begin                     // confirm the start bit at its centre
                    if (r_Count == p_CLKS_PER_BIT / 2 - 1) begin
                        r_Count <= 16'd0; r_Bit <= 3'd0;
                        r_State <= r_Sync2 ? S_IDLE : S_DATA;
                    end else r_Count <= r_Count + 16'd1;
                end
                S_DATA: begin
                    if (r_Count == p_CLKS_PER_BIT - 1) begin
                        r_Count <= 16'd0;
                        r_Shift <= {r_Sync2, r_Shift[7:1]};
                        r_Bit   <= r_Bit + 3'd1;
                        if (r_Bit == 3'd7) r_State <= S_STOP;
                    end else r_Count <= r_Count + 16'd1;
                end
                S_STOP: begin
                    if (r_Count == p_CLKS_PER_BIT - 1) begin
                        r_Count <= 16'd0; r_State <= S_IDLE;
                        if (r_Sync2) begin o_Rx_Byte <= r_Shift; o_Rx_Done <= 1'b1; end
                    end else r_Count <= r_Count + 16'd1;
                end
            endcase
        end
    end
endmodule
