/* Tilt about the X and Y axes from one accelerometer reading.

Each complementary filter needs a gravity reference for the same axis its
gyro measures. Rotation about an axis only moves gravity between the other
two, so each angle comes from a different pair:

    about X (gyro_x):  atan2( accel_y, accel_z)
    about Y (gyro_y):  atan2(-accel_x, accel_z)

Signs follow the ICM-45686 datasheet, section 11.1 (figure 14): right-handed
axes, rotation positive by the right-hand rule, and +1 g on Z lying flat.
Tipping about +Y swings gravity toward -X, hence the negation, and without it
the accel term pulls against the gyro instead of correcting it.

Two CORDICs rather than one shared. Each takes 14 clocks of a ~15000 clock
sample period, so sharing would fit easily, but it would add a sequencer and
input muxes to save one small serial block. Both start on the same pulse and
always run the same number of steps, so they finish on the same clock.

Axes are the chip's own. Mapping them to the hand happens upstream once the
board fixes how the chip sits.
*/
module tilt_angles (
    input  wire               clk,
    input  wire               rst_n,

    input  wire               start,
    input  wire signed [15:0] accel_x,
    input  wire signed [15:0] accel_y,
    input  wire signed [15:0] accel_z,

    output wire signed [15:0] tilt_x,       //rotation about X, pairs with gyro_x
    output wire signed [15:0] tilt_y,       //rotation about Y, pairs with gyro_y
    output wire               done
);

    //-32768 has no positive twin in 16 bits, so clamp rather than wrap to
    //itself, which would flip a 90 degree tilt into -90
    wire signed [15:0] accel_x_neg = (accel_x == -16'sd32768) ? 16'sd32767 : -accel_x;

    wire done_x, done_y;
    wire busy_x, busy_y;

    cordic_atan2 about_x (
        .clk(clk), .rst_n(rst_n),
        .start(start),
        .x_in(accel_z), .y_in(accel_y),
        .angle(tilt_x), .done(done_x), .busy(busy_x)
    );

    cordic_atan2 about_y (
        .clk(clk), .rst_n(rst_n),
        .start(start),
        .x_in(accel_z), .y_in(accel_x_neg),
        .angle(tilt_y), .done(done_y), .busy(busy_y)
    );

    //both are required rather than trusting one. if the two ever stopped
    //finishing on the same clock, done would never fire and the filters would
    //stall, which the testbench catches, instead of one reading a stale angle
    assign done = done_x & done_y;

endmodule
