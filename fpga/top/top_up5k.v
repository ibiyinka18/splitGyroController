`timescale 1ns/1ps
/* Top level for the iCE40UP5K, left hand.

The complete pipeline, unlike top.v which is the cut-down iCEstick build:

    ICM-45686 --SPI--> imu_controller --> gyro_bias --+--> complementary_filter (pitch)
                                                      +--> complementary_filter (roll)
    accel ------------------------------> tilt_angles --^
    MCP3204 ---SPI---> adc_controller ------------------+--> sensor_packet --> uart_tx
    cartridge ids ---> cartridge_id x2 -----------------+

Two spi_master instances on separate buses rather than one shared. The
MCP320x tops out around 1-2 MHz against the IMU's 24, so sharing would both
force the IMU down to the ADC's rate and put conversions in contention with
sensor bursts. Two instances cost a few hundred LUTs on a part with room.

This is the left hand: two cartridge receptacles, so four ADC channels and
two id readers. The right hand differs only in instantiating cartridge_id
once and tying cart_b to NONE, and in reading two ADC channels rather than
four.

No .pcf yet - pin assignment waits until the board is in hand and can be
cross-checked against its silkscreen. Synthesis still reports utilisation
and timing without one.
*/
module top_up5k (
    input  wire clk_12mhz,

    //spi to the ICM-45686
    output wire imu_sclk,
    output wire imu_cs_n,
    output wire imu_mosi,
    input  wire imu_miso,

    //spi to the MCP3204, its own bus
    output wire adc_sclk,
    output wire adc_cs_n,
    output wire adc_mosi,
    input  wire adc_miso,

    //cartridge hardware ids, two pins per receptacle, pulled high
    input  wire [1:0] cart_a_pins,
    input  wire [1:0] cart_b_pins,

    output wire uart_tx_pin,
    output reg  led_alive
);

    //no reset button, so hold reset for the first 256 clocks after
    //configuration then release it
    reg [7:0] por_count = 8'd0;
    reg       rst_n     = 1'b0;

    always @(posedge clk_12mhz) begin
        if (por_count != 8'hFF) begin
            por_count <= por_count + 1'b1;
            rst_n     <= 1'b0;
        end else begin
            rst_n <= 1'b1;
        end
    end

    //---------------- imu chain ----------------

    wire       imu_spi_start, imu_spi_hold, imu_spi_done, imu_spi_busy;
    wire [7:0] imu_spi_tx, imu_spi_rx;

    wire signed [15:0] accel_x, accel_y, accel_z;
    wire signed [15:0] gyro_x_raw, gyro_y_raw, gyro_z_raw;
    wire               sample_valid;

    imu_controller ctrl (
        .clk(clk_12mhz), .rst_n(rst_n),
        .spi_start(imu_spi_start), .spi_tx_byte(imu_spi_tx),
        .spi_hold_cs(imu_spi_hold), .spi_rx_byte(imu_spi_rx),
        .spi_done(imu_spi_done),
        .accel_x(accel_x), .accel_y(accel_y), .accel_z(accel_z),
        .gyro_x(gyro_x_raw), .gyro_y(gyro_y_raw), .gyro_z(gyro_z_raw),
        .data_valid(sample_valid),
        .who_am_i()                     //seen on the analyzer, not used here
    );

    spi_master #(
        .CLK_DIV (6)                    //12 MHz / (2*6) = 1 MHz
    ) imu_spi (
        .clk(clk_12mhz), .rst_n(rst_n),
        .start(imu_spi_start), .hold_cs(imu_spi_hold),
        .tx_byte(imu_spi_tx), .rx_byte(imu_spi_rx),
        .busy(imu_spi_busy), .done(imu_spi_done),
        .sclk(imu_sclk), .cs_n(imu_cs_n), .mosi(imu_mosi), .miso(imu_miso)
    );

    //---------------- adc chain, its own bus ----------------

    wire        adc_spi_start, adc_spi_hold, adc_spi_done, adc_spi_busy;
    wire [7:0]  adc_spi_tx, adc_spi_rx;
    wire [11:0] adc_result;
    wire        adc_done, adc_busy;

    //a stick rests at mid-scale, so that is what each axis reports until its
    //first conversion lands
    localparam [11:0] STICK_IDLE = 12'd2048;

    wire       adc_start;
    wire [2:0] adc_channel;
    wire [11:0] stick_a_x, stick_a_y, stick_b_x, stick_b_y;

    //CH0/CH1 are stick A x/y, CH2/CH3 stick B, read in a free-running sweep
    adc_sequencer #(
        .N_CHANNELS (4),
        .IDLE_VALUE (STICK_IDLE)
    ) adc_seq (
        .clk(clk_12mhz), .rst_n(rst_n),
        .adc_start(adc_start), .adc_channel(adc_channel),
        .adc_done(adc_done), .adc_result(adc_result),
        .stick_a_x(stick_a_x), .stick_a_y(stick_a_y),
        .stick_b_x(stick_b_x), .stick_b_y(stick_b_y)
    );

    adc_controller adc (
        .clk(clk_12mhz), .rst_n(rst_n),
        .start(adc_start), .channel(adc_channel),
        .result(adc_result), .done(adc_done), .busy(adc_busy),
        .spi_start(adc_spi_start), .spi_tx_byte(adc_spi_tx),
        .spi_hold_cs(adc_spi_hold), .spi_rx_byte(adc_spi_rx),
        .spi_done(adc_spi_done)
    );

    spi_master #(
        //the MCP3204 is rated 1.0 MHz at 2.7 V and 2.0 MHz at 5 V, with no
        //3.3 V figure, so take 1.0. 12 MHz / (2*12) = 500 kHz, half of that
        .CLK_DIV (12)
    ) adc_spi (
        .clk(clk_12mhz), .rst_n(rst_n),
        .start(adc_spi_start), .hold_cs(adc_spi_hold),
        .tx_byte(adc_spi_tx), .rx_byte(adc_spi_rx),
        .busy(adc_spi_busy), .done(adc_spi_done),
        .sclk(adc_sclk), .cs_n(adc_cs_n), .mosi(adc_mosi), .miso(adc_miso)
    );

    //---------------- bias, tilt, fusion ----------------

    wire signed [15:0] gyro_x, gyro_y, gyro_z;
    wire               gyro_valid, is_still, calibrated;

    gyro_bias bias (
        .clk(clk_12mhz), .rst_n(rst_n),
        .sample_valid(sample_valid),
        .gyro_x_raw(gyro_x_raw), .gyro_y_raw(gyro_y_raw), .gyro_z_raw(gyro_z_raw),
        .gyro_x(gyro_x), .gyro_y(gyro_y), .gyro_z(gyro_z),
        .out_valid(gyro_valid), .is_still(is_still), .calibrated(calibrated)
    );

    //tilt from gravity, one angle per gyro axis. each filter has to be
    //corrected against rotation about its own axis, so pitch and roll take
    //different accel pairs
    wire signed [15:0] tilt_x, tilt_y;
    wire               tilt_done;

    tilt_angles tilt (
        .clk(clk_12mhz), .rst_n(rst_n),
        .start(gyro_valid),
        .accel_x(accel_x), .accel_y(accel_y), .accel_z(accel_z),
        .tilt_x(tilt_x), .tilt_y(tilt_y), .done(tilt_done)
    );

    wire signed [15:0] pitch, roll;
    wire               pitch_valid, roll_valid;

    complementary_filter filter_pitch (
        .clk(clk_12mhz), .rst_n(rst_n),
        .sample_valid(tilt_done),
        .gyro_rate(gyro_x), .accel_angle(tilt_x),
        .angle(pitch), .out_valid(pitch_valid)
    );

    complementary_filter filter_roll (
        .clk(clk_12mhz), .rst_n(rst_n),
        .sample_valid(tilt_done),
        .gyro_rate(gyro_y), .accel_angle(tilt_y),
        .angle(roll), .out_valid(roll_valid)
    );

    //---------------- cartridge ids, one reader per receptacle ----------------

    wire [1:0] cart_a, cart_b;
    wire       cart_a_changed, cart_b_changed;

    cartridge_id cart_recep_a (
        .clk(clk_12mhz), .rst_n(rst_n),
        .id_pins(cart_a_pins), .cart_id(cart_a), .cart_changed(cart_a_changed)
    );

    cartridge_id cart_recep_b (
        .clk(clk_12mhz), .rst_n(rst_n),
        .id_pins(cart_b_pins), .cart_id(cart_b), .cart_changed(cart_b_changed)
    );

    //---------------- packet out ----------------

    wire [7:0] uart_byte;
    wire       uart_start, uart_busy, uart_done, pkt_dropped, packet_sent;

    //digital inputs idle until the button scanner exists

    sensor_packet #(
        .DECIMATE (4)                   //800 Hz in, 200 Hz of packets out
    ) packer (
        .clk(clk_12mhz), .rst_n(rst_n),
        .sample_valid(pitch_valid),
        .accel_x(accel_x), .accel_y(accel_y), .accel_z(accel_z),
        .gyro_x(gyro_x),   .gyro_y(gyro_y),   .gyro_z(gyro_z),
        .pitch(pitch),     .roll(roll),
        .calibrated(calibrated), .is_still(is_still),
        .cart_a(cart_a),   .cart_b(cart_b),
        .stick_a_x(stick_a_x), .stick_a_y(stick_a_y),
        .stick_b_x(stick_b_x), .stick_b_y(stick_b_y),
        .cart_digital(8'd0), .extras(6'd0),
        .tx_byte(uart_byte), .tx_start(uart_start),
        .tx_busy(uart_busy), .tx_done(uart_done),
        .dropped(pkt_dropped), .packet_sent(packet_sent)
    );

    uart_tx #(
        .CLKS_PER_BIT (12)              //12 MHz / 1 Mbaud, exact
    ) serial (
        .clk(clk_12mhz), .rst_n(rst_n),
        .tx_start(uart_start), .tx_byte(uart_byte),
        .tx_serial(uart_tx_pin), .tx_busy(uart_busy), .tx_done(uart_done)
    );

    //heartbeat, divided down from 200 Hz to something visible
    reg [7:0] packet_count = 8'd0;

    always @(posedge clk_12mhz) begin
        if (!rst_n) begin
            packet_count <= 8'd0;
            led_alive    <= 1'b0;
        end else if (packet_sent) begin
            if (packet_count == 8'd99) begin
                packet_count <= 8'd0;
                led_alive    <= ~led_alive;
            end else begin
                packet_count <= packet_count + 1'b1;
            end
        end
    end

endmodule
