/* The HID reports the host actually sees, and the descriptors that declare
 * them.
 *
 * Three interfaces when the active profile is IFACE_FULL:
 *
 *   gamepad   11 buttons, a hat, 6 axes - the standard XInput control set,
 *             so SDL and Steam Input recognise it without a mapping entry
 *   keyboard  the ten assignable extras and the capture button, as real
 *             keystrokes that work in any application
 *   mouse     gyro as cursor movement, so gyro aiming works in games that
 *             have no controller support at all
 *
 * Under IFACE_KB_MOUSE_ONLY the gamepad interface is absent entirely. That
 * needs a re-enumeration rather than simply going quiet, because games
 * detect that a gamepad interface EXISTS, not that it is reporting.
 */

#ifndef HID_REPORT_H
#define HID_REPORT_H

#include <stdint.h>
#include "controller_ids.h"

#define REPORT_ID_GAMEPAD   1
#define REPORT_ID_KEYBOARD  2
#define REPORT_ID_MOUSE     3

/* ---------------------------------------------------------------------
 * Gamepad
 *
 * Axes are signed 16-bit, centre 0, matching what SDL expects. Triggers
 * are unsigned, since they only travel one way.
 */
struct __attribute__((packed)) gamepad_report {
	uint8_t report_id;      /* REPORT_ID_GAMEPAD */
	uint16_t buttons;       /* bitmask over enum gamepad_button */
	uint8_t  hat;           /* enum gamepad_hat */
	int16_t  lx, ly;
	int16_t  rx, ry;
	uint8_t  lt, rt;

	/* Motion, always present - the DualSense model. Profiles never add or
	 * remove these; what a profile changes is whether the gyro is ALSO
	 * translated into mouse movement.
	 *
	 * These are the RAW rates and accelerations, not the complementary
	 * filter's output. The fused orientation drives the gyro-to-mouse
	 * translation instead, which is the path that actually ships. Putting
	 * fused angles here would hide the sensor fusion in a field nothing
	 * currently reads.
	 *
	 * Nothing reads these today: SDL implements gyro per-device in its
	 * HIDAPI drivers (PS5 motion is parsed in SDL_hidapi_ps5.c and surfaced
	 * only because that driver registers sensors), and there is no generic
	 * path from arbitrary HID axes to SDL_SENSOR_GYRO. They are here for a
	 * future upstream driver keyed to this VID/PID.
	 *
	 * Added now rather than later on purpose: changing a report descriptor
	 * after a host has cached a mapping against the VID/PID causes exactly
	 * the misbinding this project set out to avoid.
	 */
	int16_t gyro_x,  gyro_y,  gyro_z;
	int16_t accel_x, accel_y, accel_z;
};

/* ---------------------------------------------------------------------
 * Keyboard
 *
 * Boot-protocol shape: a modifier byte, a reserved byte, and six key
 * slots. Six is the standard limit and far more than ten extras will ever
 * need simultaneously.
 */
#define KEYBOARD_MAX_KEYS 6

struct __attribute__((packed)) keyboard_report {
	uint8_t report_id;      /* REPORT_ID_KEYBOARD */
	uint8_t modifiers;      /* ctrl/shift/alt/gui bitmask */
	uint8_t reserved;       /* always 0, required by the boot protocol */
	uint8_t keys[KEYBOARD_MAX_KEYS];   /* HID usage codes, 0 = empty */
};

/* ---------------------------------------------------------------------
 * Mouse
 *
 * Relative movement, which is what gyro aiming wants: deltas, never an
 * absolute position, so nothing accumulates and nothing drifts to a corner.
 */
struct __attribute__((packed)) mouse_report {
	uint8_t report_id;      /* REPORT_ID_MOUSE */
	uint8_t buttons;        /* bit 0 left, 1 right, 2 middle */
	int16_t dx, dy;
	int8_t  wheel;
};

/* ---------------------------------------------------------------------
 * Descriptors
 *
 * Defined in hid_report.c so there is exactly one copy. The dongle and the
 * right hand both build from these, which is the whole reason this file
 * exists - two implementations would drift.
 */
extern const uint8_t hid_descriptor_full[];
extern const uint16_t hid_descriptor_full_len;

extern const uint8_t hid_descriptor_kb_mouse[];
extern const uint16_t hid_descriptor_kb_mouse_len;

/* Which descriptor a profile calls for. */
static inline const uint8_t *hid_descriptor_for(enum interface_set set,
                                                uint16_t *len_out)
{
	if (set == IFACE_KB_MOUSE_ONLY) {
		*len_out = hid_descriptor_kb_mouse_len;
		return hid_descriptor_kb_mouse;
	}
	*len_out = hid_descriptor_full_len;
	return hid_descriptor_full;
}

#endif /* HID_REPORT_H */
