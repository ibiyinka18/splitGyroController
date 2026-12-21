# Right Motherboard Schematic Notes

Working reference for the right-hand motherboard schematic in KiCad (project
`pcb/right-motherboard`). One section per block: the netlist, each derived
value, and the datasheet reasoning behind it. The README is the source of
truth for architecture; this file covers schematic detail only.

**Status, 2026-12-20.** The Power sheet (blocks 1 to 4b) is drawn and passes
the rule check with 0 errors and 0 warnings. It was first drawn on 2026-11-30,
lost with the development machine before it was pushed, and redrawn from this
netlist on 2026-12-19. On 2026-12-20 an over-voltage switch was added on the
dock 5 V input (U7, see block 1). The wiring was read back out of the finished
file and matches every net below. No footprints are assigned yet.

## Block list and status

| # | Block | Status |
|---|---|---|
| 1 | USB-C input, CC resistors, protection | Drawn, rule check clean |
| 2 | Power mux, TPS2116 | Drawn, rule check clean |
| 3 | Charger, BQ24074 | Drawn, rule check clean |
| 4 | Regulators: TLV75512P, two TLV75533P, EN chain | Drawn, rule check clean |
| 4b | Battery connector, sense dividers | Drawn, rule check clean |
| 5 | FPGA, decoupling, config pins, oscillator | Power unit specified, not drawn |
| 6 | ESP32-S3-MINI-1, decoupling, strapping, programming pads | Not started |
| 7 | IMU, ICM-45686 | Not started |
| 8 | ADC, MCP3204 | Not started |
| 9 | Cartridge receptacle (8 spring pins around a board hole), ID pull-ups | Not started |
| 10 | Buttons (ring of eight face buttons, others) and Hall trigger | Not started |
| 11 | Dock pads, 1 kΩ series resistors on the three dock signals, USBLC6-2SC6 clamps | Not started |
| 12 | RGB status LED | Not started |

Sheet plan: the root sheet (A3) is the Power sheet, holding blocks 1 to 4b,
laid out left to right in the order power flows. Every other block goes on its
own hierarchical sheet. The first of those is `FPGA`, file `fpga.kicad_sch`.

Still to do on the Power sheet: assign footprints, and add the text note
"check cell polarity" beside J1.

## Net names in use

Nets that leave the Power sheet are **global labels**. Nets that stay on it
are plain labels.

| Net | Label type | Meaning |
|---|---|---|
| `VBUS_RAW` | plain | 5 V straight off the USB-C connector, before protection |
| `VBUS_PORT` | plain | Protected 5 V from the hand's own port, mux input 1 (priority) |
| `VBUS_DOCK_RAW` | global | 5 V straight off the dock pad, before protection |
| `VBUS_DOCK` | plain | Protected 5 V from the dock, mux input 2 |
| `VIN_CHG` | plain | Mux output, charger input |
| `SYS` | global | Charger system output, feeds all three regulators |
| `VBAT` | plain | Battery positive |
| `1V2_FPGA` | global | FPGA core rail, from U3 |
| `3V3_FPGA` | global | Quiet 3.3 V rail, from U4: FPGA I/O, oscillator, IMU, ADC, Hall sensor |
| `3V3_MCU` | global | Microcontroller's own 3.3 V rail, from U5 |
| `FPGA_PWR_EN` | global | From ESP32 GPIO45, active high. Enables U3; U4 follows |
| `CHG_EN1`, `CHG_EN2` | global | Charger input-limit mode, from ESP32 GPIO13 and GPIO14 |
| `CHG_PGOOD` | global | Charger power-good, active low, to ESP32 GPIO38 |
| `CHG_STAT` | global | Charger charging status, active low, to ESP32 GPIO39 |
| `MUX_ST` | global | Mux status, low when the dock is supplying power, to ESP32 GPIO15 |
| `VBAT_SENSE` | global | Battery voltage through a 2:1 divider, to ESP32 GPIO2 |
| `V33_SENSE` | global | `3V3_FPGA` through a 2:1 divider, to ESP32 GPIO4 |

Net names are case-sensitive in KiCad. `3v3_MCU` and `3V3_MCU` are different
nets. If a net has both a plain and a global label of the same name on one
sheet they still connect, but the rule check warns; use one kind per net.

PWR_FLAG symbols go on `VBUS_RAW`, `VBUS_DOCK_RAW` and GND. Not on
`VBUS_PORT` or `VBUS_DOCK`, which are driven by a protection switch's
power-output pin.

## Block 1: USB-C input and protection

The right hand has a charge-only port, so the connector is the six-pin
power-only part.

- J2: KiCad symbol `USB_C_Receptacle_PowerOnly_6P`. Part: SHOU HAN TYPE-C 6P
  (LCSC C456012).
- D1: KiCad symbol `D_TVS` (the two-way symbol), value `SMF5.0CA`. LCSC
  C5116423 (Shikues, SOD-123FL); other makers' SMF5.0CA in the same package
  drop in.
- U6: WILLSEMI WS3222D-8/TR (LCSC C239703), DFN 2x2. Not in the KiCad
  library; the symbol is custom, in the project library `custom_symbols`
  (file `custom_symbols.kicad_sym`, registered in the project's library
  table).

### Custom symbol `WS3222D`

Nine pins. IN and OUT are three pads each, drawn as three separate pins and
tied together with wire on the sheet.

| Pin name | Number | Electrical type | Side |
|---|---|---|---|
| IN | 6 | Power input | left |
| IN | 7, 8 | Passive | left |
| OVLO | 5 | Input | left, below IN |
| OUT | 1 | Power output | right |
| OUT | 2, 3 | Passive | right |
| GND | 4 | Power input | bottom |
| GND | 9 (pad) | Passive | bottom |

The extra IN, OUT and GND pins are Passive so the rule check does not see
three power outputs tied together.

### Netlist

| Item | Connection |
|---|---|
| J2 VBUS (A9) | `VBUS_RAW` |
| J2 CC1 (A5) | R16 5.1 kΩ to GND |
| J2 CC2 (B5) | R18 5.1 kΩ to GND. CC1 and CC2 must not be joined |
| J2 GND (A12), SHIELD | GND |
| D1 | `VBUS_RAW` to GND |
| C15 1 µF | `VBUS_RAW` to GND |
| U6 IN (6, 7, 8) | `VBUS_RAW` |
| U6 OUT (1, 2, 3) | `VBUS_PORT` |
| U6 GND (4, 9) | GND |
| R17 75 kΩ | `VBUS_RAW` to U6 OVLO |
| R19 20 kΩ | U6 OVLO to GND |

### Derived values

- **OVLO divider 75 kΩ over 20 kΩ.** The chip compares OVLO with 1.2 V (1.17 to
  1.23 V). Cutoff = 1.2 V x (1 + 75 / 20) = 5.7 V; 5.47 to 5.93 V across the
  reference and 1% resistors. Keeps the TPS2116 under its 6 V absolute maximum.
- **R17 goes to the input side (`VBUS_RAW`), never the output.** Sensing the
  output makes the switch chatter: it cuts off, its output falls, it sees a
  safe voltage and turns back on.
- **Why this part.** The NCP361 was too small (600 mA). The WS3226C and
  AW33801 were out of stock. WS3222D: 29 V withstand, 3 A, adjustable
  threshold, in stock, and a package JLCPCB can place.
- One protection switch and TVS per USB-C port. Ports that carry data (left
  hand, bridge) add a USBLC6-2SC6 (LCSC C7519) and use the 16-pin connector,
  Korean Hroparts TYPE-C-31-M-12 (LCSC C165948).

### Dock 5 V input (added 2026-12-20)

The same block again on the dock's 5 V pad, so the mux's second input is held
under 6 V as well. A TVS alone starts conducting at about 6.4 to 7 V and
cannot hold the line under the mux's 6 V limit when a live contact makes or
breaks; the switch withstands 29 V and turns on gently.

| Item | Connection |
|---|---|
| Dock 5 V pad | `VBUS_DOCK_RAW` (global, arrives from the dock sheet) |
| D2 SMF5.0CA | `VBUS_DOCK_RAW` to GND |
| C16 1 µF | `VBUS_DOCK_RAW` to GND |
| U7 WS3222D IN (6, 7, 8) | `VBUS_DOCK_RAW` |
| U7 OUT (1, 2, 3) | `VBUS_DOCK` |
| U7 GND (4, 9) | GND |
| R20 75 kΩ | `VBUS_DOCK_RAW` to U7 OVLO |
| R21 20 kΩ | U7 OVLO to GND |

### Dock signal pads (block 11)

USBLC6-2SC6 (LCSC C7519) on the USB pair, on the dock serial pair and on
DOCK_DETECT: three per right hand, two per left, since the left hand leaves
its USB pads unconnected. A power TVS must not go on the USB pads; its
capacitance would break the data signal.

Tie the VBUS pin (5) of each USBLC6-2SC6 to 3V3_MCU, not the dock 5 V rail,
which is dead while undocked and would be back-fed through the clamp. Check
against ST's datasheet when the dock sheet is drawn.

## Block 2: power mux, TPS2116DRLR (LCSC C3235557)

Symbol: KiCad library `Power_Management`, `TPS2116DRL`, checked against TI
SLVSFG1A. Pin 2 is a hidden pin stacked on pin 7 (both VOUT).

### Derived values

- **Divider 330 kΩ over 100 kΩ on PR1.** The chip compares PR1 with a 1 V
  reference (0.92 to 1.08 V). Switchover threshold = 1 V x (330 + 100) / 100
  = 4.30 V. Above it the port wins; below it the chip switches to the dock.
- **Not megohm values.** PR1 can leak up to 0.1 µA, which through 3.3 MΩ and
  1 MΩ could move the threshold by about 0.3 V. The divider runs from USB
  power, never the battery, so megohm values save nothing.
- **100 µF on VOUT.** The datasheet asks for about 100 µF where the output can
  be pushed above the input (reverse-current blocking), which hot-plugging the
  dock does. Inrush is safe: soft start is 1.7 ms, so I = C x V / t gives
  294 mA. It also limits the 8 µs break-before-make dip to about 56 mV.

### Netlist

| Pin | Name | Connection |
|---|---|---|
| 3 | VIN1 | `VBUS_PORT`, C4 1 µF to GND |
| 5 | MODE | `VBUS_PORT` (priority mode) |
| 4 | PR1 | Midpoint of R8 330 kΩ (to `VBUS_PORT`) and R9 100 kΩ (to GND) |
| 6 | VIN2 | `VBUS_DOCK` (from U7 OUT), C5 1 µF to GND |
| 2, 7 | VOUT | `VIN_CHG`, C6 100 µF to GND |
| 8 | ST | `MUX_ST`, R10 100 kΩ to `3V3_MCU` |
| 1 | GND | GND |

## Block 3: charger, BQ24074RGTR (LCSC C54313)

Symbol: KiCad library `Battery_Management`, `BQ24074RGT`, checked pin by pin
against TI SLUS810N. Pins 3, 11 and 17 are hidden pins stacked on BAT, OUT
and VSS.

### Derived values

- **RISET = 1.78 kΩ 1%.** ICHG = KISET / RISET, KISET = 890 AΩ typ.
  890 / 0.5 A = 1780 Ω. Gives 500 mA typ, 448 to 548 mA over KISET 797 to 975.
- **RILIM = 1.62 kΩ 1%.** IIN = KILIM / RILIM, KILIM = 1610 AΩ typ (500 mA to
  1.5 A range). 1610 / 1.0 A = 1610 Ω. 1.61 kΩ is not in the E96 series;
  1.62 kΩ is, giving 994 mA typ. Only applies in resistor-set mode
  (EN2 = 1, EN1 = 0).
- **ITERM unconnected.** Default termination at 10% of charge current, 50 mA.
- **TMR unconnected.** Default timers: 30 min pre-charge, 5 h fast charge.
- **TS = 10 kΩ to GND.** No pack thermistor fitted. Known gap: a 10 k NTC on
  the pack is the product-stage fix.

### Netlist

| Pin | Name | Connection |
|---|---|---|
| 13 | IN | `VIN_CHG`, C1 1 µF to GND |
| 10, 11 | OUT | `SYS`, C2 10 µF to GND |
| 2, 3 | BAT | `VBAT`, C3 10 µF to GND |
| 16 | ISET | R1 1.78 kΩ to GND |
| 12 | ILIM | R2 1.62 kΩ to GND |
| 1 | TS | R3 10 kΩ to GND |
| 15 | ITERM | No connect |
| 14 | TMR | No connect |
| 4 | CE | GND (charging always enabled) |
| 6 | EN1 | `CHG_EN1`, R5 10 kΩ to GND |
| 5 | EN2 | `CHG_EN2`, R4 10 kΩ to GND |
| 7 | PGOOD | `CHG_PGOOD`, R7 100 kΩ to `3V3_MCU` |
| 9 | CHG | `CHG_STAT`, R6 100 kΩ to `3V3_MCU` |
| 8, 17 | VSS, pad | GND |

### Reasoning worth remembering

- **EN1/EN2 table (EN2, EN1):** 00 = USB100 (95 mA), 01 = USB500 (475 mA),
  10 = resistor-set, 11 = standby. The 10 kΩ pulldowns hold 00 while the ESP32
  boots, and they dominate the ESP32's roughly 45 kΩ reset pull-ups. Firmware
  must never drive both high: that is standby, and no resistor can prevent it.
- **VIN-DPM** (input-voltage droop protection) is specified only in the fixed
  USB modes. Use USB500 on a weak port; keep resistor-set mode for a known
  strong source.
- **Capacitors:** datasheet ranges are IN 1 to 10 µF, OUT and BAT 4.7 to 47 µF.
  Use 10 V or higher parts on OUT and BAT, because ceramic capacitance drops
  under DC bias and a 6.3 V part at 4.2 V can fall below the 4.7 µF minimum.
- **IN only needs 1 µF** because the mux's 100 µF sits on the same net.
- **OUT is regulated to 4.4 V typ (4.3 min, 4.5 max),** which keeps the
  TLV755P regulators inside their 5.5 V input limit. The BQ24075 regulates to
  5.5 V and must not be substituted.
- **PGOOD and CHG are open-drain,** so each needs its pull-up. Both are wired
  because CHG alone reads the same for "charge complete" and "nothing plugged
  in". Both only pull low while external power is present, so they cost no
  battery current.

## Block 4: regulators, TLV755P in SOT-23-5 (DBV)

U3 TLV75512PDBVR (LCSC C2877864), U4 and U5 TLV75533PDBVR (LCSC C404027).
Symbols: KiCad library `Regulator_Linear`, `TLV75512PDBV` and `TLV75533PDBV`,
checked against TI SBVS320D. DBV pinout: 1 IN, 2 GND, 3 EN, 4 NC, 5 OUT.

### Netlist

| Chip | IN (1) | EN (3) | OUT (5) |
|---|---|---|---|
| U3, 1.2 V | `SYS`, C10 1 µF | `FPGA_PWR_EN`, R11 100 kΩ to GND | `1V2_FPGA`, C7 2.2 µF |
| U4, 3.3 V FPGA | `SYS`, C11 1 µF | `1V2_FPGA` | `3V3_FPGA`, C8 2.2 µF |
| U5, 3.3 V MCU | `SYS`, C12 1 µF | `SYS` (always on) | `3V3_MCU`, C9 10 µF |

Pin 2 of each to GND.

### Reasoning worth remembering

- **All three are fed from `SYS` in parallel.** The 1.2 V regulator must not
  be fed from a 3.3 V rail: with U4's EN waiting on 1.2 V, neither could start.
- **Sequencing by wire.** U4's EN is tied to `1V2_FPGA`, so the FPGA's 3.3 V
  rail cannot rise before the core rail. EN turns on above 1.0 V and the
  1.2 V rail is at least 1.18 V, so it switches reliably.
- **The FPGA side is switched.** `FPGA_PWR_EN` (GPIO45) enables U3 and U4
  follows, so one pin powers or removes the whole quiet rail. R11 keeps it off
  until firmware turns it on, and agrees with GPIO45's need to read low at
  reset. Firmware rule: while it is low, every ESP32 pin facing the FPGA, IMU
  or ADC must be an input or driven low. Boot order: raise `FPGA_PWR_EN`,
  read `V33_SENSE` until the rail is up, release `CRESET_B`, send the bitstream.
- **Capacitors.** The datasheet requires at least 1 µF on IN and OUT and
  assumes 50% derating (effective capacitance above 0.47 µF). 2.2 µF outputs
  keep margin. U5 has 10 µF because the radio draws current in bursts.
- **Two separate 3.3 V rails.** Radio bursts stay off the rail that feeds the
  FPGA I/O, the ADC and the ratiometric Hall sensor.
- **VPP_2V5 ties directly to `3V3_FPGA`** (block 5). No diode: the limit is
  3.46 V recommended, 3.60 V absolute, and the regulator's worst case is
  3.35 V.
- **The oscillator's standby pin is tied to enabled.** Sleep is handled by
  removing the rail.

## Block 4b: battery connector and sense dividers

| Item | Connection |
|---|---|
| J1, `Conn_01x02` | Pin 1 `VBAT`, pin 2 GND. Text note on the sheet: "check cell polarity" |
| R12 470 kΩ | `VBAT` to `VBAT_SENSE` |
| R13 470 kΩ | `VBAT_SENSE` to GND |
| C13 100 nF | `VBAT_SENSE` to GND |
| R14 100 kΩ | `3V3_FPGA` to `V33_SENSE` |
| R15 100 kΩ | `V33_SENSE` to GND |
| C14 100 nF | `V33_SENSE` to GND |

- Board-side connector part: JST S2B-PH-SM4-TB (LCSC C295747), right-angle
  surface mount. Cell: PKCELL 1200 mAh. JST-PH cells are not wired to one
  polarity standard, so check the cell against the footprint before first
  plug-in.
- The battery divider is 470 kΩ each because it sits across the cell all the
  time; the 100 nF holds the node steady for the ADC's sampling.
- `V33_SENSE` reads the quiet FPGA rail, not the microcontroller's own, so
  that the check before releasing the FPGA's reset means something.

## Block 5: FPGA, iCE40UP5K-SG48 (LCSC C2678152)

Symbol: KiCad library `FPGA_Lattice`, `ICE40UP5K-SG48ITR`. Four units: A
(bank 0 I/O, `VCCIO_0` pin 33), B (bank 1 I/O with `SPI_VCCIO1` pin 22,
`CRESET` pin 8, `CDONE` pin 7 and the SPI config pins 14 to 17), C (bank 2
I/O, `VCCIO_2` pin 1) and D (power).

### Unit D, power (values from Lattice FPGA-TN-02006)

| Pin | Connection |
|---|---|
| VCC (5, 30) | `1V2_FPGA`. Decoupling to GND: one 4.7 µF and two 100 nF |
| VCCPLL (29) | Through a 100 Ω series resistor from `1V2_FPGA`. Decoupling at the pin to GND: 4.7 µF and 100 nF |
| VPP_2V5 (24) | `3V3_FPGA`. Decoupling to GND: 4.7 µF and 100 nF |
| GND (49, pad) | GND |

The 100 Ω and its capacitors form the PLL supply filter. Lattice requires
VCCPLL to be powered even when the PLL is unused.

### Still to specify

- Each VCCIO pin to `3V3_FPGA` with its own decoupling.
- Configuration pins to the ESP32: SCK, SDI, SS_B, CRESET_B, CDONE (GPIO5 to
  9), slave SPI configuration. Pull-up on CDONE and CRESET_B per the hardware
  checklist.
- Oscillator: Epson SG-210STF 12 MHz (LCSC C255991) into a global buffer
  input. The four GBIN pins on this package are 20, 35, 37 and 44.
- IMU SPI, ADC SPI, UART to the ESP32, cartridge ID and digital lines, and
  the six motherboard extras (four face, two rear buttons).

## Decisions that affect later blocks

- **Buttons:** Omron D2LS-21 micro switch (LCSC C3823622), chosen for every
  button on the first boards. Body 8.6 x 4.8 mm. The right hand's face cluster is a ring of eight: A, B, X, Y
  with one extra button between each pair.
- **Hall trigger:** DRV5055A1QLPG (LCSC C1526535), TO-92, soldered to the
  board, supplied from `3V3_FPGA`.
- **RGB status LED:** Everlight 19-237/R6GHBHC-A01/2T (LCSC C60105), common
  anode, one ESP32 pin per colour. Green and blue have a forward voltage of
  about 3.3 V, so the anode goes to `SYS`, not a 3.3 V rail. Starting
  resistors: 1 kΩ red, 470 Ω green and blue. Which two extra GPIOs it takes is
  not yet chosen.
- **Cartridge receptacle:** eight spring pins (Same Sky CPG-14-SMT-B: 1 A,
  10,000 mating cycles, 30 gf initial and 50 gf mid compression, working
  height 2.20 to 2.40 mm, per the DigiKey listing) in the motherboard pocket around a round hole in the board;
  the seating magnet sits in the shell and reaches through the hole. One
  pocket on the right motherboard, two on the left.
- **Programming pads** on both motherboards: GND, 3V3, UART0 TX, UART0 RX,
  IO0, EN.
- **Dock pads:** flat ENIG pads about 2.5 mm across. 1 kΩ in series on
  DOCK_DETECT and both dock UART lines; none on the USB pair.
- **ADC:** MCP3204-CI/SL (LCSC C32816). **IMU:** ICM-45686 (LCSC C22459454).
  **Module:** ESP32-S3-MINI-1-N8 (LCSC C2913206).
- **Passives:** 0402. **Finish:** ENIG.

## KiCad conventions for this project

- Draw the rail out from the pin first, then hang capacitors and labels off it.
- Break a rail into segments at every tap, so each connection lands on a wire
  end. A pin that lands on the middle of a wire is not reliably connected.
- Pull-ups point up to their supply, pulldowns point down to ground.
- Values written as `1.78k`, `10k`, `1u`, `10u`.
- No-connect flag on every deliberately unconnected pin.
- Check every library symbol against its datasheet before wiring.
- Keep wires from running through label or reference text.
- In the rule check, tick the Warnings box as well as Errors, or warnings
  stay hidden.
- Commit and push the KiCad files after every block.
