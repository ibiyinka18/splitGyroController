
Split Gyro Game Controller
A modular, two-handed wireless game controller featuring an FPGA-accelerated motion-processing pipeline, swappable input cartridges and independent sensing in each controller hand.
This project is being developed from the ground up as a portfolio piece focused on FPGA design, embedded systems, PCB development and hardware–software integration.
Project Overview
The Split Gyro Game Controller is a Joy-Con-style controller consisting of two independently powered hands. Each hand can be used separately or connected to a central bridge to form a conventional gamepad.
An FPGA in each hand handles time-sensitive sensor acquisition and motion processing in RTL, providing predictable, low-latency operation. An ESP32-S3 manages wireless communication, button scanning and system-level control, and implements HID reporting on the right hand for wired operation.
Key features include:
* Independent six-axis motion sensing in both controller hands
* FPGA-based SPI acquisition and sensor fusion
* Wireless communication between controller hands using ESP-NOW
* USB dongle link over ESP-NOW, with BLE as a fallback
* Wired USB-C support when docked
* Swappable joystick and D-pad cartridges, with the stick and D-pad positions interchangeable on the left hand
* Ten additional user-assignable inputs, reported as keyboard keys so they work without any host software
* Contactless TMR joysticks and Hall-effect triggers
* Automatic dock and cartridge detection
Operating Modes
Undocked Mode
When separated, each controller hand operates as an independent handheld input device.
* One is held in each hand
* Each hand runs its own FPGA motion-processing pipeline
* Each hand maps its own inputs through the active profile and sends a finished chunk to the dongle over ESP-NOW, one hop each
* The dongle holds the report layout and assembles the two chunks into a single Composite HID report. It applies no mapping of its own
* Independent motion sensing supports both left- and right-handed configurations, selected per profile
Docked Mode
The two hands attach to a central bridge using rare-earth magnets and spring contacts.
* A DOCK_DETECT signal switches the firmware into docked mode
* Docking moves the link between the hands onto copper. The dock contacts carry a serial pair, so while docked the hands talk directly and the radio is not involved between them
* The right hand's contacts additionally carry the USB data pair from the bridge, so when wired the assembled report reaches the host over copper as well
* The assembled device functions as a conventional gamepad with motion controls
* USB-C carries power and data simultaneously, so the controller charges while in use
* In wired mode the right hand enumerates directly as the HID device, using the same descriptor as the dongle. It does so regardless of handedness: handedness selects which gyroscope is active, not which hand talks to the host, so a left-handed player's motion data reaches the host over the dock's serial pair rather than over the air
* Wired takes precedence: once USB enumeration completes the right hand reports to the host directly and stops transmitting to the dongle, so the host never sees two identical gamepads. The trigger is completed enumeration rather than bus voltage, since a wall charger also supplies power and must not silence the wireless link. Note the left hand moves onto the dock's serial pair as soon as the two are joined, whether or not a cable is attached - what enumeration changes is where the assembled report goes, not how the hands reach each other
* The dongle link remains available for wireless operation
Pairing
The hands and the dongle find each other over ESP-NOW on a fixed channel chosen at build time and shared by all three, selected away from local Wi-Fi traffic. On first boot a device with no stored peer broadcasts, learns the source address from the frame it receives and writes it to flash.

Pairing requires a deliberate gesture at both ends within a short window rather than completing on any received broadcast, and is gated on signal strength so the devices must be physically adjacent. Without those two conditions, two controllers being paired in the same room could learn each other's hands. Re-pairing is initiated by a button combination on the right hand; the dongle has no button.

Onboard Profiles
The controller stores three profiles in its own flash. Each holds a button mapping, a sensitivity setting and the user's preferred hand. Profiles are selected on the controller itself using a dedicated modifier button combined with A, B or Y, so switching is invisible to the host and requires no software installed on the machine.

Mapping is applied by each hand to its own inputs, not centrally. Both hands send a finished chunk, and the device holding the USB connection assembles them:

    wireless:  left hand  ---ESP-NOW--> dongle --> USB --> host
               right hand ---ESP-NOW-->

    wired:     left hand  ---ESP-NOW--> right hand --> USB --> host

The assembling device knows the report layout but applies no mapping of its own, so the profiles never have to exist on it as well. Each hand holds its own copy and owns the interpretation of its own inputs.

Every chunk header carries the active profile ID. A report is only assembled when both hands' current chunks carry the same ID; during a profile transition the last consistent pair is re-emitted. That removes the window in which one hand has switched and the other has not, with no handshake and no phantom inputs. The same field tells the assembling device which USB interface set the profile calls for, so no separate notification is needed.

The profile-switch combination must use right-hand inputs only. This holds in both modes: wirelessly the right hand never sees the left hand's inputs at all, and wired it receives only chunks that have already been mapped, not raw button states.

Motion is always reported. The gyroscope and accelerometer axes are present in the gamepad report at all times, in the manner of a DualSense; profiles never add or remove them. What a profile changes is whether the gyroscope is additionally translated into mouse movement.

Two separate things travel from the FPGA for this reason. The UART packet carries both the raw rates and the fused orientation: the raw values go into the gamepad report, while the complementary filter's fused output drives the gyroscope-to-mouse translation. That puts the sensor fusion in the path that is actually used, rather than in a field nothing currently reads.

Nothing reads those motion axes today, and it is worth being precise about why. SDL implements gyroscope support per device in its HIDAPI drivers - the PlayStation 5 controller's motion is parsed in a driver written specifically for it, and surfaces only because that driver registers sensors on the joystick. There is no generic route from arbitrary HID axes to a recognised gyroscope. Native recognition by Steam or SDL would therefore require an upstream driver keyed to this device's vendor and product ID, which is a planned stretch goal rather than a shipped feature. The gyroscope-to-mouse path is the primary one precisely because it needs no host support at all; the motion axes exist for forward compatibility with that future driver, and are included now because altering a report descriptor after a host has cached a mapping against the identity causes exactly the misbinding this project set out to avoid.

One profile may drop the gamepad entirely. Selecting the keyboard-and-mouse profile makes the device re-enumerate declaring only its keyboard and mouse interfaces, with the thumbstick mapped to movement keys and the gyroscope to the mouse. Leaving the gamepad interface present but idle was considered and rejected: games detect that a gamepad interface exists, not that it is reporting. Two descriptor sets are held in firmware, the full one and the keyboard-and-mouse one, and whichever device owns the USB connection re-enumerates - the dongle wirelessly, the right hand wired. The cost is roughly a second of disconnection and the host's device-connect sound.

The dongle is never told which profile is active. It reads the profile ID already present in every chunk header, and looks it up in a static table mapping profile to interface set, held alongside the descriptors so the three builds cannot disagree about it. That avoids a second message type and the ordering problem a push would create between the notification and the chunks changing; if a chunk is missed the next one corrects it, so the dongle can only ever be one chunk behind, well under a millisecond.

Handedness is a per-profile setting rather than a mode. Undocked, it selects which hand's gyroscope drives aiming, since each hand moves independently. Docked, the hands are rigidly joined so both gyroscopes observe the same motion, and the preferred hand's is used. Gyroscope data is always reported when docked; whether a game acts on it is that game's setting, as it is on a DualSense.

Report Rate
The host is polled a thousand times a second, which is the ceiling for a full-speed USB device and also what a gaming mouse offers. That figure is independent of how fast new data actually arrives: polling faster than the data rate still reduces latency, because a reading that lands at a random moment inside a window waits half as long to be collected if the window is halved. Duplicate reports in between cost nothing.

How fast new data arrives is a separate question, and the two hands do not answer it the same way. Buttons and sticks are limited by fingers, and two hundred readings a second is already far more than a hand can exercise. What benefits from rate is the gyroscope driving the mouse - and only one gyroscope is active at a time, since handedness is a per-profile setting. So the hand whose gyroscope is in use transmits quickly and the other does not, which spends the available radio time precisely where it is felt rather than doubling the traffic for no gain.

The rate the fast hand can actually sustain wirelessly is not yet known, and the limit is not bandwidth. The radio protocol waits for a clear channel and backs off when it collides, so a crowded 2.4 GHz environment turns a regular interval into an occasional stall. Consistent timing matters more than low average timing for aiming, so the figure has to come from measuring that variation rather than from a specification. The firmware is built to be told its rate rather than to assume one.

Docking changes the problem rather than easing it slightly:

Configuration	Radio links in the path	Consequence
Docked and wired	None	Both hands reach the host over copper, at full rate, with no contention
Docked on battery	One	The right hand gathers both hands over the dock's serial pair and makes a single transmission to the dongle
Undocked	Two	Two independent transmitters share a channel; this is the only case where they contend

The contention that bounds the rate exists only in the third row. That is worth knowing before concluding that the wireless path is the weak one - for most of the time the controller spends assembled, it is not wireless between the hands at all.

Host Connection
The controller reaches the host through a small USB dongle rather than connecting over Bluetooth directly.

    left hand  --ESP-NOW--> dongle --USB HID--> host
    right hand --ESP-NOW-->

The dongle is an ESP32-S3 that receives a mapped chunk from each hand, assembles them into one report and presents itself to the host as a Composite HID device. It carries the report layout, the descriptor and the device identity; the mapping and profile logic live on the hands. Three reasons this is the primary path rather than BLE:

* Latency. BLE HID typically lands around 7.5-15 ms. The dongle path is bounded below by USB itself: full-speed HID polls at a 1 ms minimum interval, and the microcontroller is a full-speed device, so sub-millisecond reporting is not reachable and is not claimed. Estimated end-to-end figures, to be replaced by measurement, are 2-6 ms wirelessly and 1-3 ms wired. See Report Rate for why the wireless figure depends on whether the hands are docked.
* Separation of concerns. Each hand maps its own inputs through the active profile; the device holding the USB connection assembles the two chunks using the report layout, and applies no mapping itself. Wired and wireless therefore behave identically by construction rather than by keeping two implementations in step.
* Debuggability. USB enumeration fails visibly and immediately, and the dongle is a desk-bound board with no battery or wireless link in the way of inspecting it.

The host sees a USB HID device, so Steam Input recognises it the same way it recognises any wired controller - from the vendor and product ID and the descriptor.

One limitation is worth stating plainly: games that read XInput exclusively will not see a generic HID gamepad, because XInput only enumerates devices presenting as Xbox controllers. Anything launched through Steam is covered, since Steam Input translates for them, and outside Steam the keyboard-and-mouse profile covers most of the rest, since the great majority of PC titles accept keyboard and mouse. The residue is the small number of PC games that are controller-only and XInput-only; those would need a translation layer such as a virtual controller driver, or the device to spoof an Xbox identity, which is explicitly not the intent here. Note that SDL's controller GUID is understood to encode the bus type, so the USB and BLE paths may need separate mapping entries; this needs verifying before the mapping is submitted.

BLE remains on the roadmap as a fallback for use without the dongle. Note the ESP32-S3 supports Bluetooth Low Energy only, not Bluetooth Classic.

Power and Connections
Three USB-C ports: one on each hand and one on the bridge.

* The left hand's port carries data. It is that hand's only wired path, needed for first flash and for recovery.
* The right hand's port is charge-only - VBUS, ground and the CC pull-downs, with no data pair. Its ESP32's USB peripheral is fixed to GPIO19 and GPIO20 and already routes to the bridge, and one USB peripheral cannot serve two receptacles. The right hand is flashed through the bridge instead.
* The bridge's port is the wired HID path. It carries 5 V, ground, DOCK_DETECT, a serial pair between the two hands, and the USB data pair to the right hand.

All three ports need 5.1 k CC pull-down resistors, or a C-to-C cable will not supply 5 V at all.

Power flows in one direction only, into the hands and never out of them. Which port is used decides what charges:

Cable location	What charges
The bridge	Both hands, through the dock contacts
The left hand's own port	The left hand only
The right hand's own port	The right hand only
Nothing plugged in	Nothing

There is no cross-charging between the hands in any configuration, and neither hand ever drives the dock's power rail - each only draws from it. The bridge is entirely passive: no cell, no charger, no converter, so it cannot store or raise power, only pass it through. That one-directional rule is what keeps the arrangement simple enough to reason about, and it is why the power mux in each hand needs only to choose between two inputs rather than arbitrate a shared bus.

The microcontroller's first analogue converter spans ten channels on GPIO1 through GPIO10, and three are spoken for on each hand: the Hall trigger, battery sense and rail sense. Battery and rail sense each go through a two-to-one divider, which is not optional for the battery - at 4.2 V it would otherwise exceed the converter's range outright - and keeps the rail reading mid-scale where it is accurate. The second converter is unusable here, since it shares hardware with the radio. GPIO3 is available as an analogue input but is also a strapping pin, so whatever is attached must leave it in the right state at reset.

The shoulder area carries three inputs per hand: one analogue trigger, which is the only converter channel of the three, and two digital bumpers.

The hands attach to the bridge magnetically, with spring contacts for the electrical connection. Nine contacts a side, with an identical arrangement on both so there is one connector to source and one footprint to lay out; the two that carry USB data are simply left unconnected on the left hand, which has no use for them.

Three details matter for a connection that is hot-plugged, carries power, and joins two independently powered devices. The contacts are staggered in three lengths rather than two - ground longest, 5 V next, signals shortest - so that ground is established before power and power before any signal. A signal line mating into a chip that is not yet powered conducts through that chip's protection diodes, which is the failure the ordering avoids. Ground and 5 V are doubled for lower resistance and redundancy. And the magnets are polarity-keyed, so a hand cannot be docked on the wrong side.

One risk is recorded rather than solved: the USB data pair crosses the dock's spring contacts, which is a mechanical and hot-pluggable junction on the lowest-latency path. Full-speed USB is comparatively tolerant of this, but it will be bench-tested across the contacts before the boards are laid out.

System Architecture
Each controller hand contains an FPGA, ESP32-S3, IMU, battery-management circuitry and a modular input-cartridge interface.
Motion-Processing Path
ICM-45686 IMU
      ↓ SPI
Lattice iCE40UP5K FPGA
      ↓ Sensor fusion
Filtered motion data
      ↓ UART
ESP32-S3
      ↓ ESP-NOW
USB dongle, or the right hand when wired
Input-Cartridge Path
Cartridge hardware ID
      ↓
FPGA detection logic
      ↓
Input routing
      └── ADC path for analogue controls
          (digital inputs are read by the ESP32, not the FPGA)
Hardware Stack
Each controller hand uses the following primary components:
Component	Part	Purpose
FPGA	Lattice iCE40UP5K, SG48 package	SPI control, motion processing, sensor fusion and cartridge routing
Microcontroller	Espressif ESP32-S3-MINI-1-N8	ESP-NOW, button scanning, system management, and USB HID on the right hand when wired
IMU	TDK InvenSense ICM-45686	Six-axis gyroscope and accelerometer data over SPI
Joystick	K-Silver JS13 Pro Plus TMR	Contactless analogue input with improved resistance to stick drift
ADC	MCP3204 or MCP3208 (SPI, 12-bit)	Digitises the joystick axes from both cartridge receptacles. The iCE40UP5K has no on-chip ADC, so an external converter is required. The left hand needs four channels, two per receptacle, with two live at a time depending on which receptacle holds the stick. The right hand has a single receptacle and needs two. Prototyped with the same 12-bit part rather than the 10-bit MCP3008, so the framing validated is the framing that ships.
Trigger sensor	TI DRV5055A1QLPG	Contactless Hall-effect trigger-position sensing, read directly by the ESP32 on an ADC1 pin. ADC2 shares hardware with the WiFi radio that ESP-NOW uses, so readings there would be unreliable whenever the link is active
Buttons	Kailh mouse switches	Replaceable mechanical button inputs
Charger	TI BQ24074	One per hand. A power-path part rather than a plain charger: its separate system output runs the load from USB when present and from the battery otherwise, so charge termination is not confused by load current, the battery does not cycle while plugged in, and a flat or absent battery still lets the device run. That output is internally regulated below 4.5 V in every condition, which keeps it inside the regulators' input range - a nearby variant of the same part regulates to 5.5 V and would not. Charge current and input current limit are each set by a resistor; the input tolerates up to 28 V without damage, which matters on a connector a user can plug anything into.
Regulators	TI TLV75512P and two TLV75533P	Three per hand. The FPGA needs a 1.2 V core rail and a 3.3 V rail for its inputs and outputs; a third supply the FPGA requires at power-on is taken directly from that 3.3 V rail, which sits inside its permitted range. The microcontroller has a second 3.3 V regulator of its own rather than sharing the first. That separation matters twice over: the radio draws several hundred milliamps in bursts, which a shared regulator would turn into a moving supply, and the Hall trigger sensors are ratiometric - their output is a fraction of their own supply, so a supply that moves takes the reported trigger position with it. The sensors therefore sit on the quiet rail alongside the FPGA. The two FPGA regulators are chained rather than sequenced by a dedicated part: both are fed in parallel from the charger's system output, and the 3.3 V regulator's enable pin is tied to the 1.2 V output, so it cannot begin to ramp until the core rail is up. The 1.2 V regulator must not instead be fed from the 3.3 V rail, which would deadlock - neither could ever start. No supervisor is fitted: the microcontroller reads the 3.3 V rail through a divider before releasing the FPGA's reset, which it holds low in any case.
Oscillator	Epson SG-210STF, 12 MHz	The FPGA needs an external oscillator and cannot drive a bare crystal, so this is an active part. Chosen for its 1.8 mA draw, the lowest of the 12 MHz oscillators surveyed, and for a standby pin that lets the microcontroller stop the FPGA clock at 2.7 uA during sleep.

Battery	Single-cell LiPo, capacity not yet fixed	Independent power supply with JST-PH 2.0 mm connection. 2000 mAh is a starting point rather than a decision: the cell dominates the weight budget at roughly 35-40 g, so a smaller one is on the table, and the capacity that makes sense depends on measured current draw
FPGA Design
The iCE40UP5K performs two concurrent RTL functions.
1. Motion-Processing Pipeline
The FPGA communicates directly with the ICM-45686 over SPI, acquires gyroscope and accelerometer measurements and processes them through a complementary filter.
The resulting orientation and motion data are transmitted to the ESP32-S3 over UART.
Planned RTL modules include:
* SPI master, instantiated twice on separate buses - one for the IMU, one for the ADC - so ADC reads never contend with IMU bursts
* IMU register controller
* ADC controller, handling the MCP320x conversion framing
* Gyroscope bias calibration with stillness detection
* CORDIC arctangent for accelerometer tilt
* Fixed-point complementary filter
* Cartridge identification with debounce
* UART transmitter and sensor packet framing, running at 1 Mbaud
2. Cartridge Detection and Input Routing
Each cartridge identifies itself over two dedicated pins, and the FPGA reads them to select the appropriate input path:
* Debounced identification of the installed cartridge, including hot-swap detection
* Sampling the external ADC on whichever receptacle holds the thumbstick, since either can
* Forwarding the cartridge IDs to the ESP32 in the sensor packet's status byte, two bits each. The left hand reports two, the right hand one with the second field reading none, so a single packet format serves both

Which chip reads which input follows from what each is for. The cartridge lines - the D-pad's four directions, the thumbstick's click - terminate on the FPGA, alongside the hardware identification pins, because routing them is the FPGA's second role: it cannot select between an analogue and a digital path for inputs that never reach it. Those inputs travel on to the microcontroller over the serial link that already carries the sensor stream.

The buttons fixed to the motherboard go directly to the microcontroller instead. A button press is a human-timescale event, so the FPGA's determinism buys nothing, and the microcontroller owns the radio - putting a hop in front of signals that are already slow would only add latency. The thumbstick is the deliberate exception to that reasoning: it goes to the FPGA not because it needs determinism, but because driving the external converter demonstrates that the serial controller written for the motion sensor is genuinely general, and works unmodified against a completely different device.
Controls
The standard control set is deliberately ordinary. Games recognise a gamepad by the shape of what it reports, so the eleven standard buttons, the D-pad and the six axes follow the usual arrangement exactly - the device is then recognised without a per-device mapping entry, and on-screen prompts show the right glyphs.

Button	Hand	Note
A, B, X, Y	Right	Fixed to the motherboard rather than on a cartridge, since this arrangement does not vary between layouts
LB / RB	One each	The outer shoulder button
Back / View	Left	
Start / Menu	Right	
L3 / R3	One each	Stick click
Home	Right	Opens the Steam overlay, which is how players leave a game
D-pad	Left	On a cartridge, reported as a hat switch
Sticks, triggers	One each	Six axes in total

The ordering of these is fixed by convention and cannot be rearranged: a game printing "press A" is asking for button one, so moving them makes every prompt wrong.

Additional inputs
Beyond that set are ten assignable inputs, distributed by where there is room for them:

* Left hand: a second bumper inboard of LB, and two rear buttons
* Right hand: a second bumper inboard of RB, two rear buttons, and four extra face buttons below the ABXY cluster

These are reported over the keyboard interface as real keystrokes rather than as extra gamepad buttons. The distinction matters. Extra gamepad buttons beyond the standard set have no agreed meaning, so they depend on the host knowing about this particular device: the Flydigi Vader series, for instance, reuses Microsoft's vendor and product ID and hides its extra buttons in unused bytes of the Xbox 360 report, where nothing decodes them without a driver patch written specifically for that controller. A keystroke needs none of that. It works in every application, including on the desktop, with nothing installed.

A capture button on the left hand sends the host's screenshot keystroke, and a recessed profile button on the right selects between the three stored profiles when held with A, B or Y. The profile button is never reported to the host, since switching happens entirely on the controller.

Modular Cartridge System
The left hand has two receptacles and the right hand one. Either of the left hand's receptacles can take a thumbstick or a D-pad, which is what allows their positions to be swapped between the PlayStation and Xbox layouts. The right hand's receptacle takes a thumbstick only; its ABXY buttons are fixed to the motherboard and wired directly to the ESP32, since nothing about that layout varies between the two conventions.

All three receptacles share an identical connector pinout, including the four digital lines the right hand's never uses, which are left unconnected on that board. This keeps a joystick cartridge a single part number across both hands, for spares and for resale.

The controller supports two swappable input cartridges:
* TMR joystick cartridge
* D-pad cartridge
Each cartridge uses:
* A twist-lock ring for retention, with a magnet to seat and align the cartridge. The magnet only has to pull it into place rather than hold it against gameplay forces, so it can be weaker than a magnet-only design would need - which matters next to the TMR joystick, since that senses magnetic fields
* Two digital hardware-identification pins, pulled high on the motherboard and grounded in a pattern by the cartridge. Three codes are in use - none, thumbstick and D-pad - leaving the fourth spare. Plain GPIO is used rather than a resistor-coded analogue ID because the FPGA has no on-chip ADC and every channel of the external one is committed to the stick axes
The system is inspired by replaceable controller modules such as those used by the DualSense Edge, while extending the concept to multiple input types.
PCB Ecosystem
The complete system is planned around six custom PCBs.
Board	Main Components and Functions
Left motherboard	FPGA, ESP32-S3, IMU, power-path charger, dock contacts and two cartridge receptacles
Right motherboard	FPGA, ESP32-S3, IMU, power-path charger, dock contacts, fixed ABXY buttons and one cartridge receptacle
Joystick cartridge	K-Silver JS13 TMR joystick, connector and joystick hardware ID
D-pad cartridge	Digital directional inputs, connector and D-pad hardware ID
Bridge PCB	USB-C interface, spring-contact arrays, magnets, DOCK_DETECT, the inter-hand serial pair, and routing of the USB data pair to the right hand. Entirely passive - no cell, no charger, no converter
Dongle	ESP32-S3-MINI-1-N8, USB-A plug and status LED
PC Integration
Wirelessly, the dongle assembles both hands' chunks and is what the host enumerates. Wired, the right hand does the assembling and enumerates directly.
Planned PC-side functionality includes:
* Composite HID operation over the USB dongle, with BLE as a fallback
* Simultaneous gamepad and mouse input
* Gyroscope-based mouse or camera control
* Steam Input compatibility
* Per-game input profiles, in addition to the three stored on the controller itself
* Adjustable motion-sensitivity curves
* Controller calibration
* Firmware updates through a custom configuration application

Device Identity
The device presents its own HID vendor and product ID - carried by the dongle when wireless, and by the right hand when wired - rather than spoofing an existing commercial gamepad. A unique identity is required for Steam Input to apply the correct controller profile, for the operating system to bind the right driver, and for the configuration application to reliably target this device. The route is Espressif's vendor ID 0x303A, which carries no open-source condition, unlike the alternatives. Development and bring-up use the default TinyUSB product ID under that vendor, which is sufficient for everything short of distribution. A dedicated product ID would be requested from Espressif's public allocation list only if the project goes to production, and is recorded here as a deferred step rather than a blocker.

Software and Development Tools
Tool	Purpose
VS Code and OSS CAD Suite	Verilog development, synthesis, placement and routing
VaporView	RTL waveform inspection and simulation
Zephyr RTOS and west	ESP32-S3 firmware for both hands and the dongle
KiCad	Schematic capture and PCB layout
Fusion 360	Enclosure and cartridge-mechanism design
Git and GitHub	Version control, documentation and project history
Component Sourcing
Every part in the bill of materials has thousands of units behind it with one exception. The FPGA, in the package this design uses, is thin enough in stock that a second build could be blocked by availability, and it has no substitute - the pin assignment, the toolchain and every timing constraint assume that part.

It is therefore reserved ahead of need rather than ordered at assembly time: a small quantity is pre-purchased into the assembler's parts library, which holds them against the account with no storage cost and no handling charge when the boards are built. Enough are reserved to cover the assembler's minimum quantity and its attrition allowance with margin, since reserving exactly the number of boards planned leaves none. The reservation is non-refundable and tied to that assembler, which is acceptable because their assembly service is the plan regardless.

Fabrication Plan
* Primary PCB manufacturer: JLCPCB
* Alternative manufacturer: PCBWay
* Assembly: JLCPCB PCBA using LCSC-sourced components where available
* PCB construction: Standard four-layer stack-up
* Minimum trace clearance: 0.15 mm
* Minimum via size: 0.20 mm drill / 0.45 mm diameter
All PCB constraints will be reviewed against the selected manufacturer’s current capabilities before fabrication.
Repository Structure
splitGyroController/
├── fpga/
│   ├── spi_master/           # Generic SPI master, drives the IMU and the ADC
│   ├── imu_controller/       # ICM-45686 configuration and burst reads
│   ├── adc_controller/       # MCP320x framing for the joystick axes
│   ├── complementary_filter/ # Gyro bias, CORDIC and sensor fusion
│   ├── cartridge_id/         # Cartridge identification with debounce
│   ├── uart_tx_rx/           # UART and sensor packet framing
│   └── top/                  # Board top level, pin constraints, build script
│       (testbenches live alongside their module in each folder)
├── firmware/
│   ├── common/               # Shared HID descriptor, device identity, packet format
│   ├── esp32-right/          # Primary hand: aggregation, wired USB HID
│   ├── esp32-left/           # Secondary hand: acquisition and ESP-NOW
│   └── esp32-dongle/         # Receives ESP-NOW, presents USB HID to the host
├── pcb/                      # KiCad schematics and PCB layouts
├── mechanical/                # Fusion 360 models and enclosure files
└── docs/                      # Project documentation and datasheets

Validation Plan
Each subsystem will be prototyped and tested before the custom PCBs are designed.
1. FPGA-to-IMU SPI communication
2. Complementary filter implementation in RTL
3. FPGA-to-ESP32 UART communication at 1 Mbaud. The 21-byte packet takes 1.82 ms at 115200, which rivals the radio hop and would dominate the latency budget; 1 Mbaud divides exactly into the 12 MHz clock, so there is no baud error to tolerate
4. USB HID dongle enumeration and reporting (BLE Composite HID deferred to a fallback)
5. Wired docked HID from the right hand, including handover away from the dongle
6. ESP-NOW from each hand to the dongle, the primary input path
7. The right-to-left control channel carrying the active profile and the wired/wireless mode. The dongle is not a recipient: it infers the profile from the chunk headers
8. Joystick ADC acquisition, read by the FPGA over SPI. Prototype with an MCP3204 or MCP3208 rather than the 10-bit MCP3008, so the 12-bit framing being validated is the framing that ships
9. Hall-effect trigger sensing
10. Digital button scanning
11. Dock-contact charging: with the bridge's port powered and both hands docked, confirm both chargers come alive. Prototyped with a TP4056, which proves the contact handoff only - it is a plain charger and cannot validate power-path behaviour, so that needs testing separately once the real part is in hand
12. Cartridge-detection logic using jumper-wire hardware IDs
13. FPGA configuration by the ESP32, streaming the bitstream in at boot and confirming CDONE, including rail-stability sequencing and the failure path where CDONE never asserts
14. Profile storage in flash, switching by modifier combination, survival across power loss, and no leakage of the A/B/Y press while the modifier is held
15. Pairing, including the both-ends gesture, the proximity gate, and re-pairing
16. The keyboard-and-mouse profile, including re-enumeration and holding wired precedence across it
17. HID descriptor validation: the composite descriptor parsed by a descriptor tool and confirmed against the intended item list, before any host relies on it
18. Flashing routes for both hands: the left hand through its own USB-C port, the right hand through the bridge. The two differ, and neither is exercised until PCB bring-up unless tested deliberately
19. Whether any host reads the motion axes natively. The expectation is that none will without an upstream driver written for this device, since gyroscope support in the common controller libraries is implemented per device rather than generically. Recorded as a test rather than an assumption
Where possible, RTL modules will be verified through simulation before hardware testing.
Project Roadmap
* Validate individual subsystems on breadboard
* Develop and simulate the SPI and UART RTL modules
* Implement the fixed-point complementary filter
* Develop cartridge-detection and input-routing logic
* Implement ESP-NOW and USB HID dongle firmware
* Integrate both controller hands
* Design and review all six PCBs
* Fabricate and assemble the first PCB revision
* Develop the enclosure and cartridge mechanism
* Perform end-to-end latency and reliability testing
* Develop the PC configuration application
* Document final performance and design results
Licence
This repository is published for reading rather than reuse. No licence is granted, which under default copyright means the contents are viewable but not licensed for copying, modification or redistribution. That is deliberate rather than an omission.

Breadboard Hardware
Validation is carried out on development boards and prototype parts before any custom PCB is designed. What is on hand determines which validation items are actually blocked.

On hand
Component	Quantity	Notes
iCE40UP5K-B-EVN breakout	1	Stands in for the final UP5K SG48. Same chip family, so pin constraint work largely transfers
ESP32-S3-DevKitC-1-N8R8	3	Two hands and the dongle. Stand in for the ESP32-S3-MINI-1-N8. The dev boards carry octal PSRAM, so they expose fewer free GPIOs than the production module will
MikroE 6DOF IMU 27 Click	2	ICM-45686, headers pre-soldered, COMM SEL set to SPI. The sensor pipeline is already validated on these
MCP3204-CI/P	1	14-PDIP. The 12-bit part that ships, so ADC framing is validated against the real device
MCP3008	2	10-bit. Useful for SPI bus bring-up only; its framing differs from the part that ships
KY-023 joystick module	1	Potentiometer. Exercises the ADC path but not the TMR sensor that ships
DRV5055A1QLPG Hall sensors	12	The same part as the final design, not a proxy. TO-92, breadboards directly
TP4056 Type-C charging modules	3	Plain chargers. Prove the dock contact handoff but cannot validate power-path behaviour
LiPo 3.7 V 2000 mAh	2	Larger than the 1200 mAh target, adequate for bench work
Magnetic pogo pin connector pair	1	Dock contacts
Neodymium N52 magnets	assorted	Retention and alignment experiments
Tactile switches	assorted	Electrically identical to the Kailh switches under consideration; the feel differs
Headers, passives, breadboards, jumpers, USB-C cables	assorted	

Not on hand
* K-Silver JS13 Pro Plus TMR joystick. Needed to answer whether a retention magnet disturbs a magnetic sensor, which affects the cartridge mechanism. Not needed for ADC pipeline validation
* Kailh mouse switches. Affects feel only, and the switch type is still undecided
* USB breakout board. Needed only for the USB-over-pogo-contacts bench test, which is a before-layout item
* Power-path charger. Part not yet selected

Test and measurement
Saleae MSO (2-channel 100 MHz oscilloscope and 8-channel logic analyser, expandable to 20), Fluke 17B+ multimeter, Korad KA3005D bench supply (30 V, 5 A), Hakko FX-888D with a T18-D16 tip, Hakko FA-400 fume extractor, Andonstar ADSM302 microscope, a 10-port powered USB hub, two USB isolators, and an ESD mat with storage.

Current Status
The project is currently in the breadboard-validation and architecture-development phase. Initial work is focused on verifying the communication interfaces, FPGA sensor pipeline and wireless controller architecture before beginning the first custom PCB revision.
