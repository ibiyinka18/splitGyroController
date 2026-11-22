/* The ESP-NOW chunk: what one half sends, once per report period.
 *
 * Each half maps its OWN inputs through the active profile and sends a
 * finished contribution. The assembling device - the dongle wirelessly, the
 * right half when wired - merges two chunks into one HID report. It knows
 * the report layout but applies no mapping of its own, so profiles never
 * have to exist on it as well.
 *
 * Every chunk carries the profile id it was mapped under. A report is only
 * assembled when both halves' current chunks agree on it; during a
 * transition the last consistent pair is re-emitted. That closes the window
 * where one half has switched and the other has not, with no handshake and
 * no phantom inputs.
 */

#ifndef CHUNK_H
#define CHUNK_H

#include <stdint.h>
#include "controller_ids.h"

#define CHUNK_MAGIC    0x5A
#define CHUNK_VERSION  1

enum chunk_source {
	CHUNK_FROM_LEFT  = 0,
	CHUNK_FROM_RIGHT = 1
};

/* Packed because this crosses a radio link between separately compiled
 * builds; the layout has to be identical on both sides regardless of what
 * the compiler would prefer for alignment.
 */
struct __attribute__((packed)) chunk {
	uint8_t magic;          /* CHUNK_MAGIC, a cheap sanity check */
	uint8_t version;        /* reject a mismatched build rather than
	                           misinterpret its fields */
	uint8_t source;         /* enum chunk_source */
	uint8_t profile;        /* low nibble: enum profile_id
	                           high nibble: reserved */
	uint8_t seq;            /* wraps; lets the receiver spot gaps */

	/* Gamepad contribution. Each half sets only its own bits and leaves
	 * the rest clear, so the assembler can OR the two together.
	 */
	uint16_t buttons;       /* bitmask over enum gamepad_button */
	uint8_t  hat;           /* enum gamepad_hat; left half only,
	                           HAT_CENTRED from the right */

	int16_t stick_x;        /* this half's stick, signed, centre 0 */
	int16_t stick_y;
	uint8_t trigger;        /* 0-255, this half's trigger */

	/* The ten assignable extras, as a bitmask over enum extra_input.
	 * Each half sets only the bits in its own range. What key each one
	 * sends is resolved from the profile, not here.
	 */
	uint16_t extras;

	uint8_t capture;        /* left half only; 1 while held */

	/* Motion. Both halves always send; the assembler picks whichever the
	 * profile's handedness names. Raw axes travel alongside the fused
	 * angles so a host that wants to do its own fusion still can, which
	 * is what Steam Input expects.
	 */
	int16_t accel_x, accel_y, accel_z;
	int16_t gyro_x,  gyro_y,  gyro_z;
	int16_t pitch, roll;

	/* Status, mirroring the FPGA packet's status byte */
	uint8_t cart_a;         /* 0b11 means nothing inserted */
	uint8_t cart_b;         /* always 0b11 from the right half */
	uint8_t flags;          /* bit 0 calibrated, bit 1 is_still,
	                           bit 2 battery low */
	uint8_t battery;        /* 0-100 percent */
};

#define CHUNK_FLAG_CALIBRATED  0x01
#define CHUNK_FLAG_IS_STILL    0x02
#define CHUNK_FLAG_BATTERY_LOW 0x04

/* ESP-NOW allows 250 bytes; this is far inside that, so there is room to
 * extend without fragmenting. Bump CHUNK_VERSION if the layout changes.
 */
_Static_assert(sizeof(struct chunk) <= 250, "chunk exceeds the ESP-NOW payload");

/* ---------------------------------------------------------------------
 * Report rate
 *
 * The FPGA publishes filtered samples at 200 Hz, and full-speed USB HID
 * polls at a 1 ms minimum, so sub-millisecond reporting is unreachable
 * regardless. 200 Hz matches the source and leaves the radio idle most of
 * the time, which matters because two halves share one channel.
 */
#define CHUNK_RATE_HZ  200

/* How long the assembler waits before treating a half as gone. Three
 * missed chunks, so a single dropped frame does not blank an input.
 */
#define CHUNK_TIMEOUT_MS  20

#endif /* CHUNK_H */
