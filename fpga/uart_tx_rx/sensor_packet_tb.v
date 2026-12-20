`timescale 1ns/1ps
/* End to end check of sensor_packet + uart_tx.

The testbench decodes the serial line the way a real receiver would - wait for
the falling start bit, skip to the middle of the first data bit, then sample
every bit period - so this exercises the actual bit timing rather than just
the packet logic.

Checks the sync pattern, the sequence counter, the payload bytes, the
checksum, and that decimation holds the output to one packet per DECIMATE
samples.
*/
module sensor_packet_tb;

    localparam CLK_PERIOD   = 83.333;              //12 MHz
    localparam CLKS_PER_BIT = 12;                  //1 Mbaud
    localparam BIT_TIME     = CLKS_PER_BIT * CLK_PERIOD;
    localparam DECIMATE     = 4;
    localparam PACKET_LEN   = 31;

    reg clk = 1'b0;
    reg rst_n;
    always #(CLK_PERIOD/2) clk = ~clk;

    reg sample_valid;
    reg signed [15:0] accel_x, accel_y, accel_z;
    reg signed [15:0] gyro_x, gyro_y, gyro_z;
    reg signed [15:0] pitch, roll;
    reg calibrated, is_still;
    reg [1:0] cart_a, cart_b;
    reg [11:0] stick_a_x, stick_a_y, stick_b_x, stick_b_y;
    reg [7:0] cart_digital;
    reg [5:0] extras;

    wire [7:0] tx_byte;
    wire       tx_start, tx_busy, tx_done, tx_serial, dropped;

    sensor_packet #(.DECIMATE(DECIMATE)) pk (
        .clk(clk), .rst_n(rst_n),
        .sample_valid(sample_valid),
        .accel_x(accel_x), .accel_y(accel_y), .accel_z(accel_z),
        .gyro_x(gyro_x),   .gyro_y(gyro_y),   .gyro_z(gyro_z),
        .pitch(pitch),     .roll(roll),
        .calibrated(calibrated), .is_still(is_still),
        .cart_a(cart_a), .cart_b(cart_b),
        .stick_a_x(stick_a_x), .stick_a_y(stick_a_y),
        .stick_b_x(stick_b_x), .stick_b_y(stick_b_y),
        .cart_digital(cart_digital), .extras(extras),
        .tx_byte(tx_byte), .tx_start(tx_start),
        .tx_busy(tx_busy), .tx_done(tx_done),
        .dropped(dropped)
    );

    uart_tx #(.CLKS_PER_BIT(CLKS_PER_BIT)) tx (
        .clk(clk), .rst_n(rst_n),
        .tx_start(tx_start), .tx_byte(tx_byte),
        .tx_serial(tx_serial), .tx_busy(tx_busy), .tx_done(tx_done)
    );

    integer errors = 0;
    reg [7:0] rx [0:PACKET_LEN-1];

    initial begin
        $dumpfile("sensor_packet_tb.vcd");
        $dumpvars(0, sensor_packet_tb);
    end

    //decode one byte off the wire exactly as a real receiver would
    task uart_rx_byte(output reg [7:0] b);
        integer i;
        begin
            @(negedge tx_serial);              //start bit
            #(BIT_TIME * 1.5);                 //land in the middle of bit 0
            for (i = 0; i < 8; i = i + 1) begin
                b[i] = tx_serial;              //lsb first
                #(BIT_TIME);
            end
        end
    endtask

    task receive_packet;
        integer i;
        begin
            for (i = 0; i < PACKET_LEN; i = i + 1) uart_rx_byte(rx[i]);
        end
    endtask

    //one sample pulse into the packetiser
    task pulse_sample;
        begin
            @(negedge clk);
            sample_valid = 1'b1;
            @(negedge clk);
            sample_valid = 1'b0;
        end
    endtask

    task expect8(input [255:0] name, input [7:0] got, input [7:0] want);
        begin
            if (got !== want) begin
                $display("  FAIL  %0s: got 0x%02h, expected 0x%02h", name, got, want);
                errors = errors + 1;
            end else begin
                $display("  pass  %0s: 0x%02h", name, got);
            end
        end
    endtask

    reg [7:0] expected_sum;
    integer k;

    initial begin
        rst_n        = 1'b0;
        sample_valid = 1'b0;
        accel_x = 16'sh1122;  accel_y = 16'sh3344;  accel_z = 16'sh5566;
        gyro_x  = 16'sh7788;  gyro_y  = 16'sh99AA;  gyro_z  = 16'shBBCC;
        pitch   = 16'sh0102;  roll    = 16'sh0304;
        calibrated = 1'b1;    is_still = 1'b0;
        cart_a  = 2'b10;      cart_b  = 2'b01;       //stick in A, d-pad in B
        //every nibble differs, so a swapped axis or byte cannot pass
        stick_a_x = 12'h123;  stick_a_y = 12'h456;
        stick_b_x = 12'h789;  stick_b_y = 12'hABC;
        cart_digital = 8'h41;                        //line 0 of A, line 2 of B
        extras       = 6'b100101;                    //rear 1, face 1, face 4

        repeat (4) @(negedge clk);
        rst_n = 1'b1;

        //DECIMATE samples should produce exactly one packet
        fork
            begin
                for (k = 0; k < DECIMATE; k = k + 1) begin
                    pulse_sample;
                    repeat (15000) @(negedge clk);
                end
            end
            receive_packet;
        join

        $display("");
        $display("  --- framing ---");
        expect8("sync0", rx[0], 8'hAA);
        expect8("sync1", rx[1], 8'h55);
        expect8("seq",   rx[2], 8'h00);
        expect8("status: cal + stick in A, dpad in B", rx[3], 8'h19);

        $display("");
        $display("  --- payload ---");
        expect8("accel_x hi", rx[4],  8'h11);
        expect8("accel_x lo", rx[5],  8'h22);
        expect8("accel_z hi", rx[8],  8'h55);
        expect8("gyro_x hi",  rx[10], 8'h77);
        expect8("gyro_z lo",  rx[15], 8'hCC);
        expect8("pitch hi",   rx[16], 8'h01);
        expect8("roll lo",    rx[19], 8'h04);

        $display("");
        $display("  --- sticks and digital inputs ---");
        expect8("stick_a_x hi", rx[20], 8'h01);
        expect8("stick_a_x lo", rx[21], 8'h23);
        expect8("stick_a_y hi", rx[22], 8'h04);
        expect8("stick_a_y lo", rx[23], 8'h56);
        expect8("stick_b_x hi", rx[24], 8'h07);
        expect8("stick_b_x lo", rx[25], 8'h89);
        expect8("stick_b_y hi", rx[26], 8'h0A);
        expect8("stick_b_y lo", rx[27], 8'hBC);
        expect8("cart_digital", rx[28], 8'h41);
        expect8("extras",       rx[29], 8'h25);

        $display("");
        $display("  --- checksum ---");
        expected_sum = 8'h00;
        for (k = 2; k < PACKET_LEN - 1; k = k + 1)
            expected_sum = expected_sum ^ rx[k];
        expect8("xor over bytes 2..29", rx[PACKET_LEN-1], expected_sum);

        //second packet: sequence must advance and new data must appear
        accel_x  = 16'shDEAD;
        stick_b_y = 12'hFFF;
        extras    = 6'b000000;
        is_still = 1'b1;

        fork
            begin
                for (k = 0; k < DECIMATE; k = k + 1) begin
                    pulse_sample;
                    repeat (15000) @(negedge clk);
                end
            end
            receive_packet;
        join

        $display("");
        $display("  --- second packet ---");
        expect8("sync0",       rx[0], 8'hAA);
        expect8("seq advanced", rx[2], 8'h01);
        expect8("status: + is_still", rx[3], 8'h1B);
        expect8("accel_x hi updated", rx[4], 8'hDE);
        expect8("accel_x lo updated", rx[5], 8'hAD);
        expect8("stick_b_y hi full scale", rx[26], 8'h0F);
        expect8("stick_b_y lo full scale", rx[27], 8'hFF);
        expect8("extras released", rx[29], 8'h00);

        expected_sum = 8'h00;
        for (k = 2; k < PACKET_LEN - 1; k = k + 1)
            expected_sum = expected_sum ^ rx[k];
        expect8("checksum", rx[PACKET_LEN-1], expected_sum);

        $display("");
        if (errors == 0) $display("  *** ALL CHECKS PASS ***");
        else             $display("  *** %0d CHECK(S) FAILED ***", errors);
        $display("");
        $finish;
    end

    initial begin
        #50_000_000;
        $display("  *** TIMEOUT  sending=%b byte_index=%0d ***", pk.sending, pk.byte_index);
        $finish;
    end

endmodule
