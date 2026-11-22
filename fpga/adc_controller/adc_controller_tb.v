`timescale 1ns/1ps
/* Checks adc_controller against a behavioural MCP3204.

The slave model follows the datasheet rather than an assumption about it,
which matters: the IMU byte-order bug got through simulation precisely
because the fake encoded the same belief the design did. The timing here
comes from section 5 and the MCU SPI Ports section:

  - the host sends leading zeros, then START, SGL/DIFF, D2, D1, D0
  - one further clock completes the sample and hold
  - on the next falling edge the device emits a low null bit
  - the following 12 clocks carry the result, MSB first
  - data is output on the falling edge and latched on the rising, so SPI
    mode 0, the same as the IMU

Framed as three bytes, that puts the null bit and result bits 11..8 in the
low nibble of the second returned byte, and bits 7..0 in the third.

D2 is a don't-care on the MCP3204, so the model masks the channel to two
bits - which also proves the controller works against the narrower part.
*/
module adc_controller_tb;

    localparam CLK_PERIOD = 83.333;

    reg clk = 1'b0;
    reg rst_n;
    always #(CLK_PERIOD/2) clk = ~clk;

    reg        start;
    reg  [2:0] channel;
    wire [11:0] result;
    wire       done, busy;

    //adc_controller <-> spi_master
    wire       spi_start, spi_hold_cs, spi_done, spi_busy;
    wire [7:0] spi_tx_byte, spi_rx_byte;

    //spi_master <-> the fake adc
    wire sclk, cs_n, mosi;
    reg  miso;

    adc_controller dut (
        .clk(clk), .rst_n(rst_n),
        .start(start), .channel(channel),
        .result(result), .done(done), .busy(busy),
        .spi_start(spi_start), .spi_tx_byte(spi_tx_byte),
        .spi_hold_cs(spi_hold_cs), .spi_rx_byte(spi_rx_byte),
        .spi_done(spi_done)
    );

    //CLK_DIV 6 here keeps the simulation quick. on hardware the adc bus runs
    //slower than the IMU's, since the MCP320x tops out around 1-2 MHz
    spi_master #(.CLK_DIV(6)) spi (
        .clk(clk), .rst_n(rst_n),
        .start(spi_start), .hold_cs(spi_hold_cs),
        .tx_byte(spi_tx_byte), .rx_byte(spi_rx_byte),
        .busy(spi_busy), .done(spi_done),
        .sclk(sclk), .cs_n(cs_n), .mosi(mosi), .miso(miso)
    );

    // ---------------- behavioural MCP3204 ----------------

    //what each channel would convert to, so a wrong channel select shows up
    reg [11:0] chan_value [0:3];

    integer bit_count;       //clocks since CS fell
    integer start_clk;       //clock on which the start bit arrived
    reg [1:0] chan_shift;    //D1, D0 as they arrive
    reg [1:0] captured_chan;
    reg [11:0] conv;         //value being shifted out
    integer out_index;       //which result bit is next

    integer i;
    initial begin
        chan_value[0] = 12'h000;   //rail low
        chan_value[1] = 12'h800;   //mid scale, a centred stick
        chan_value[2] = 12'hFFF;   //rail high
        chan_value[3] = 12'h5A3;   //an arbitrary value
        bit_count = 0; start_clk = -1; out_index = -1;
        chan_shift = 2'b00; captured_chan = 2'b00; conv = 12'h000;
        miso = 1'b0;
    end

    always @(negedge cs_n) begin
        bit_count  = 0;
        start_clk  = -1;
        out_index  = -1;
        miso       = 1'b0;
    end

    //host drives on the falling edge, device latches on the rising
    always @(posedge sclk) if (!cs_n) begin
        bit_count = bit_count + 1;

        //leading zeros are ignored; the first 1 is the start bit
        if (start_clk < 0 && mosi === 1'b1) begin
            start_clk = bit_count;
        end else if (start_clk > 0) begin
            //+1 is SGL/DIFF, +2 is D2 (ignored on a 3204), +3 and +4 are D1, D0
            if (bit_count == start_clk + 3) chan_shift[1] = mosi;
            if (bit_count == start_clk + 4) begin
                chan_shift[0]  = mosi;
                captured_chan  = {chan_shift[1], mosi};
                conv           = chan_value[captured_chan];
            end
        end
    end

    //device outputs on the falling edge. one clock after D0 completes the
    //sample and hold, then the null bit, then 12 result bits MSB first
    always @(negedge sclk) if (!cs_n) begin
        if (start_clk > 0 && bit_count == start_clk + 5) begin
            miso      = 1'b0;          //null bit
            out_index = 11;
        end else if (out_index >= 0) begin
            miso      = conv[out_index];
            out_index = out_index - 1;
        end
    end

    // ---------------- checks ----------------

    integer errors = 0;

    initial begin
        $dumpfile("adc_controller_tb.vcd");
        $dumpvars(0, adc_controller_tb);
    end

    task read_channel(input [2:0] ch, input [11:0] expect);
        begin
            @(negedge clk);
            channel = ch;
            start   = 1'b1;
            @(negedge clk);
            start   = 1'b0;

            wait (done);
            @(negedge clk);

            if (result !== expect) begin
                $display("  FAIL  ch%0d: got 0x%03h, expected 0x%03h",
                         ch, result, expect);
                errors = errors + 1;
            end else begin
                $display("  pass  ch%0d: 0x%03h", ch, result);
            end
        end
    endtask

    initial begin
        rst_n   = 1'b0;
        start   = 1'b0;
        channel = 3'd0;
        repeat (4) @(negedge clk);
        rst_n = 1'b1;

        $display("");
        $display("  --- each channel returns its own value ---");
        read_channel(3'd0, 12'h000);
        read_channel(3'd1, 12'h800);
        read_channel(3'd2, 12'hFFF);
        read_channel(3'd3, 12'h5A3);

        $display("");
        $display("  --- repeat reads are stable ---");
        read_channel(3'd1, 12'h800);
        read_channel(3'd1, 12'h800);

        $display("");
        $display("  --- D2 is ignored, as on a 3204 ---");
        //channel 5 is 101: the low two bits select channel 1
        read_channel(3'd5, 12'h800);

        $display("");
        if (errors == 0) $display("  *** ALL CHECKS PASS ***");
        else             $display("  *** %0d CHECK(S) FAILED ***", errors);
        $display("");
        $finish;
    end

    initial begin
        #5_000_000;
        $display("  *** TIMEOUT  state=%0d pending=%b ***", dut.state, dut.pending);
        $finish;
    end

endmodule
