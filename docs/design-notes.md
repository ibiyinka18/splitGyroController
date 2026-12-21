# Design Notes

A short debrief after each piece of work, newest first.

## 2026-12-20: pitch and roll each get their own tilt

Status: simulation only. `tilt_angles_tb` passes 10 of 10, and the UP5K build
passes timing. Not yet run on hardware.

**What it is.** Each complementary filter corrects one gyro axis against the
tilt about that same axis. Both filters had been fed atan2(accel_x, accel_z),
the tilt about Y, so pitch was corrected against the wrong axis. Now pitch
uses atan2(accel_y, accel_z) and roll uses atan2(-accel_x, accel_z). The signs
come from the ICM-45686 datasheet, section 11.1: right-handed axes, and +1 g on
Z when lying flat. Tipping about +Y swings gravity toward -X, hence the
negation. -32768 is clamped before it is negated, since it has no positive
value in 16 bits.

**Worth remembering.** The bug sat in `top_up5k.v`, which has no testbench,
so every module passed on its own. The test spins the chip at 90 deg/s with
gyro and gravity worked out from the datasheet, and checks the fused angle
against the true angle: within 3 LSB, about 0.02 deg. With the negation
removed, the Y axis drifts 15.5 deg off in half a second.

**Trade-off.** Two CORDICs rather than one shared. The second cost 539 cells,
taking the build from 2447 to 2986 of 5280. That is far more than expected,
probably because of the variable shifters, though not confirmed. Decision: keep
two unless the chip passes about 75 percent, then share one, since a CORDIC
uses 14 clocks of a sample period of about 15000.

**Known limit.** Each tilt is measured against Z alone, so past 90 deg of
pitch the roll tilt reads 180 instead of 0. Using atan2(-accel_x,
sqrt(accel_y^2 + accel_z^2)) for roll would fix it, at the cost of a square
root. Left as is, since the controller is rarely held upside down.

**What breaks if it changes.** Flip either sign and the accel term pulls
against the gyro, so the angle lags or settles at the wrong value. Mounting
the chip rotated on the PCB changes which axes pair up. That mapping belongs
in front of `tilt_angles`.

## 2026-12-19: sensor packet v2, 21 to 31 bytes

Status: verified in simulation and compiled for both FPGA boards and the
ESP32-S3. Not yet run on hardware.

**What it is.** The FPGA-to-ESP32 packet now carries both receptacles' sticks,
the cartridge lines and the right hand's six extra buttons, as well as motion.
The first version had nowhere to put them, although the design always sent
those inputs through the FPGA. At 1 Mbaud a packet takes 0.31 ms, so it would
still fit inside the IMU's 1.25 ms sample period if the rate went up.

**Trade-off.** Both sticks are always sent, which costs 4 bytes over sending
only the fitted one. In return the layout is fixed, both hands share it, and
any mix of cartridges works. The cartridge ids say which stick is real.

**Worth remembering.** The layout is written twice, in Verilog and in C, and
each side can pass its own tests while disagreeing with the other. The check
that matters is feeding the bytes the simulated FPGA sends into the real C
parser.

**What breaks if it changes.** `sensor_packet.v` and `fpga_link.c` must agree
on length and offsets. With the wrong length the checksum rejects nearly every
packet. With swapped fields the checksum still passes and the values are
quietly wrong.

**Still idle.** The stick and button fields carry fixed values until the ADC
sequencer and the button scanner are written.
