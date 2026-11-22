# Pin Assignment

Draft, 2026-11-22. Every signal on both hands, with the strapping and
analogue-converter constraints applied, and the cartridge inputs on the FPGA
where the architecture always said they belonged.

This exists because the bridge connector cannot be drawn until the pin count
is known to close.

---

## Constraints applied

**ESP32-S3-MINI-1-N8** exposes 39 GPIOs.

| Constraint | Effect |
|---|---|
| ADC1 is **GPIO1–GPIO10 only** | The three analogue inputs must land in that range. ADC2 shares hardware with the radio and is unusable while ESP-NOW is live. |
| USB is fixed to **GPIO19/20** | Not reassignable; the peripheral is bonded to those pins. |
| Strapping pins **IO0, IO3, IO45, IO46** | Sampled at reset. IO0 has a weak pull-up, IO45/46 weak pull-downs, IO3 floats. Avoided for anything that must be driven or read at reset. |
| **IO0 specifically** | Its reset pull-up would beat the charger's ≈285 kΩ internal pull-down, so it must not carry a charger enable. |
| UART0 console on **IO43/44** | **Assigned, not slack.** The usual fallback is USB-Serial-JTAG, but that peripheral shares IO19/20 with the USB OTG peripheral and only one may run — OTG is carrying HID, so there is no USB console. UART0 is therefore the only debug path on an assembled board, and losing it means no serial debugging on finished hardware. |
| **-N8, not -N4R2** | The N4R2's embedded PSRAM takes IO26 and the octal variants take IO33–37. The N8 frees all of them. |

**iCE40UP5K-SG48** has 39 usable I/O. Clock must land on a global buffer
input: **pin 20, 35, 37 or 44**.

---

## Why the cartridge inputs are on the FPGA

Not a pin-count workaround. Role 2 is specified as *read the cartridge
hardware ID, then route those inputs to either the analogue pipeline or
digital scanning*. If the cartridge lines terminate on the microcontroller,
there is nothing left for the FPGA to route — role 2 collapses into reading
one pin and reporting it, which is a GPIO read rather than a hardware role.

The two-concurrent-roles claim is the sentence the FPGA's presence rests on.
Terminating those lines on the microcontroller would make half of it untrue.

So the cartridge digital inputs — the D-pad's four directions, the stick
click — arrive at the FPGA alongside the hardware ID and travel to the
microcontroller over the UART that already exists. The buttons fixed to the
motherboard stay on the microcontroller, where the shortest path to the
radio is what matters.

---

## Right hand — ESP32-S3

27 of 39 assigned, with six genuine spares plus the four strapping pins.

The seven extra inputs are **not** here. They go to the FPGA, which has
eighteen pins free on the same board and is already running a debounced
scanner for the cartridge lines — so this is the same block with more
inputs rather than new logic. Fingers will not notice the extra millisecond
of riding the serial link that already exists, and leaving the
microcontroller at 33 of 39 was a closed fit rather than a comfortable one.

| GPIO | Signal | Note |
|---|---|---|
| 1 | `RT_ANALOG` | ADC1_CH0, Hall trigger |
| 2 | `VBAT_SENSE` | ADC1_CH1, through a 2:1 divider — 4.2 V would otherwise exceed the range |
| 4 | `V33_SENSE` | ADC1_CH3, 2:1 divider. Reads the **quiet** 3.3 V rail — the FPGA's, not the microcontroller's own. The pin exists to confirm the FPGA is safe to configure, so reading the wrong rail would confirm nothing |
| 5 | `FPGA_SCK` | bitstream push, slave SPI |
| 6 | `FPGA_SDI` | ESP32 → FPGA |
| 7 | `FPGA_SS_B` | |
| 8 | `FPGA_CRESET_B` | held low until rails are verified |
| 9 | `FPGA_CDONE` | input; configuration success |
| 10 | `FPGA_UART_RX` | sensor packets in, 1 Mbaud |
| 11 | `DOCK_UART_TX` | to the left hand over the dock contacts |
| 12 | `DOCK_UART_RX` | from the left hand |
| 13 | `CHG_EN1` | charger input-limit mode |
| 14 | `CHG_EN2` | both low is USB100, the safe default |
| 15 | `MUX_ST` | input, open-drain; low means the dock is powering the rail |
| 16 | `DOCK_DETECT` | |
| 17 | `STATUS_LED` | |
| 18 | `BTN_A` | |
| 19 | `USB_DM` | fixed by silicon |
| 20 | `USB_DP` | fixed by silicon |
| 21 | `BTN_B` | |
| 26 | `BTN_X` | free on -N8; tied to PSRAM on -N4R2 |
| 33 | `BTN_Y` | |
| 34 | `BTN_RB` | standard bumper |
| 35 | `BTN_RM` | extra bumper, inboard |
| 36 | `BTN_START` | |
| 37 | `BTN_HOME` | |
| 38 | *spare* | |
| 39 | *spare* | |
| 40 | *spare* | |
| 41 | *spare* | |
| 42 | *spare* | |
| 43 | `UART0_TX` | console — the only debug path on an assembled board |
| 44 | `UART0_RX` | console |
| 45 | *spare* | strapping, weak pull-down at reset |
| 46 | *spare* | strapping, weak pull-down at reset |
| 47 | *spare* | |
| 48 | `BTN_PROFILE` | the modifier; never reported to the host |
| 0 | *spare* | strapping, weak pull-up — unsuitable for charger enables |
| 3 | *spare* | strapping, floating; usable as ADC1_CH2 if a fourth analogue input is ever needed |

**The parked gated-1.2 V option fits.** `IO45` or `IO46` would take it well:
their weak pull-down at reset means the FPGA stays unpowered until firmware
asserts the enable, which is the correct default rather than a tolerated
one.

Note the stick click does **not** appear here either, for the same reason as
the cartridge inputs: it arrives through the cartridge connector.

### Which bit each button occupies

Two counts, and they differ by one. **23 buttons are soldered to the
boards; 22 of them reach the host.** The difference is the profile modifier,
which is handled entirely on the controller and never leaves it.

The 22 that are reported do not all travel the same way, and the split has
to be written down or a button silently does nothing at integration.

| | Count | Which |
|---|---|---|
| **23 physical** | | everything soldered to a board or arriving through a cartridge |
| — reported as gamepad buttons, bits 0–10 | 11 | A, B, X, Y on the right motherboard; LB left and RB right; Back on the left and Start on the right; L3 and R3, both arriving through cartridge connectors; Home on the right |
| — reported as keyboard keystrokes | 11 | the ten assignable extras — LM plus two rear on the left, RM plus two rear and four face on the right — and Capture, which sends the host's screenshot keystroke |
| — not reported at all | 1 | the profile modifier, right hand |
| **22 reported** | | 11 gamepad + 11 keyboard |

Eleven gamepad buttons into a sixteen-bit field leaves five bits spare. The
extras are deliberately **not** among them: extra gamepad buttons beyond the
standard set have no agreed meaning, so a host only understands them if it
knows this specific device. A keystroke needs no such knowledge.

## Left hand — ESP32-S3

24 of 39 assigned. Comfortable, because its buttons live on cartridges.

| GPIO | Signal | Note |
|---|---|---|
| 1 | `LT_ANALOG` | ADC1_CH0, Hall trigger |
| 2 | `VBAT_SENSE` | ADC1_CH1, 2:1 divider |
| 4 | `V33_SENSE` | ADC1_CH3, 2:1 divider, reads the **quiet** FPGA rail |
| 5–9 | `FPGA_*` | same five configuration signals as the right hand |
| 10 | `FPGA_UART_RX` | |
| 11 | `DOCK_UART_TX` | to the right hand |
| 12 | `DOCK_UART_RX` | from the right hand |
| 13 | `CHG_EN1` | |
| 14 | `CHG_EN2` | |
| 15 | `MUX_ST` | |
| 16 | `DOCK_DETECT` | |
| 17 | `STATUS_LED` | |
| 18 | `BTN_LB` | standard bumper |
| 19 | `USB_DM` | its own port carries data — the left hand's only wired path, for first flash and recovery |
| 20 | `USB_DP` | |
| 21 | `BTN_LM` | extra bumper |
| 26 | `BTN_BACK` | View / Create |
| 33 | `BTN_CAPTURE` | sends the host's screenshot keystroke |
| 34 | `BTN_BACK_1` | rear |
| 35 | `BTN_BACK_2` | rear |
| 36–48 | *spare* | |

---

## FPGA — iCE40UP5K-SG48

Signal counts rather than pin numbers: the `.pcf` is written once the board
is laid out, so pins can be chosen to shorten routing rather than fixed in
advance. The only hard constraint is the clock.

| Signal | Left | Right | Note |
|---|---|---|---|
| `clk_12mhz` | 1 | 1 | **must be pin 20, 35, 37 or 44** — a global buffer input. Anywhere else routes the clock through general fabric and picks up skew |
| IMU SPI | 4 | 4 | SCLK, CS_N, MOSI, MISO |
| ADC SPI | 4 | 4 | separate bus — the MCP3204 tops out far below the IMU's 24 MHz, and sharing would put conversions in contention with sensor bursts |
| `uart_tx` | 1 | 1 | to the microcontroller, 1 Mbaud |
| Cartridge ID | 4 | 2 | **two digital pins per receptacle**, pulled high and grounded in a pattern. Supersedes the original single-pin scheme with a resistor-coded third state, which would have cost an analogue channel the external converter has already committed to the thumbstick axes. Four codes cover none, thumbstick and D-pad with one spare |
| Cartridge digital | 8 | 4 | four per receptacle: a D-pad uses all four, a thumbstick uses one for its click |
| Motherboard extras | 0 | 6 | the right hand's four face and two rear buttons, scanned by the same block as the cartridge lines |
| Configuration | 5 | 5 | SCK, SDI, SS_B, CRESET_B, CDONE — mostly dedicated pins |
| **Total** | **27** | **27** | of 39 |

The two now match, which is a convenience rather than a design goal: the
left hand's density comes from carrying both receptacles, the right hand's
from taking the motherboard extras off a microcontroller that had no room
for them.

---

## Analogue budget

Three of ADC1's ten channels per hand: the Hall trigger, battery sense and
rail sense. The last two go through 2:1 dividers — mandatory for the
battery, since 4.2 V exceeds the converter's range outright, and advisable
for the rail so it reads mid-scale where the converter is accurate rather
than at the very top of its span.

The thumbstick axes are **not** here. They go to the external converter on
the FPGA's second SPI bus.

The shoulder area is three inputs per hand: one analogue trigger — the only
converter channel of the three — and two digital bumpers.

**The Hall sensors are supplied from the quiet 3.3 V rail, not the
microcontroller's.** The DRV5055 is ratiometric: its output is a fraction of
its own supply, so a supply that moves takes the reported trigger position
with it. On the microcontroller's rail, every radio transmission would shift
the trigger reading. The current involved is negligible, so there is no
reason to put it anywhere else — but it has to be assigned deliberately
rather than left to wherever 3.3 V happens to be nearest.

---

## Open

- **The `.pcf` files**, once the boards are laid out.
- **Whether the gated-1.2 V enable is taken.** It fits on IO45 or IO46; the
  question is whether powering the FPGA down when idle is worth the firmware.
- **IO3 as a fourth analogue input.** Available, but it is a strapping pin
  that floats at reset, so whatever attaches must not disturb the boot mode.
