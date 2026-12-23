/* Steps adc_controller through the stick channels and holds the latest value
of each.

Channel map, one stick per receptacle:

    CH0  stick A x        CH2  stick B x
    CH1  stick A y        CH3  stick B y

Reads CH0 up to CH(N_CHANNELS-1) in order and repeats, free-running. Every
channel is read whatever the cartridge ids say: the packet always carries
both sticks, and the ids tell the firmware which one is real. Choosing
channels from the ids here would only move that decision somewhere it can
less easily be seen.

At 500 kHz a conversion is 24 clocks of sclk plus handshake and the gap,
49 us in simulation, so four channels come round every 196 us, 5.1 kHz per
axis against 200 Hz of packets. Each packet carries a value at most ~0.2 ms
old.

Each output register changes in a single clock, so the packet never catches
half a value. x and y of one stick come from conversions ~50 us apart,
which does not matter for a thumbstick.
*/
module adc_sequencer #(
    //channels read per sweep, from CH0 up. 2 reads stick A only, and stick B
    //then holds IDLE_VALUE
    parameter       N_CHANNELS = 4,

    //clocks to wait after a conversion before starting the next. the
    //MCP3204 needs CS high for at least 500 ns between conversions (tCSH,
    //datasheet timing table). the handshake alone leaves it high for only
    //3-5 clocks, 250-420 ns at 12 MHz, so 8 more puts it past 1 us
    parameter       GAP_CLKS = 8,

    //what each output reads before its first conversion lands: mid scale,
    //a centred stick
    parameter [11:0] IDLE_VALUE = 12'd2048
) (
    input  wire        clk,
    input  wire        rst_n,

    //to adc_controller
    output reg         adc_start,
    output reg  [2:0]  adc_channel,
    input  wire        adc_done,
    input  wire [11:0] adc_result,

    output reg  [11:0] stick_a_x,
    output reg  [11:0] stick_a_y,
    output reg  [11:0] stick_b_x,
    output reg  [11:0] stick_b_y
);

    localparam GAP  = 1'b0;     //cs held high between conversions
    localparam BUSY = 1'b1;     //a conversion is in flight

    reg       state;
    reg [7:0] gap_count;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state       <= GAP;
            gap_count   <= 8'd0;
            adc_start   <= 1'b0;
            adc_channel <= 3'd0;
            stick_a_x   <= IDLE_VALUE;
            stick_a_y   <= IDLE_VALUE;
            stick_b_x   <= IDLE_VALUE;
            stick_b_y   <= IDLE_VALUE;
        end else begin
            adc_start <= 1'b0;          //one-clk pulse

            case (state)

            GAP: begin
                if (gap_count == GAP_CLKS - 1) begin
                    gap_count <= 8'd0;
                    adc_start <= 1'b1;  //adc_controller latches adc_channel here
                    state     <= BUSY;
                end else begin
                    gap_count <= gap_count + 1'b1;
                end
            end

            BUSY: begin
                if (adc_done) begin
                    case (adc_channel)
                        3'd0:    stick_a_x <= adc_result;
                        3'd1:    stick_a_y <= adc_result;
                        3'd2:    stick_b_x <= adc_result;
                        default: stick_b_y <= adc_result;
                    endcase

                    adc_channel <= (adc_channel == N_CHANNELS - 1) ? 3'd0
                                                                   : adc_channel + 1'b1;
                    state <= GAP;
                end
            end

            endcase
        end
    end

endmodule
