/* The ESP-NOW chunk: what one hand sends, once per report period.
 *
 * Each hand maps its OWN inputs through the active profile and sends a
 * finished contribution. The assembling device - the dongle wirelessly, the
 * right hand when wired - merges two chunks into one HID report. It knows
 * the report layout but applies no mapping of its own, so profiles never
 * have to exist on it as well.
 *
 * Every chunk carries the profile id it was mapped under. A report is only
 * assembled when both hands' current chunks agree on it; during a
 * transition the last consistent pair is re-emitted. That closes the window
 * where one hand has switched and the other has not, with no handshake and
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
	uint8_t rate;           /* enum chunk_rate this hand is currently sending
	                           at. the assembler needs it to know how stale a
	                           chunk is allowed to get before the hand counts
	                           as gone, since the two hands run at different
	                           rates */

	/* Gamepad contribution. Each hand sets only its own bits and leaves
	 * the rest clear, so the assembler can OR the two together.
	 */
	uint16_t buttons;       /* bitmask over enum gamepad_button */
	uint8_t  hat;           /* enum gamepad_hat; left hand only,
	                           HAT_CENTRED from the right */

	int16_t stick_x;        /* this hand's stick, signed, centre 0 */
	int16_t stick_y;
	uint8_t trigger;        /* 0-255, this hand's trigger */

	/* The ten assignable extras, as a bitmask over enum extra_input.
	 * Each hand sets only the bits in its own range. What key each one
	 * sends is resolved from the profile, not here.
	 */
	uint16_t extras;

	uint8_t capture;        /* left hand only; 1 while held */

	/* Motion. Both hands always send; the assembler picks whichever the
	 * profile's handedness names. Raw axes travel alongside the fused
	 * angles so a host that wants to do its own fusion still can, which
	 * is what Steam Input expects.
	 */
	int16_t accel_x, accel_y, accel_z;
	int16_t gyro_x,  gyro_y,  gyro_z;
	int16_t pitch, roll;

	/* Status, mirroring the FPGA packet's status byte */
	uint8_t cart_a;         /* 0b11 means nothing inserted */
	uint8_t cart_b;         /* always 0b11 from the right hand */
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
 * Report rate - asymmetric, and set at runtime
 *
 * The two hands do not run at the same rate, because only one of them is
 * doing anything rate-sensitive.
 *
 * Buttons and sticks are human-timescale; 200 Hz is already more than
 * fingers can exercise. What benefits from rate is the gyro feeding the
 * mouse, and only ONE hand's gyro is active at a time - handedness is a
 * per-profile setting, already distributed over the control channel.
 *
 * So the active-gyro hand transmits fast and the other stays at 200 Hz.
 * That hands the airtime against both going fast, and spends it precisely
 * where it is felt.
 *
 * The USB endpoint polls at 1 kHz regardless of any of this. Polling faster
 * than the data arrives still cuts latency - data landing at a random point
 * in a 2 ms window waits 1.0 ms on average to be collected at 500 Hz, but
 * 0.5 ms at 1 kHz. Duplicate reports in between cost nothing.
 *
 * WHICH RATE THE FAST HAND ACTUALLY USES IS NOT YET KNOWN. It is bounded by
 * ESP-NOW jitter rather than by throughput: CSMA/CA means every frame waits
 * for a clear channel and backs off on collision, so a busy 2.4 GHz
 * environment turns a nominal 1 ms interval into an occasional multi-ms
 * stall. Consistent latency beats low-but-variable latency for aiming. The
 * number comes from measuring the jitter distribution with two transmitters
 * live, not from a datasheet.
 *
 * Hence this enum rather than a constant: the firmware is built to be told
 * its rate rather than to assume one.
 */
enum chunk_rate {
	CHUNK_RATE_200HZ = 0,   /* the idle hand, and the fallback everywhere */
	CHUNK_RATE_500HZ = 1,   /* expected to sustain comfortably */
	CHUNK_RATE_1KHZ  = 2    /* the target; may not survive contention */
};

static inline uint16_t chunk_rate_hz(uint8_t r)
{
	switch (r) {
	case CHUNK_RATE_1KHZ:  return 1000;
	case CHUNK_RATE_500HZ: return 500;
	default:               return 200;
	}
}

/* Until measured, both hands start here. The control channel raises the
 * active-gyro hand once a profile is loaded.
 */
#define CHUNK_RATE_DEFAULT  CHUNK_RATE_200HZ

/* How long the assembler waits before treating a hand as gone, expressed in
 * missed chunks rather than milliseconds - 20 ms is three missed chunks at
 * 200 Hz but twenty at 1 kHz, which would be far too slow to notice a hand
 * switching off.
 *
 * On timeout the hand's fields are ZEROED, not held. Centring its stick and
 * releasing its buttons is safer than leaving a stuck input: a held
 * direction in a game is worse than a dead one.
 */
#define CHUNK_TIMEOUT_MISSED  3

static inline uint16_t chunk_timeout_ms(uint8_t rate)
{
	return (CHUNK_TIMEOUT_MISSED * 1000) / chunk_rate_hz(rate);
}

#endif /* CHUNK_H */
