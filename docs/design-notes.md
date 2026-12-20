# Design Notes

A short debrief after each piece of work, newest first.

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
