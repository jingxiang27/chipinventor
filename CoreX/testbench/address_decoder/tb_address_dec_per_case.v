module testbench();
  reg  [31:0] i_core_address; 
  reg i_core_we; 
  reg i_core_oe; 
  reg [3:0] i_core_bw;
  reg  [31:0] i_imem_data; 
  reg [31:0] i_dmem_data;
  wire [31:0] o_imem_address; 
  wire o_imem_oe;
  wire [31:0] o_dmem_address; 
  wire o_dmem_we; 
  wire o_dmem_oe; 
  wire [3:0] o_dmem_bw;
  wire [31:0] o_core_data;
  // Stage 3 peripherals
  reg  [31:0] i_gpio_data;
  reg  [31:0] i_uart_data;
  wire [31:0] o_gpio_address;
  wire o_gpio_we;
  wire o_gpio_oe;
  wire [31:0] o_uart_address;
  wire o_uart_we;
  wire o_uart_oe;
  integer err_count = 0;

  top ai45(.i_core_address(i_core_address), .i_core_we(i_core_we),
           .i_core_oe(i_core_oe), .i_core_bw(i_core_bw),
           .o_imem_address(o_imem_address), .o_imem_oe(o_imem_oe), .i_imem_data(i_imem_data),
           .o_dmem_address(o_dmem_address), .o_dmem_we(o_dmem_we), .o_dmem_oe(o_dmem_oe),
           .o_dmem_bw(o_dmem_bw), .i_dmem_data(i_dmem_data),
           .o_gpio_address(o_gpio_address), .o_gpio_we(o_gpio_we), .o_gpio_oe(o_gpio_oe),
           .i_gpio_data(i_gpio_data),
           .o_uart_address(o_uart_address), .o_uart_we(o_uart_we), .o_uart_oe(o_uart_oe),
           .i_uart_data(i_uart_data),
           .o_core_data(o_core_data));

    initial begin
        $dumpfile("testbench.vcd");
        $dumpvars(0, testbench);
        $display("Starting Comprehensive Address Decoder Per-Case Verification...");

        // Setup test data in memory responses
        i_imem_data = 32'h00842283; // Example instruction (lw x5, 0(x8))
        i_dmem_data = 32'hDEADBEEF; // Example data word
        i_gpio_data = 32'h000000A5; // Example GPIO register value
        i_uart_data = 32'h00000055; // Example UART register value

        // ---------------------------------------------------------
        // Test 1: Valid IMEM Read (Normal Operation)
        // Access 0x004000A0: IMEM OE asserted, data routed to core
        // ---------------------------------------------------------
        i_core_address = 32'h004000A0; 
        i_core_we = 1'b0; i_core_oe = 1'b1; i_core_bw = 4'b0000;
        #10;
        if (o_imem_oe !== 1'b1 || o_dmem_oe !== 1'b0 || o_dmem_we !== 1'b0 ||
            o_imem_address !== 32'h004000A0 || o_core_data !== 32'h00842283) begin
            $display("FAIL: Test 1 - Valid IMEM Read");
            err_count = err_count + 1;
        end else begin
            $display("PASS: Test 1 - Valid IMEM Read (Addr: 0x%08h, Data: 0x%08h, OE: %b)", o_imem_address, o_core_data, o_imem_oe);
        end

        // ---------------------------------------------------------
        // Test 2: IMEM Lower Boundary (Below Base & At Base)
        // ---------------------------------------------------------
        // Test 2a: Below base (0x003FFFFC) - must NOT assert IMEM OE
        i_core_address = 32'h003FFFFC; 
        i_core_we = 1'b0; i_core_oe = 1'b1; i_core_bw = 4'b0000;
        #10;
        if (o_imem_oe !== 1'b0 || o_core_data !== 32'h00000000) begin
            $display("FAIL: Test 2a - Below IMEM Base Boundary (0x003FFFFC)");
            err_count = err_count + 1;
        end else begin
            $display("PASS: Test 2a - Below IMEM Base Boundary (0x003FFFFC -> OE = %b, Data = 0x%08h)", o_imem_oe, o_core_data);
        end

        // Test 2b: Exact base (0x00400000) - must assert IMEM OE
        i_core_address = 32'h00400000; 
        i_core_we = 1'b0; i_core_oe = 1'b1; i_core_bw = 4'b0000;
        #10;
        if (o_imem_oe !== 1'b1 || o_imem_address !== 32'h00400000 || o_core_data !== i_imem_data) begin
            $display("FAIL: Test 2b - Exact IMEM Base Boundary (0x00400000)");
            err_count = err_count + 1;
        end else begin
            $display("PASS: Test 2b - Exact IMEM Base Boundary (0x00400000 -> OE = %b, Addr = 0x%08h)", o_imem_oe, o_imem_address);
        end

        // ---------------------------------------------------------
        // Test 3: IMEM Upper Boundary (Top of 4MB & Above Top)
        // ---------------------------------------------------------
        // Test 3a: Exact top of 4MB span (0x007FFFFC) - must assert IMEM OE
        i_core_address = 32'h007FFFFC; 
        i_core_we = 1'b0; i_core_oe = 1'b1; i_core_bw = 4'b0000;
        #10;
        if (o_imem_oe !== 1'b1 || o_imem_address !== 32'h007FFFFC || o_core_data !== i_imem_data) begin
            $display("FAIL: Test 3a - Top of IMEM 4MB Boundary (0x007FFFFC)");
            err_count = err_count + 1;
        end else begin
            $display("PASS: Test 3a - Top of IMEM 4MB Boundary (0x007FFFFC -> OE = %b, Addr = 0x%08h)", o_imem_oe, o_imem_address);
        end

        // Test 3b: Above top of 4MB span (0x00800000) - must NOT assert IMEM OE
        i_core_address = 32'h00800000; 
        i_core_we = 1'b0; i_core_oe = 1'b1; i_core_bw = 4'b0000;
        #10;
        if (o_imem_oe !== 1'b0 || o_core_data !== 32'h00000000) begin
            $display("FAIL: Test 3b - Out of Bounds IMEM Read (0x00800000)");
            err_count = err_count + 1;
        end else begin
            $display("PASS: Test 3b - Out of Bounds IMEM Read (0x00800000 -> OE = %b, Data = 0x%08h)", o_imem_oe, o_core_data);
        end

        // ---------------------------------------------------------
        // Test 4: IMEM Word-Alignment Check (Clearing Bits [1:0])
        // Unaligned 0x004000A3 should align to 0x004000A0
        // ---------------------------------------------------------
        i_core_address = 32'h004000A3; 
        i_core_we = 1'b0; i_core_oe = 1'b1; i_core_bw = 4'b0000;
        #10;
        if (o_imem_address !== 32'h004000A0) begin
            $display("FAIL: Test 4 - IMEM Word-Alignment. Got %h, expected 0x004000A0", o_imem_address);
            err_count = err_count + 1;
        end else begin
            $display("PASS: Test 4 - IMEM Word-Alignment (Input: 0x%08h -> Aligned: 0x%08h)", i_core_address, o_imem_address);
        end

        // ---------------------------------------------------------
        // Test 5: IMEM Read-Only Protection (Invalid Write to IMEM Space)
        // Writes to 0x00400000 must NEVER assert DMEM WE or BW
        // ---------------------------------------------------------
        i_core_address = 32'h00400000; 
        i_core_we = 1'b1; i_core_oe = 1'b0; i_core_bw = 4'b1111;
        #10;
        if (o_dmem_we !== 1'b0 || o_dmem_bw !== 4'b0000) begin
            $display("FAIL: Test 5 - IMEM Read-Only Protection. DMEM WE: %b, BW: %b", o_dmem_we, o_dmem_bw);
            err_count = err_count + 1;
        end else begin
            $display("PASS: Test 5 - IMEM Read-Only Protection (Write to 0x00400000 -> DMEM WE: %b, BW: %b)", o_dmem_we, o_dmem_bw);
        end

        // ---------------------------------------------------------
        // Test 6: Valid DMEM Read (Normal Operation)
        // Access 0x10010008: DMEM OE asserted, DMEM data routed to core
        // ---------------------------------------------------------
        i_core_address = 32'h10010008; 
        i_core_we = 1'b0; i_core_oe = 1'b1; i_core_bw = 4'b0000;
        #10;
        if (o_dmem_oe !== 1'b1 || o_dmem_we !== 1'b0 || o_imem_oe !== 1'b0 ||
            o_dmem_address !== 32'h10010008 || o_core_data !== 32'hDEADBEEF) begin
            $display("FAIL: Test 6 - Valid DMEM Read. Got Data %h, OE %b", o_core_data, o_dmem_oe);
            err_count = err_count + 1;
        end else begin
            $display("PASS: Test 6 - Valid DMEM Read (Addr: 0x%08h, Data: 0x%08h, OE: %b)", o_dmem_address, o_core_data, o_dmem_oe);
        end

        // ---------------------------------------------------------
        // Test 7: Valid DMEM Write (Full-Word 4'b1111)
        // Access 0x10010008: DMEM WE asserted, BW routed
        // ---------------------------------------------------------
        i_core_address = 32'h10010008; 
        i_core_we = 1'b1; i_core_oe = 1'b0; i_core_bw = 4'b1111;
        #10;
        if (o_dmem_we !== 1'b1 || o_dmem_oe !== 1'b0 || o_dmem_bw !== 4'b1111 ||
            o_dmem_address !== 32'h10010008) begin
            $display("FAIL: Test 7 - Valid DMEM Full-Word Write");
            err_count = err_count + 1;
        end else begin
            $display("PASS: Test 7 - Valid DMEM Full-Word Write (Addr: 0x%08h, WE: %b, BW: %b)", o_dmem_address, o_dmem_we, o_dmem_bw);
        end

        // ---------------------------------------------------------
        // Test 8: DMEM Partial Byte Write Enables (SB & SH)
        // ---------------------------------------------------------
        // Test 8a: Byte write (SB on byte lane 2: 4'b0100)
        i_core_address = 32'h10010010; 
        i_core_we = 1'b1; i_core_oe = 1'b0; i_core_bw = 4'b0100;
        #10;
        if (o_dmem_we !== 1'b1 || o_dmem_bw !== 4'b0100) begin
            $display("FAIL: Test 8a - DMEM Byte Write Enable Routing (4'b0100)");
            err_count = err_count + 1;
        end else begin
            $display("PASS: Test 8a - DMEM Byte Write Enable Routing (BW: %b)", o_dmem_bw);
        end

        // Test 8b: Halfword write (SH on lower half: 4'b0011)
        i_core_address = 32'h10010010; 
        i_core_we = 1'b1; i_core_oe = 1'b0; i_core_bw = 4'b0011;
        #10;
        if (o_dmem_we !== 1'b1 || o_dmem_bw !== 4'b0011) begin
            $display("FAIL: Test 8b - DMEM Halfword Write Enable Routing (4'b0011)");
            err_count = err_count + 1;
        end else begin
            $display("PASS: Test 8b - DMEM Halfword Write Enable Routing (BW: %b)", o_dmem_bw);
        end

        // ---------------------------------------------------------
        // Test 9: DMEM Lower Boundary (Below Base & At Base)
        // ---------------------------------------------------------
        // Test 9a: Below base (0x1000FFFC) - must NOT assert DMEM enables
        i_core_address = 32'h1000FFFC; 
        i_core_we = 1'b1; i_core_oe = 1'b1; i_core_bw = 4'b1111;
        #10;
        if (o_dmem_we !== 1'b0 || o_dmem_oe !== 1'b0 || o_dmem_bw !== 4'b0000 || o_core_data !== 32'h0) begin
            $display("FAIL: Test 9a - Below DMEM Base Boundary (0x1000FFFC)");
            err_count = err_count + 1;
        end else begin
            $display("PASS: Test 9a - Below DMEM Base Boundary (0x1000FFFC -> OE = %b, WE = %b, BW = %b)", o_dmem_oe, o_dmem_we, o_dmem_bw);
        end

        // Test 9b: Exact base (0x10010000) - must assert DMEM WE & BW
        i_core_address = 32'h10010000; 
        i_core_we = 1'b1; i_core_oe = 1'b0; i_core_bw = 4'b1111;
        #10;
        if (o_dmem_we !== 1'b1 || o_dmem_address !== 32'h10010000 || o_dmem_bw !== 4'b1111) begin
            $display("FAIL: Test 9b - Exact DMEM Base Boundary (0x10010000)");
            err_count = err_count + 1;
        end else begin
            $display("PASS: Test 9b - Exact DMEM Base Boundary (0x10010000 -> WE = %b, Addr = 0x%08h)", o_dmem_we, o_dmem_address);
        end

        // ---------------------------------------------------------
        // Test 10: DMEM Upper Boundary (Top of 8kB & Above Top)
        // ---------------------------------------------------------
        // Test 10a: Exact top of 8kB span (0x10011FFC) - valid access
        i_core_address = 32'h10011FFC; 
        i_core_we = 1'b1; i_core_oe = 1'b0; i_core_bw = 4'b1111;
        #10;
        if (o_dmem_we !== 1'b1 || o_dmem_address !== 32'h10011FFC) begin
            $display("FAIL: Test 10a - Top of DMEM 8kB Boundary (0x10011FFC)");
            err_count = err_count + 1;
        end else begin
            $display("PASS: Test 10a - Top of DMEM 8kB Boundary (0x10011FFC -> WE = %b, Addr = 0x%08h)", o_dmem_we, o_dmem_address);
        end

        // Test 10b: Just above 8kB span (0x10012000) - must NOT assert WE
        i_core_address = 32'h10012000; 
        i_core_we = 1'b1; i_core_oe = 1'b0; i_core_bw = 4'b1111;
        #10;
        if (o_dmem_we !== 1'b0 || o_dmem_bw !== 4'b0000) begin
            $display("FAIL: Test 10b - Out of Bounds DMEM Write (0x10012000)");
            err_count = err_count + 1;
        end else begin
            $display("PASS: Test 10b - Out of Bounds DMEM Write (0x10012000 -> WE = %b, BW = %b)", o_dmem_we, o_dmem_bw);
        end

        // Test 10c: Past 8kB aliasing check (0x1001FFFC)
        i_core_address = 32'h1001FFFC; 
        i_core_we = 1'b1; i_core_oe = 1'b1; i_core_bw = 4'b1111;
        #10;
        if (o_dmem_we !== 1'b0 || o_dmem_oe !== 1'b0 || o_dmem_bw !== 4'b0000) begin
            $display("FAIL: Test 10c - Far Out-of-Bounds DMEM Aliasing Check (0x1001FFFC)");
            err_count = err_count + 1;
        end else begin
            $display("PASS: Test 10c - Far Out-of-Bounds DMEM Aliasing Check (0x1001FFFC -> OE = %b, WE = %b)", o_dmem_oe, o_dmem_we);
        end

        // ---------------------------------------------------------
        // Test 11: DMEM Word-Alignment Check (Clearing Bits [1:0])
        // Unaligned 0x10010006 should align to 0x10010004
        // ---------------------------------------------------------
        i_core_address = 32'h10010006; 
        i_core_we = 1'b1; i_core_oe = 1'b0; i_core_bw = 4'b1111;
        #10;
        if (o_dmem_address !== 32'h10010004) begin
            $display("FAIL: Test 11 - DMEM Word-Alignment. Got %h, expected 0x10010004", o_dmem_address);
            err_count = err_count + 1;
        end else begin
            $display("PASS: Test 11 - DMEM Word-Alignment (Input: 0x%08h -> Aligned: 0x%08h)", i_core_address, o_dmem_address);
        end

        // ---------------------------------------------------------
        // Test 12: Unmapped Address Space / Default Output Mux
        // Access 0xDEADBEE0: returns 0, all enables and bw cleared
        // ---------------------------------------------------------
        i_core_address = 32'hDEADBEE0; 
        i_core_we = 1'b1; i_core_oe = 1'b1; i_core_bw = 4'b1111;
        #10;
        if (o_core_data !== 32'h00000000 || o_imem_oe !== 1'b0 ||
            o_dmem_oe !== 1'b0 || o_dmem_we !== 1'b0 || o_dmem_bw !== 4'b0000) begin
            $display("FAIL: Test 12 - Unmapped Address Space");
            err_count = err_count + 1;
        end else begin
            $display("PASS: Test 12 - Unmapped Address Space (0x%08h -> Data: 0x%08h, OE: %b, WE: %b, BW: %b)",
                     i_core_address, o_core_data, o_imem_oe, o_dmem_we, o_dmem_bw);
        end

        // ---------------------------------------------------------
        // Test 13: Idle State / Inactive Controls (WE=0, OE=0)
        // When inside valid memory ranges but OE=0 & WE=0, enables must stay low
        // ---------------------------------------------------------
        i_core_address = 32'h10010000; 
        i_core_we = 1'b0; i_core_oe = 1'b0; i_core_bw = 4'b0000;
        #10;
        if (o_dmem_oe !== 1'b0 || o_dmem_we !== 1'b0 || o_imem_oe !== 1'b0) begin
            $display("FAIL: Test 13a - Idle State in DMEM range");
            err_count = err_count + 1;
        end else begin
            $display("PASS: Test 13a - Idle State in DMEM Range (WE=0, OE=0 -> DMEM WE: %b, OE: %b)", o_dmem_we, o_dmem_oe);
        end

        i_core_address = 32'h00400000; 
        i_core_we = 1'b0; i_core_oe = 1'b0; i_core_bw = 4'b0000;
        #10;
        if (o_imem_oe !== 1'b0 || o_dmem_oe !== 1'b0 || o_dmem_we !== 1'b0) begin
            $display("FAIL: Test 13b - Idle State in IMEM range");
            err_count = err_count + 1;
        end else begin
            $display("PASS: Test 13b - Idle State in IMEM Range (OE=0 -> IMEM OE: %b)", o_imem_oe);
        end

        // =========================================================
        // Stage 3 peripherals: GPIO @ 0xF0000000, UART @ 0xF1000000
        // (4 kB window each; word access only -- no byte-write mask)
        // =========================================================

        // ---------------------------------------------------------
        // Test 14: GPIO read -- only GPIO OE asserted, GPIO data routed
        // ---------------------------------------------------------
        i_core_address = 32'hF0000004;
        i_core_we = 1'b0; i_core_oe = 1'b1; i_core_bw = 4'b0000;
        #10;
        if (o_gpio_oe !== 1'b1 || o_gpio_we !== 1'b0 || o_gpio_address !== 32'hF0000004 ||
            o_core_data !== 32'h000000A5 || o_imem_oe !== 1'b0 || o_dmem_oe !== 1'b0 ||
            o_uart_oe !== 1'b0) begin
            $display("FAIL: Test 14 - GPIO Read");
            err_count = err_count + 1;
        end else begin
            $display("PASS: Test 14 - GPIO Read (Addr: 0x%08h, Data: 0x%08h, GPIO OE: %b)", o_gpio_address, o_core_data, o_gpio_oe);
        end

        // ---------------------------------------------------------
        // Test 15: GPIO write -- GPIO WE asserted, byte mask never leaks
        // ---------------------------------------------------------
        i_core_address = 32'hF0000008;
        i_core_we = 1'b1; i_core_oe = 1'b0; i_core_bw = 4'b1111;
        #10;
        if (o_gpio_we !== 1'b1 || o_gpio_oe !== 1'b0 || o_dmem_we !== 1'b0 ||
            o_dmem_bw !== 4'b0000 || o_uart_we !== 1'b0) begin
            $display("FAIL: Test 15 - GPIO Write");
            err_count = err_count + 1;
        end else begin
            $display("PASS: Test 15 - GPIO Write (GPIO WE: %b, DMEM WE: %b, DMEM BW: %b)", o_gpio_we, o_dmem_we, o_dmem_bw);
        end

        // ---------------------------------------------------------
        // Test 16: UART read -- only UART OE asserted, UART data routed
        // ---------------------------------------------------------
        i_core_address = 32'hF1000004;
        i_core_we = 1'b0; i_core_oe = 1'b1; i_core_bw = 4'b0000;
        #10;
        if (o_uart_oe !== 1'b1 || o_uart_we !== 1'b0 || o_uart_address !== 32'hF1000004 ||
            o_core_data !== 32'h00000055 || o_imem_oe !== 1'b0 || o_dmem_oe !== 1'b0 ||
            o_gpio_oe !== 1'b0) begin
            $display("FAIL: Test 16 - UART Read");
            err_count = err_count + 1;
        end else begin
            $display("PASS: Test 16 - UART Read (Addr: 0x%08h, Data: 0x%08h, UART OE: %b)", o_uart_address, o_core_data, o_uart_oe);
        end

        // ---------------------------------------------------------
        // Test 17: UART write -- UART WE asserted, byte mask never leaks
        // ---------------------------------------------------------
        i_core_address = 32'hF1000000;
        i_core_we = 1'b1; i_core_oe = 1'b0; i_core_bw = 4'b1111;
        #10;
        if (o_uart_we !== 1'b1 || o_uart_oe !== 1'b0 || o_dmem_we !== 1'b0 ||
            o_dmem_bw !== 4'b0000 || o_gpio_we !== 1'b0) begin
            $display("FAIL: Test 17 - UART Write");
            err_count = err_count + 1;
        end else begin
            $display("PASS: Test 17 - UART Write (UART WE: %b, DMEM WE: %b, DMEM BW: %b)", o_uart_we, o_dmem_we, o_dmem_bw);
        end

        // ---------------------------------------------------------
        // Test 18: GPIO window edges (last word in, one past, just below)
        // ---------------------------------------------------------
        i_core_we = 1'b0; i_core_oe = 1'b1; i_core_bw = 4'b0000;
        i_core_address = 32'hF0000FFC; #10;
        if (o_gpio_oe !== 1'b1 || o_core_data !== 32'h000000A5) begin
            $display("FAIL: Test 18a - GPIO last word 0xF0000FFC");
            err_count = err_count + 1;
        end else begin
            $display("PASS: Test 18a - GPIO last word 0xF0000FFC (GPIO OE: %b)", o_gpio_oe);
        end
        i_core_address = 32'hF0001000; #10;
        if (o_gpio_oe !== 1'b0 || o_core_data !== 32'h00000000) begin
            $display("FAIL: Test 18b - One past GPIO window 0xF0001000");
            err_count = err_count + 1;
        end else begin
            $display("PASS: Test 18b - One past GPIO window 0xF0001000 (unmapped -> Data: 0x%08h)", o_core_data);
        end
        i_core_address = 32'hEFFFFFFC; #10;
        if (o_gpio_oe !== 1'b0 || o_core_data !== 32'h00000000) begin
            $display("FAIL: Test 18c - Below GPIO base 0xEFFFFFFC");
            err_count = err_count + 1;
        end else begin
            $display("PASS: Test 18c - Below GPIO base 0xEFFFFFFC (unmapped -> Data: 0x%08h)", o_core_data);
        end

        // ---------------------------------------------------------
        // Test 19: UART window edges (last word in, one past, gap below)
        // ---------------------------------------------------------
        i_core_address = 32'hF1000FFC; #10;
        if (o_uart_oe !== 1'b1 || o_core_data !== 32'h00000055) begin
            $display("FAIL: Test 19a - UART last word 0xF1000FFC");
            err_count = err_count + 1;
        end else begin
            $display("PASS: Test 19a - UART last word 0xF1000FFC (UART OE: %b)", o_uart_oe);
        end
        i_core_address = 32'hF1001000; #10;
        if (o_uart_oe !== 1'b0 || o_core_data !== 32'h00000000) begin
            $display("FAIL: Test 19b - One past UART window 0xF1001000");
            err_count = err_count + 1;
        end else begin
            $display("PASS: Test 19b - One past UART window 0xF1001000 (unmapped -> Data: 0x%08h)", o_core_data);
        end
        i_core_address = 32'hF0FFFFFC; #10;
        if (o_uart_oe !== 1'b0 || o_gpio_oe !== 1'b0 || o_core_data !== 32'h00000000) begin
            $display("FAIL: Test 19c - Gap between GPIO and UART 0xF0FFFFFC");
            err_count = err_count + 1;
        end else begin
            $display("PASS: Test 19c - Gap between GPIO and UART 0xF0FFFFFC (unmapped -> Data: 0x%08h)", o_core_data);
        end

        // ---------------------------------------------------------
        // Test 20: Idle state inside the peripheral windows (WE=0, OE=0)
        // ---------------------------------------------------------
        i_core_we = 1'b0; i_core_oe = 1'b0; i_core_bw = 4'b0000;
        i_core_address = 32'hF0000000; #10;
        if (o_gpio_we !== 1'b0 || o_gpio_oe !== 1'b0) begin
            $display("FAIL: Test 20a - Idle State in GPIO range");
            err_count = err_count + 1;
        end else begin
            $display("PASS: Test 20a - Idle State in GPIO Range (GPIO WE: %b, OE: %b)", o_gpio_we, o_gpio_oe);
        end
        i_core_address = 32'hF1000000; #10;
        if (o_uart_we !== 1'b0 || o_uart_oe !== 1'b0) begin
            $display("FAIL: Test 20b - Idle State in UART range");
            err_count = err_count + 1;
        end else begin
            $display("PASS: Test 20b - Idle State in UART Range (UART WE: %b, OE: %b)", o_uart_we, o_uart_oe);
        end

        // ---------------------------------------------------------
        // Test 21: Memory accesses never enable a peripheral
        // ---------------------------------------------------------
        i_core_address = 32'h00400000;
        i_core_we = 1'b0; i_core_oe = 1'b1; i_core_bw = 4'b0000;
        #10;
        if (o_gpio_oe !== 1'b0 || o_gpio_we !== 1'b0 || o_uart_oe !== 1'b0 || o_uart_we !== 1'b0) begin
            $display("FAIL: Test 21a - IMEM read enabled a peripheral");
            err_count = err_count + 1;
        end else begin
            $display("PASS: Test 21a - IMEM read leaves GPIO/UART disabled");
        end
        i_core_address = 32'h10010000;
        i_core_we = 1'b1; i_core_oe = 1'b0; i_core_bw = 4'b1111;
        #10;
        if (o_gpio_oe !== 1'b0 || o_gpio_we !== 1'b0 || o_uart_oe !== 1'b0 || o_uart_we !== 1'b0) begin
            $display("FAIL: Test 21b - DMEM write enabled a peripheral");
            err_count = err_count + 1;
        end else begin
            $display("PASS: Test 21b - DMEM write leaves GPIO/UART disabled");
        end

        // ---------------------------------------------------------
        // Final Status
        // ---------------------------------------------------------
        if (err_count == 0) begin
            $display("Address Decoder Verification Completed Successfully. All tests passed!");
        end else begin
            $display("Address Decoder Verification FAILED with %0d errors.", err_count);
        end

        $finish;
    end
endmodule
