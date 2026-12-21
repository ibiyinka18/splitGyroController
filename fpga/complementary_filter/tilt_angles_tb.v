`timescale 1ns/1ps
/* Checks tilt_angles, and that each tilt agrees with its gyro once fused.

Expected values come from the ICM-45686 datasheet, section 11.1, not from the
module: right-handed axes, +1 g on Z lying flat, rotation positive by the
right-hand rule. Rotating the chip by theta about an axis puts gravity at

    about +X:  ( 0,          g*sin(theta),  g*cos(theta) )
    about +Y:  ( -g*sin(theta),  0,         g*cos(theta) )

Static checks tip about one axis and expect that tilt to read theta and the
other to stay at zero. That is the check the old wiring fails, where both
filters got atan2(accel_x, accel_z).

The tracking checks spin the chip at a steady rate about each axis, feeding
the matching gyro rate and gravity vector into a real complementary_filter.
With the signs right the fused angle stays on the true one. With the accel
sign flipped it lags by tens of degrees within half a second.

$sin and $cos here are simulation only.
*/
module tilt_angles_tb;

    localparam CLK_PERIOD = 83.333;

    localparam real G     = 8000.0;    //any scale works, atan2 only sees the ratio
    localparam real PI    = 3.14159265358979;
    localparam real UNITS = 32768.0 / 180.0;   //angle LSB per degree

    //static: a quarter degree, as in cordic_atan2_tb
    localparam TOL_STATIC = 50;
    //tracking: one degree
    localparam TOL_TRACK  = 182;

    //90 deg/s at the datasheet's 16.4 LSB per deg/s, the +/-2000 dps range
    //the filter's GYRO_SCALE assumes
    localparam real RATE_DPS   = 90.0;
    localparam signed [15:0] RATE_LSB = 16'sd1476;
    localparam real SAMPLE_HZ  = 800.0;
    localparam      SAMPLES    = 400;      //half a second, 45 degrees

    reg clk = 1'b0;
    reg rst_n;
    always #(CLK_PERIOD/2) clk = ~clk;

    reg               start;
    reg  signed [15:0] ax, ay, az;
    reg  signed [15:0] gx, gy;
    wire signed [15:0] tilt_x, tilt_y;
    wire               done;

    tilt_angles dut (
        .clk(clk), .rst_n(rst_n),
        .start(start),
        .accel_x(ax), .accel_y(ay), .accel_z(az),
        .tilt_x(tilt_x), .tilt_y(tilt_y), .done(done)
    );

    wire signed [15:0] fused_x, fused_y;
    wire               valid_x, valid_y;

    complementary_filter filter_x (
        .clk(clk), .rst_n(rst_n),
        .sample_valid(done),
        .gyro_rate(gx), .accel_angle(tilt_x),
        .angle(fused_x), .out_valid(valid_x)
    );

    complementary_filter filter_y (
        .clk(clk), .rst_n(rst_n),
        .sample_valid(done),
        .gyro_rate(gy), .accel_angle(tilt_y),
        .angle(fused_y), .out_valid(valid_y)
    );

    integer errors = 0;
    integer checks = 0;

    initial begin
        $dumpfile("tilt_angles_tb.vcd");
        $dumpvars(0, tilt_angles_tb);
    end

    function integer absdiff(input integer a, input integer b);
        absdiff = (a > b) ? a - b : b - a;
    endfunction

    //one conversion, then wait for both angles
    task convert(input signed [15:0] x, input signed [15:0] y, input signed [15:0] z);
        begin
            @(negedge clk);
            ax = x; ay = y; az = z;
            start = 1'b1;
            @(negedge clk);
            start = 1'b0;
            wait (done);
            //the filters latch on the edge after done, so wait past it
            @(negedge clk);
            @(negedge clk);
        end
    endtask

    task check_static(input [8*24-1:0] name,
                      input signed [15:0] x, input signed [15:0] y, input signed [15:0] z,
                      input integer want_x, input integer want_y);
        begin
            convert(x, y, z);
            checks = checks + 1;
            if (absdiff(tilt_x, want_x) > TOL_STATIC || absdiff(tilt_y, want_y) > TOL_STATIC) begin
                $display("  FAIL  %0s  tilt_x %6d (want %6d)  tilt_y %6d (want %6d)",
                         name, tilt_x, want_x, tilt_y, want_y);
                errors = errors + 1;
            end else begin
                $display("  pass  %0s  tilt_x %6d  tilt_y %6d", name, tilt_x, tilt_y);
            end
        end
    endtask

    //spin about one axis from 0 and compare the fused angle with the truth
    //every sample. axis 0 is X, 1 is Y
    task check_tracking(input integer axis);
        integer n, worst, err, truth;
        real theta;
        begin
            //clear the filters' state left by the previous run
            rst_n = 1'b0;
            repeat (2) @(negedge clk);
            rst_n = 1'b1;
            @(negedge clk);

            worst = 0;
            gx = (axis == 0) ? RATE_LSB : 16'sd0;
            gy = (axis == 1) ? RATE_LSB : 16'sd0;

            for (n = 1; n <= SAMPLES; n = n + 1) begin
                theta = RATE_DPS * n / SAMPLE_HZ;          //degrees
                if (axis == 0)
                    convert(16'sd0,
                            $rtoi(G * $sin(theta * PI / 180.0)),
                            $rtoi(G * $cos(theta * PI / 180.0)));
                else
                    convert($rtoi(-G * $sin(theta * PI / 180.0)),
                            16'sd0,
                            $rtoi(G * $cos(theta * PI / 180.0)));

                truth = $rtoi(theta * UNITS);
                err = absdiff((axis == 0) ? fused_x : fused_y, truth);
                if (err > worst) worst = err;
            end

            checks = checks + 1;
            if (worst > TOL_TRACK) begin
                $display("  FAIL  spin about %s at %0d deg/s: worst error %0d LSB (%0.2f deg)",
                         (axis == 0) ? "X" : "Y", $rtoi(RATE_DPS), worst, worst / UNITS);
                errors = errors + 1;
            end else begin
                $display("  pass  spin about %s at %0d deg/s: worst error %0d LSB, other axis %0d",
                         (axis == 0) ? "X" : "Y", $rtoi(RATE_DPS), worst,
                         (axis == 0) ? fused_y : fused_x);
            end

            gx = 16'sd0;
            gy = 16'sd0;
        end
    endtask

    initial begin
        rst_n = 1'b0;
        start = 1'b0;
        ax = 16'sd0; ay = 16'sd0; az = 16'sd0;
        gx = 16'sd0; gy = 16'sd0;
        repeat (4) @(negedge clk);
        rst_n = 1'b1;
        repeat (2) @(negedge clk);

        $display("");
        //                name                 ax      ay      az    tilt_x  tilt_y
        check_static("flat",                    0,      0,   8000,      0,      0);
        check_static("+30 about X",             0,   4000,   6928,   5461,      0);
        check_static("-30 about X",             0,  -4000,   6928,  -5461,      0);
        check_static("+30 about Y",         -4000,      0,   6928,      0,   5461);
        check_static("-30 about Y",          4000,      0,   6928,      0,  -5461);
        //past upside down Z goes negative, so the other axis reads 180, not 0.
        //a limit of taking each tilt against Z alone
        check_static("+150 about X",            0,   4000,  -6928,  27307,  32767);
        //80 rather than 90: at 90 the other pair is atan2(0, 0), undefined
        check_static("+80 about Y",         -7878,      0,   1389,      0,  14564);
        //-accel_x has to clamp, or it wraps back to -32768 and reads -80
        check_static("+80 about Y, -32768", -32768,     0,   5778,      0,  14564);

        check_tracking(0);
        check_tracking(1);

        $display("");
        if (errors == 0) $display("  *** ALL %0d CHECKS PASS ***", checks);
        else             $display("  *** %0d of %0d CHECKS FAILED ***", errors, checks);
        $display("");
        $finish;
    end

    //never let a stuck handshake hang the run
    initial begin
        #200_000_000;
        $display("  *** TIMEOUT ***");
        $finish;
    end

endmodule
