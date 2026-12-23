# Design Notes

A short debrief after each piece of work, newest first.

## 2026-12-23: ADC sequencer, and the SPI divider bug

Status: passed on UP5K hardware. KY-023 stick A read through the MCP3204,
full travel 3 to 4095 on both axes, 1 count of noise at rest, with the IMU
stream running at 200 Hz and no packet errors.

**What it is.** `adc_sequencer` runs the MCP3204 free, CH0 to CH(N-1) and
round again, and holds the latest result for each axis. Outputs start at 2048
so the packet carries a centred stick before the first conversion. SCLK is 500
kHz (CLK_DIV 12): the datasheet gives 1.0 MHz at 2.7 V and 2.0 MHz at 5 V with
no 3.3 V figure, so this stays under the lower one. A sweep of four channels
takes 196 us in simulation, 5.1 kHz per axis, far above the 200 Hz packet.

**The bug.** `spi_master`'s divider counter was 3 bits, so any CLK_DIV above 8
never reached its terminal count and SCLK never toggled. Every testbench used
CLK_DIV 6, the IMU's value, so all of them passed. Widened to 8 bits.

**How the test catches it now.** `adc_sequencer_tb` runs the real sequencer,
`adc_controller` and `spi_master` at the ADC's own CLK_DIV 12, against an
MCP3204 model from datasheet Figure 6-1. It checks the channel mapping and
order, SCLK at or under 1 MHz and CS high for at least 500 ns. Against the old
3-bit divider it times out with 0 conversions. Lesson: test a shared module
at every parameter value the design actually uses, not only the first one.

**Trade-off.** The build went from 2985 to 3268 cells, 283 more against an
estimate of 130 to 180. The sequencer alone is 90. Probably the stick bytes were constants
before, so synthesis had folded them and their checksum terms out of the
packet; not confirmed. 61 percent, still under the 75 percent line.

**What breaks if it changes.** A CLK_DIV above 256 overflows the counter
again. A shorter gap between conversions shows up in the CS-high check. The
channel order is the axis mapping, so reordering it swaps the stick axes. The
rest values (2002/2082 here) are not 2048, so centring belongs in firmware
calibration.

## 2026-12-22: IMU bring-up on the UP5K board

Status: passed on UP5K hardware. IMU over SPI, the complementary filter and
the tilt fix below. UART proven to the analyser; the ESP32 end is still to do.

**What happened.** Every IMU read returned twelve 0x00 bytes, even though the
FPGA sent the right bytes. The analyser showed MISO idling high and going low
only while CS was low, so the IMU was powered and in SPI mode, answering
with zeros. With the Click wired straight to the FPGA header, with no
breadboard and no probes on SPI, it returned real data: 1002 packets, 0
errors, 1.001 g, and pitch and roll within 0.2 deg of the accel.

**Worth remembering.** Long breadboard paths and probe leads on SPI gave
all-zero reads, and nothing in the RTL was wrong. The logic was already
proven on the iCEstick, so the fault had to be in what changed, and that was
the physical path. Also, an idle MISO reads 0xFF on this part, because of
its internal pull-up, so steady zeros mean the IMU is driving the line.

**What stays.** A WHO_AM_I read at power-up (0x72, expect 0xE9) in its own CS
frame, before the setup writes, kept as a permanent boot check. It tells
"not hearing commands" apart from "hearing them but not configured" in one
read. Simulation only so far: the passing hardware run used the 2026-12-20
build, which came before it.

## 2026-12-20: pitch and roll each get their own tilt

Status: `tilt_angles_tb` passes 10 of 10, and the UP5K build passes timing.
Passed on UP5K hardware on 2026-12-22: pitch -8.2 deg and roll -36.7 deg,
both within 0.2 deg of the accel.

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
