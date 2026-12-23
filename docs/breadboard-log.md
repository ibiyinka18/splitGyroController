# Breadboard Validation Log

Tracks live status of the 21 subsystems that must be validated before the
boards are ordered, numbered as in the README's Validation Plan. The README
is the source of truth for the design; this file is the record of what has
actually been tested.

Status values: `Not started` / `In progress` / `Sim verified` / `Blocked` / `Passed`

`Sim verified` means the testbench passes but it has never run on hardware.
That distinction matters: the IMU byte-order bug passed simulation because
the fake device encoded the same wrong assumption the design did.

> **Recovery note, 2026-12-19.** The development machine failed in December
> 2026 and this file had not been pushed. It was rebuilt from a copy saved on
> 2026-11-22 plus session records. Anything marked *(not recovered)* existed
> in the lost version and could not be reconstructed.

| # | Subsystem | Status | Last updated | Notes |
|---|---|---|---|---|
| 1 | FPGA-to-IMU SPI communication | **Passed** | 2026-12-22 | iCEstick, 2026-11-04: RX verified from a 21,237-sample capture, accel magnitude 4137 against 4096 for 1g; byte-order bug found and fixed from that data. UP5K, 2026-12-22: 1002 packets, 0 errors, accel magnitude 4099 counts (1.001 g), gyro near zero with noise. Needed the Click wired straight to the FPGA header; see the session log |
| 2 | Complementary filter (RTL) | **Passed** | 2026-12-22 | On UP5K hardware with the tilt fix (pitch and roll each from their own accel pair): pitch -8.2 deg and roll -36.7 deg, both within 0.2 deg of the accel-only tilt |
| 3 | FPGA-to-ESP32 UART communication | **Passed** | 2026-12-22 | ESP32-S3-DevKitC receiving on GPIO18 from UP5K J3 16A at 1 Mbaud, direct jumper plus ground: 200 Hz, bad 0, drop 0, ovr 0. At rest accel +0.88 -0.16 +0.44 g (0.997 g total), gyro 0.1 to 0.2 dps, pitch -20.0 and roll -63.5 deg, matching atan2 of the accel to 0.1 deg. Angles tracked when tilted, gyro up to 87 dps. Earlier: the analyser read 408 packets with 0 checksum errors at 200 Hz |
| 4 | USB HID dongle enumeration | Not started | — | Firmware unwritten |
| 5 | Wired docked HID from the right half | Not started | — | Firmware unwritten |
| 6 | ESP-NOW from each half to the dongle | Not started | — | Firmware unwritten |
| 7 | Right-to-left control channel | Not started | — | Firmware unwritten |
| 8 | Joystick ADC acquisition | **Passed** | 2026-12-23 | KY-023 on MCP3204 CH0/CH1, CH2/CH3 grounded, one jumper per line to UP5K J3, 3.3 V from J3. Stick A at rest 2002/2082 with 1 count of noise, full travel 3 to 4095 on both axes, axes independent, returns to centre. 200 Hz, bad 0, drop 0, ovr 0 throughout, with the IMU running (0.99 g, angles matching accel) |
| 9 | Hall-effect trigger sensing | Not started | — | DRV5055A1QLPG x12 on hand - the real part, not a proxy. Testable now |
| 10 | Digital button scanning | Not started | — | ESP32 firmware, not RTL. Tactile switches on hand |
| 11 | Dock-contact charging | Not started | — | Pogo pair and TP4056 on hand. Proves the handoff only; power-path behaviour needs the real charger |
| 12 | Cartridge-detection logic | Sim verified | 2026-11-09 | cartridge_id passes; needs four jumper wires to confirm on hardware |
| 13 | FPGA configuration by the ESP32 | Not started | — | UP5K board on hand, so unblocked. CRESET_B at J11, CDONE at J28, SPI via the U6 PMOD socket |
| 14 | Profile storage and switching | Not started | — | Firmware unwritten |
| 15 | Pairing | Not started | — | Needs the third ESP32 for the dongle side |
| 16 | Keyboard-and-mouse profile | Not started | — | Firmware unwritten |
| 17 | HID descriptor validation | Not started | — | Descriptors written, never run through a parser |
| 18 | Flashing routes for both hands | Not started | — | Needs the real boards |
| 19 | Native reading of the motion axes by a host | Not started | — | Expected result is that none will |
| 20 | Dock contact life | Not started | — | 500 cycles. Needs the dock contacts, not on hand |
| 21 | Cartridge seating | Not started | — | Needs the cartridge contacts and a printed pocket |

---

## Open work items

**Packet format item** *(start of this entry not recovered)*. The surviving
text ends: "...the link silently desyncs." Touches: `sensor_packet.v` and its
testbench, `fpga_link.c`.

**Config protocol.** Reachable two ways and both have to work: over USB
directly when wired, and relayed through the dongle over ESP-NOW when not.
Unwritten.

**Bitstream packaging.** A build step that turns the FPGA bitstream into
something the firmware can embed and stream out at boot. Without it there
is no mechanism behind subsystem 13, only a `.bin` sitting in `build/`.

Items W14 and W15 *(not recovered)*.

---

## Measurements still owed

**FPGA current draw.** The battery capacity is provisional because this has
never been measured, and the datasheet cannot settle it: FPGA-DS-02008-2.4
Table 4.6 has a Typ column only - no Max anywhere, and no VCC_PLL row at
all - taken at 0 MHz with a blank pattern and outputs tri-stated, which is
not an operating budget. Two footnotes that do bite: slave SPI mode, which
this design uses, may draw 25% more than the quoted master-SPI figures, and
higher decoupling capacitance raises the 12 mA core startup peak.

The best real figure available is third-party measured data
(github.com/tinyvision-ai-inc/ice40_power, Joulescope on the core rail):
the internal oscillator at 12 MHz driving a 24-bit counter draws 645 uA.
Working budget is 5 mA on the 1.2 V rail, expecting to measure 1-3 mA.

Measure the FPGA alone first, through the breakout's sense test points,
then whole-hand draw on the bench PSU. Estimated draw of 80-150 mA gives
roughly 8-15 h from 1200 mAh as a naive figure, and the measurement
replaces it.

**ESP-NOW jitter distribution**, with two transmitters live. This sets the
fast hand's report rate, which is bounded by jitter rather than throughput -
see the rate discussion in `firmware/common/chunk.h`.

**Cartridge seating height.** The cartridge spring pin (Same Sky
CPG-14-SMT-B) compresses only 0.5-0.7 mm, so the printed pocket has to seat
the cartridge within about a quarter millimetre. Check on the first printed
pocket.

**Dock contact cycle test.** 500 dock and undock cycles on the bridge pins
(Same Sky CPG-05-TH-B), checking contact resistance before and after.

---

## Claims to verify before relying on them

| # | Claim | Why it matters |
|---|---|---|
| V1 | SDL's controller GUID encodes bus type, so USB and BLE may need separate mapping entries | decides how many mappings to submit |
| V2 | Zephyr's USB HID device stack works on the ESP32-S3 | the whole dongle depends on it - test early. ESP-NOW itself is already confirmed; the official Zephyr sample builds for this exact board |
| V3 | ADC2 is unusable while the WiFi radio is active on the S3 | assumed from ESP32 behaviour rather than measured on the S3. It is why the triggers sit on ADC1, and the README states it as fact |
| V4 | MCP320x maximum SPI clock at 3.3 V | sets CLK_DIV for the ADC bus. **Answered:** the MCP3204 datasheet (DS21298E) gives 1.0 MHz at 2.7 V and 2.0 MHz at 5 V, with no 3.3 V figure, so 1.0 MHz is treated as the limit. The design runs at 500 kHz, which passed on hardware on 2026-12-23 |

---

## Session log

Newest entry first. One entry per work session: what was attempted, what
passed or failed, what's next.

## 2026-12-23, joystick ADC

The ADC pipeline passed on hardware: subsystem 8 passed.

- KY-023 on MCP3204 CH0/CH1, CH2/CH3 grounded. ADC on a breadboard, one
  jumper per line to UP5K J3 (22A clock, 23B DIN, 24A DOUT, 25B CS), 3.3 V
  from J3.
- Stick A at rest 2002/2082, 1 count of noise. Full travel 3 to 4095 on both
  axes, axes independent, returns to centre.
- 200 Hz, bad 0, drop 0, ovr 0 throughout, IMU running at the same time
  (0.99 g, angles matching accel).
- Needed the SPI divider fix first: the old 3-bit counter never let the ADC
  clock run at CLK_DIV 12. See the design notes.

## 2026-12-22, ESP32 link

The ESP32 received the FPGA's packets: subsystem 3 passed.

- ESP32-S3-DevKitC on GPIO18, from UP5K J3 16A, direct jumper plus ground.
- 200 Hz, bad 0, drop 0, ovr 0. Pitch -20.0 and roll -63.5 deg at rest,
  matching atan2 of the accel to 0.1 deg. Angles tracked when tilted.
- The first USB cable to the ESP32 was charge-only. Use a data cable.

## 2026-12-21 to 2026-12-22

First bring-up of the full pipeline on the UP5K board.

- UART at 1 Mbaud passed to the analyser: 408 packets, 0 checksum errors,
  200 Hz.
- IMU reads came back as twelve 0x00 bytes every time, with the setup bytes
  correct on MOSI. MISO idled high on the IMU's pull-up and went low only
  while CS was low, so the IMU was powered and answering, but with zeros.
- Cause: wiring. With the Click wired straight to the FPGA header
  (female-to-female, no breadboard, no probes on SPI) it returned real data:
  1002 packets, 0 errors, accel magnitude 4099 counts (1.001 g).
- Pitch -8.2 deg and roll -36.7 deg, both within 0.2 deg of the accel. First
  hardware run of the filter and of the tilt fix.
- Added a WHO_AM_I read (register 0x72, expect 0xE9) at power-up, kept as a
  permanent boot check. Not yet observed on hardware: the working capture was
  taken with the build flashed on 2026-12-20, before WHO_AM_I existed, and
  with no probe on SPI.

Lesson: long breadboard paths and probe leads on SPI gave all-zero reads at
1 MHz. Keep the IMU wiring short and direct, and take the probes off SPI once
the bus is proven.

Next: the ESP32 receiving the packets (subsystem 3).

## 2026-12-19

Recovery session. Development Mac failed; nothing after the 2026-11-22 push
survived on disk. Repository re-cloned onto a Windows machine. `.gitignore`
recreated (it had never been pushed). This log rebuilt as described in the
recovery note at the top.

Lost with the Mac:
- the KiCad project for the right motherboard. The power sheet has since been
  redrawn from the netlist in `docs/schematic-right-motherboard.md` and passes
  the rule check with 0 errors and 0 warnings. The FPGA sheet had been started
  and is still to be redrawn.
- `CLAUDE.md` and the local datasheet folder (both ignored, both replaceable).

To check against the repository: whether `fpga/top/up5k_evn.pcf` and the
board switch in `fpga/top/build.sh` were in the last push.

## 2026-11-22 to 2026-11-30 (reconstructed from session records)

- Wrote `fpga/top/up5k_evn.pcf` for the iCE40UP5K-B-EVN from the board user
  guide's schematic. Clock on pin 35 (needs J51 shunted). IMU SPI on the four
  free U6 PMOD pins 27/26/32/31, ADC SPI on J3 pins 12/21/13/20, cartridge
  IDs on 19/18/11/10, UART TX on 9, external alive LED on 6.
- `build.sh` became a board switch: `up5k` (default) or `icestick`, with an
  optional `prog`. Both targets built with no board attached. UP5K: 2516 of
  5280 LUTs (47%), 21.5 to 23 MHz against a 12 MHz requirement.
- Soldered headers onto the UP5K breakout. Continuity checked on the PMOD
  socket pins. Still owed before first power-up: continuity sweep on J3, J2,
  header A and J1, and a check that no rail is shorted to ground.
- Closed the dock mechanism (magnets, spring pins on the bridge only, ground
  pins raised so ground makes first) and the cartridge mechanism (push down,
  magnet seats, twist-lock ring; spring pins in the motherboard pocket, flat
  pads on the cartridge). Details in the README.
- Power chain fixed and drawn: USB-C, WS3222D over-voltage protection,
  TPS2116 mux, BQ24074 charger, TLV755 regulators for 1.2 V and two 3.3 V
  rails. Details in the README.
- Nothing new was validated on hardware in this period, so the status table
  above is unchanged from 2026-11-09.

## 2026-11-02

Built out the rest of the FPGA pipeline and got the first hardware run.

Written and simulation-verified this session:
- `gyro_bias` - zero-rate offset removal with stillness-detected auto-recal
- `cordic_atan2` - atan2 with no multiplier, 16 vectors checked against real
  atan2 across all four quadrants, worst error 0.022 deg
- `complementary_filter` - gyro/accel fusion, one shift for the blend
- `uart_tx` + `sensor_packet` - 21-byte framed packet at 200 Hz

Bugs found and fixed:
- `imu_controller` was free-running at 9.6 kHz instead of the 800 Hz ODR,
  which would have flooded the uart 4x over its capacity. Added a WAIT_SAMPLE
  state paced off a timer that runs start-of-read to start-of-read; measured
  800.0 Hz exactly afterwards.
- `sensor_packet` resent byte 0 forever: uart_tx drops tx_busy and raises
  tx_done on the same edge, so an if/else on those always took the first arm.
  Split into a `byte_pending` flag.
- Decimation only counted samples arriving while idle, so samples landing
  mid-packet were lost from the count and the output rate was wrong.
- `top.v` read `packer.byte_index` as a hierarchical reference. Legal in
  simulation, but yosys created an undriven wire of that literal name, so the
  heartbeat LED never toggled. Replaced with a `packet_sent` output port.

Hardware state: iCEstick flashed, D5 heartbeat blinking, analyser confirms
SCLK at 1 MHz, correct CS framing and the right config bytes on MOSI with no
IMU attached. Receive path still unproven.

Resource note: the full design needs ~1700 LUTs against the HX1K's 1280, so
`gyro_bias`, `cordic_atan2` and `complementary_filter` are left out of the
iCEstick build (pitch/roll transmit as zero). iCE40UP5K-B-EVN ordered; it has
the same 12 MHz clock so no parameter changes are needed.

Still outstanding: `gyro_bias` has no testbench. Subsystem 10 (cartridge
detection) not started.
