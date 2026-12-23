`timescale 1ns/1ps
/* Checks adc_sequencer driving the real adc_controller and spi_master into a
behavioural MCP3204.

spi_master runs at CLK_DIV 12, the value top_up5k uses, not a faster one to
save simulation time. At 6 every earlier testbench missed that the divider
counter was too narrow to count to 11.

The model follows the datasheet (DS21298E), not the design:
  - ignores DIN until the first 1, the start bit (section 5, figure 6-1)
  - then SGL/DIFF, D2 (ignored on the 3204), D1, D0, latched on rising sclk
  - one more clock for the sample, then a low null bit and 12 result bits
    MSB first, driven on falling sclk
  - DOUT undriven otherwise, so the controller cannot lean on idle bits
Timing checked against the datasheet table: fCLK at most 1.0 MHz (the
2.7 V figure, since none is given for 3.3 V), and tCSH at least 500 ns.

Run twice: as is for four channels, and with -P adc_sequencer_tb.N_CHANNELS=2
for stick A only.
*/
module adc_sequencer_tb;

    parameter N_CHANNELS = 4;

    localparam CLK_PERIOD = 83.333;

    localparam real FCLK_MAX_HZ = 1.0e6;   //datasheet, VDD = 2.7 V
    localparam real TCSH_MIN_NS = 500.0;   //datasheet, CS disable time
    localparam [11:0] IDLE = 12'd2048;

    reg clk = 1'b0;
    reg rst_n;
    always #(CLK_PERIOD/2) clk = ~clk;

    //sequencer <-> adc_controller
    wire        adc_start, adc_done, adc_busy;
    wire [2:0]  adc_channel;
    wire [11:0] adc_result;
    wire [11:0] stick_a_x, stick_a_y, stick_b_x, stick_b_y;

    //adc_controller <-> spi_master
    wire       spi_start, spi_hold_cs, spi_done, spi_busy;
    wire [7:0] spi_tx_byte, spi_rx_byte;

    //spi_master <-> the fake adc
    wire sclk, cs_n, mosi;
    reg  miso;

    adc_sequencer #(.N_CHANNELS(N_CHANNELS)) dut (
        .clk(clk), .rst_n(rst_n),
        .adc_start(adc_start), .adc_channel(adc_channel),
        .adc_done(adc_done), .adc_result(adc_result),
        .stick_a_x(stick_a_x), .stick_a_y(stick_a_y),
        .stick_b_x(stick_b_x), .stick_b_y(stick_b_y)
    );

    adc_controller adc (
        .clk(clk), .rst_n(rst_n),
        .start(adc_start), .channel(adc_channel),
        .result(adc_result), .done(adc_done), .busy(adc_busy),
        .spi_start(spi_start), .spi_tx_byte(spi_tx_byte),
        .spi_hold_cs(spi_hold_cs), .spi_rx_byte(spi_rx_byte),
        .spi_done(spi_done)
    );

    spi_master #(.CLK_DIV(12)) spi (
        .clk(clk), .rst_n(rst_n),
        .start(spi_start), .hold_cs(spi_hold_cs),
        .tx_byte(spi_tx_byte), .rx_byte(spi_rx_byte),
        .busy(spi_busy), .done(spi_done),
        .sclk(sclk), .cs_n(cs_n), .mosi(mosi), .miso(miso)
    );

    // ---------------- behavioural MCP3204 ----------------

    //distinct per channel, and both ends of the range, so a swapped channel
    //or a dropped bit shows up
    reg [11:0] chan_value [0:3];

    integer bit_count;
    integer start_clk;
    reg [1:0]  chan_shift;
    reg [1:0]  captured_chan;
    reg [11:0] conv;
    integer out_index;

    //what the sequencer actually asked for
    integer conversions = 0;
    integer addressed [0:3];
    integer order_errors = 0;
    reg [1:0] last_chan;

    integer i;
    initial begin
        chan_value[0] = 12'h0A5;
        chan_value[1] = 12'h5A0;
        chan_value[2] = 12'hFFF;
        chan_value[3] = 12'h001;
        for (i = 0; i < 4; i = i + 1) addressed[i] = 0;
        bit_count = 0; start_clk = -1; out_index = -1;
        chan_shift = 2'b00; captured_chan = 2'b00; conv = 12'h000;
        last_chan = 2'd3;
        miso = 1'bz;
    end

    always @(negedge cs_n) begin
        bit_count = 0;
        start_clk = -1;
        out_index = -1;
    end

    always @(posedge cs_n) miso = 1'bz;

    always @(posedge sclk) if (!cs_n) begin
        bit_count = bit_count + 1;
        if (start_clk < 0 && mosi === 1'b1) begin
            start_clk = bit_count;
        end else if (start_clk > 0) begin
            //+1 SGL/DIFF, +2 D2 (ignored on a 3204), +3 D1, +4 D0
            if (bit_count == start_clk + 3) chan_shift[1] = mosi;
            if (bit_count == start_clk + 4) begin
                captured_chan = {chan_shift[1], mosi};
                conv          = chan_value[captured_chan];

                conversions = conversions + 1;
                addressed[captured_chan] = addressed[captured_chan] + 1;
                //each conversion must be the next channel in the sweep
                if (captured_chan != ((last_chan + 1) % N_CHANNELS)) begin
                    $display("  FAIL  order: ch%0d followed ch%0d", captured_chan, last_chan);
                    order_errors = order_errors + 1;
                end
                last_chan = captured_chan;
            end
        end
    end

    always @(negedge sclk) if (!cs_n) begin
        if (start_clk > 0 && bit_count == start_clk + 5) begin
            miso      = 1'b0;          //null bit
            out_index = 11;
        end else if (out_index >= 0) begin
            miso      = conv[out_index];
            out_index = out_index - 1;
        end else begin
            miso      = 1'bz;
        end
    end

    // ---------------- timing monitors ----------------

    //shortest sclk period inside a frame, and shortest cs high time
    real last_rise = -1.0, min_sclk_ns = 1.0e9;
    real cs_rose   = -1.0, min_csh_ns  = 1.0e9;

    always @(negedge cs_n) begin
        last_rise = -1.0;
        if (cs_rose >= 0.0 && ($realtime - cs_rose) < min_csh_ns)
            min_csh_ns = $realtime - cs_rose;
    end

    always @(posedge cs_n) cs_rose = $realtime;

    always @(posedge sclk) if (!cs_n) begin
        if (last_rise >= 0.0 && ($realtime - last_rise) < min_sclk_ns)
            min_sclk_ns = $realtime - last_rise;
        last_rise = $realtime;
    end

    //time between successive CH0 conversions, i.e. one sweep
    real ch0_last = -1.0, sweep_ns = 0.0;
    always @(posedge adc_done) if (adc_channel == 3'd0) begin
        if (ch0_last >= 0.0) sweep_ns = $realtime - ch0_last;
        ch0_last = $realtime;
    end

    // ---------------- checks ----------------

    integer errors = 0;

    initial begin
        $dumpfile("adc_sequencer_tb.vcd");
        $dumpvars(0, adc_sequencer_tb);
    end

    task check12(input [8*24-1:0] name, input [11:0] got, input [11:0] want);
        begin
            if (got !== want) begin
                $display("  FAIL  %0s = 0x%03h (expected 0x%03h)", name, got, want);
                errors = errors + 1;
            end else begin
                $display("  pass  %0s = 0x%03h", name, got);
            end
        end
    endtask

    task check(input [8*48-1:0] name, input ok);
        begin
            if (!ok) begin
                $display("  FAIL  %0s", name);
                errors = errors + 1;
            end else begin
                $display("  pass  %0s", name);
            end
        end
    endtask

    //wait until the sequencer has finished n more conversions
    task wait_conversions(input integer n);
        integer k;
        begin
            for (k = 0; k < n; k = k + 1) begin
                @(posedge adc_done);
            end
            @(negedge clk);
        end
    endtask

    initial begin
        rst_n = 1'b0;
        repeat (4) @(negedge clk);
        rst_n = 1'b1;
        @(negedge clk);

        $display("");
        $display("  --- %0d channels ---", N_CHANNELS);
        $display("  --- before the first conversion ---");
        check12("stick_a_x", stick_a_x, IDLE);
        check12("stick_b_y", stick_b_y, IDLE);

        //two full sweeps
        wait_conversions(2 * N_CHANNELS);

        $display("");
        $display("  --- each channel lands in its own output ---");
        check12("stick_a_x (CH0)", stick_a_x, chan_value[0]);
        check12("stick_a_y (CH1)", stick_a_y, chan_value[1]);
        if (N_CHANNELS == 4) begin
            check12("stick_b_x (CH2)", stick_b_x, chan_value[2]);
            check12("stick_b_y (CH3)", stick_b_y, chan_value[3]);
        end else begin
            check12("stick_b_x (not read)", stick_b_x, IDLE);
            check12("stick_b_y (not read)", stick_b_y, IDLE);
            check("CH2 and CH3 never addressed", addressed[2] == 0 && addressed[3] == 0);
        end
        check("channels read in order, wrapping", order_errors == 0);

        $display("");
        $display("  --- a change shows up within one sweep ---");
        chan_value[1] = 12'h321;
        //one sweep for the change to be sampled, plus one in case CH1 was
        //mid-conversion when it changed
        wait_conversions(N_CHANNELS + 1);
        check12("stick_a_y (CH1)", stick_a_y, 12'h321);

        $display("");
        $display("  --- timing against the datasheet ---");
        $display("        shortest sclk period %0.0f ns (%0.0f kHz), shortest cs high %0.0f ns",
                 min_sclk_ns, 1.0e6 / min_sclk_ns, min_csh_ns);
        $display("        one sweep %0.1f us, %0.2f kHz per axis",
                 sweep_ns / 1000.0, 1.0e6 / sweep_ns);
        check("sclk at most 1.0 MHz", min_sclk_ns >= 1.0e9 / FCLK_MAX_HZ);
        check("cs high at least 500 ns between conversions", min_csh_ns >= TCSH_MIN_NS);

        $display("");
        if (errors == 0) $display("  *** ALL CHECKS PASS ***");
        else             $display("  *** %0d CHECK(S) FAILED ***", errors);
        $display("");
        $finish;
    end

    //never let a stuck handshake hang the run. a stopped sclk, as with the
    //old divider, lands here
    initial begin
        #20_000_000;
        $display("  *** TIMEOUT  seq state=%0d adc state=%0d conversions=%0d ***",
                 dut.state, adc.state, conversions);
        $finish;
    end

endmodule
