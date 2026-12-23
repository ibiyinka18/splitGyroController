/* Reads one channel of an MCP3204 or MCP3208 over SPI.

Does for the ADC what imu_controller does for the IMU: knows this device's
framing and drives spi_master as a dumb byte pipe. spi_master itself is
unchanged - a second instance of the same module on a separate bus.

The conversion takes three bytes because the 12-bit result straddles them:

    byte 1 out:  0 0 0 0 0 START SGL/DIFF D2
    byte 2 out:  D1 D0 x x x x x x     <- null bit, then result bits 11..8
                                          in the low nibble
    byte 3 out:  x x x x x x x x       <- result bits 7..0 arrive here

Single-ended mode throughout (SGL/DIFF = 1), since a thumbstick axis is a
voltage against ground rather than a differential pair.

The MCP3204 ignores D2 and has four channels; the MCP3208 uses all three bits
for eight. The framing is otherwise identical, so this drives either.

Samples one channel per start pulse rather than scanning. Which channels are
live depends on the cartridge id, and that knowledge lives elsewhere - baking
a scan order in here would couple this module to a decision it cannot see.
*/
module adc_controller (
    input  wire        clk,
    input  wire        rst_n,

    input  wire        start,          //pulse one clk to begin a conversion
    input  wire [2:0]  channel,        //0-7 on a 3208, 0-3 on a 3204

    output reg  [11:0] result,
    output reg         done,           //one-clk pulse when result is valid
    output reg         busy,

    //to this adc's own spi_master instance. separate bus from the IMU, since
    //the MCP320x tops out around 1-2 MHz against the IMU's 24, and sharing
    //would put conversions in contention with sensor bursts
    output reg         spi_start,
    output reg  [7:0]  spi_tx_byte,
    output reg         spi_hold_cs,
    input  wire [7:0]  spi_rx_byte,
    input  wire        spi_done
);

    //byte 1: five leading zeros, then start=1 and single-ended=1, then the
    //top channel bit. leading zeros matter - the device ignores everything
    //until it sees the start bit, so they give it time to notice CS fell
    localparam [7:0] CMD_LEADIN = 8'b0000_0110;

    localparam [1:0] IDLE  = 2'd0;
    localparam [1:0] CMD   = 2'd1;     //byte 1
    localparam [1:0] HIGH  = 2'd2;     //byte 2, upper result bits come back
    localparam [1:0] LOW   = 2'd3;     //byte 3, lower result bits come back

    reg [1:0] state;
    reg       pending;                 //a byte is currently in flight
    reg [2:0] chan_latched;
    reg [3:0] result_high;             //bits 11..8 held between bytes

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state        <= IDLE;
            pending      <= 1'b0;
            spi_start    <= 1'b0;
            spi_tx_byte  <= 8'd0;
            spi_hold_cs  <= 1'b0;
            result       <= 12'd0;
            result_high  <= 4'd0;
            chan_latched <= 3'd0;
            done         <= 1'b0;
            busy         <= 1'b0;
        end else begin
            spi_start <= 1'b0;         //both are one-clk pulses
            done      <= 1'b0;

            case (state)

            IDLE: begin
                busy <= 1'b0;
                if (start) begin
                    chan_latched <= channel;
                    busy         <= 1'b1;
                    state        <= CMD;
                end
            end

            //byte 1: lead-in, start bit, single-ended, and channel bit 2
            CMD: begin
                if (!pending) begin
                    spi_tx_byte <= {CMD_LEADIN[7:1], chan_latched[2]};
                    spi_hold_cs <= 1'b1;        //hold across all three bytes
                    spi_start   <= 1'b1;
                    pending     <= 1'b1;
                end else if (spi_done) begin
                    pending <= 1'b0;
                    state   <= HIGH;
                end
            end

            //byte 2: remaining channel bits in the top two positions, then
            //don't-cares. with the command framed this way the device's
            //reply lands so that the low nibble of this byte holds result
            //bits 11..8, and the whole of byte 3 holds bits 7..0
            HIGH: begin
                if (!pending) begin
                    spi_tx_byte <= {chan_latched[1:0], 6'b000000};
                    spi_hold_cs <= 1'b1;
                    spi_start   <= 1'b1;
                    pending     <= 1'b1;
                end else if (spi_done) begin
                    result_high <= spi_rx_byte[3:0];
                    pending     <= 1'b0;
                    state       <= LOW;
                end
            end

            //byte 3: nothing to send, result bits 7..0 come back
            LOW: begin
                if (!pending) begin
                    spi_tx_byte <= 8'h00;
                    spi_hold_cs <= 1'b0;        //release after this byte
                    spi_start   <= 1'b1;
                    pending     <= 1'b1;
                end else if (spi_done) begin
                    result  <= {result_high, spi_rx_byte};
                    pending <= 1'b0;
                    done    <= 1'b1;
                    busy    <= 1'b0;
                    state   <= IDLE;
                end
            end

            endcase
        end
    end

endmodule
