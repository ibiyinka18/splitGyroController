/* Device identity and input numbering. Shared by both halves and the dongle.
 *
 * Nothing here may differ between the three builds. The dongle assembles a
 * report from two halves that each mapped their own inputs, so if any of
 * them disagrees about what button 3 means, the result is silently wrong
 * rather than broken.
 */

#ifndef CONTROLLER_IDS_H
#define CONTROLLER_IDS_H

/* ---------------------------------------------------------------------
 * USB identity
 *
 * Espressif's vendor ID, which they allocate product IDs under free of
 * charge via github.com/espressif/usb-pids. No open-source condition,
 * unlike pid.codes.
 *
 * Deliberately NOT a spoofed Xbox identity. Flydigi reuse Microsoft's
 * 0x045e:0x028e, which locks them into the Xbox 360 report format and
 * forces their extra buttons into unused bytes 19-20 of that packet -
 * where nothing decodes them without a driver patch. Our extras are
 * keyboard keys instead, which every host already understands.
 */
#define USB_VID             0x303A
#define USB_PID             0x0000  /* TODO: apply before the Steam Input work */

#define USB_MANUFACTURER    "Ibiyinka"
#define USB_PRODUCT         "Split Gyro Controller"

/* ---------------------------------------------------------------------
 * Gamepad buttons
 *
 * The numbering follows the XInput convention and must not be rearranged.
 * A game that prints "press A" expects button 1; moving things here makes
 * every on-screen prompt wrong. These are bit positions in the report's
 * button field, so button 1 is bit 0.
 */
enum gamepad_button {
	BTN_A         = 0,   /* right half, fixed to the motherboard */
	BTN_B         = 1,
	BTN_X         = 2,
	BTN_Y         = 3,
	BTN_LB        = 4,   /* left half,  standard bumper */
	BTN_RB        = 5,   /* right half, standard bumper */
	BTN_BACK      = 6,   /* left half  - "View" on Xbox, "Create" on DualSense */
	BTN_START     = 7,   /* right half - "Menu" on Xbox, "Options" on DualSense */
	BTN_L3        = 8,   /* left stick click */
	BTN_R3        = 9,   /* right stick click */
	BTN_HOME      = 10,  /* right half - opens the Steam overlay */
	GAMEPAD_BUTTON_COUNT = 11
};

/* D-pad as a hat switch rather than four buttons, which is what a host
 * expects and what SDL maps automatically. Values are the standard 8-way
 * encoding; 8 means centred.
 */
enum gamepad_hat {
	HAT_UP = 0, HAT_UP_RIGHT, HAT_RIGHT, HAT_DOWN_RIGHT,
	HAT_DOWN,   HAT_DOWN_LEFT, HAT_LEFT, HAT_UP_LEFT,
	HAT_CENTRED = 8
};

/* ---------------------------------------------------------------------
 * Extra inputs
 *
 * These are NOT gamepad buttons. They are reported over the keyboard
 * interface as real keystrokes, so they work in any application without
 * driver support, vendor software or Steam. Which key each one sends is a
 * per-profile setting; these indices only identify the physical input.
 *
 * Layout follows the Flydigi Vader 5 Pro's shape: a second bumper inboard
 * of the standard one (their LM/RM), back paddles, and extra face buttons
 * below the main cluster (their C/Z).
 */
enum extra_input {
	/* left half: 3 */
	EXTRA_L_BUMPER   = 0,   /* LM, inboard of LB */
	EXTRA_L_BACK_1   = 1,
	EXTRA_L_BACK_2   = 2,

	/* right half: 7 */
	EXTRA_R_BUMPER   = 3,   /* RM, inboard of RB */
	EXTRA_R_BACK_1   = 4,
	EXTRA_R_BACK_2   = 5,
	EXTRA_R_FACE_1   = 6,   /* below the ABXY cluster */
	EXTRA_R_FACE_2   = 7,
	EXTRA_R_FACE_3   = 8,
	EXTRA_R_FACE_4   = 9,

	EXTRA_COUNT = 10
};

#define EXTRA_LEFT_COUNT   3
#define EXTRA_RIGHT_COUNT  7

/* Capture is separate from the ten assignable extras: it has a fixed job,
 * sending whatever keystroke the host uses for a screenshot. Left half,
 * matching where a Joy-Con puts it.
 */
#define CAPTURE_IS_LEFT_HALF  1

/* ---------------------------------------------------------------------
 * Analogue axes
 */
enum gamepad_axis {
	AXIS_LX = 0, AXIS_LY,
	AXIS_RX,     AXIS_RY,
	AXIS_LT,     AXIS_RT,
	GAMEPAD_AXIS_COUNT
};

/* ---------------------------------------------------------------------
 * Profiles
 *
 * Three, stored on each half, selected by the modifier button plus A, B or
 * Y. The modifier lives on the right half and is never reported to the
 * host - switching happens entirely on the controller.
 */
#define PROFILE_COUNT  3

enum profile_id {
	PROFILE_1 = 0,
	PROFILE_2 = 1,
	PROFILE_3 = 2,
	PROFILE_INVALID = 0xF   /* header value meaning "not yet known" */
};

/* Which USB interfaces a profile needs. The assembling device reads the
 * profile id out of the chunk header and looks it up here - there is no
 * separate notification, so there is no ordering problem between a push
 * and the chunks changing.
 *
 * KB_MOUSE_ONLY forces a re-enumeration that drops the gamepad interface
 * entirely. Leaving it present but idle does not work: games detect that a
 * gamepad interface EXISTS, not that it is reporting.
 */
enum interface_set {
	IFACE_FULL          = 0,  /* gamepad + keyboard + mouse */
	IFACE_KB_MOUSE_ONLY = 1   /* keyboard + mouse, gamepad absent */
};

/* ---------------------------------------------------------------------
 * Handedness
 *
 * Per profile, not a mode. Undocked it decides which half's gyro drives
 * aiming, since each hand moves independently. Docked the halves are rigid
 * so both gyros see the same motion, and the preferred half's is used.
 *
 * Both halves always send motion; the assembling device picks. The
 * alternative - only the active half transmitting - would need a round
 * trip whenever handedness changed, for no saving.
 */
enum handedness {
	HAND_RIGHT = 0,
	HAND_LEFT  = 1
};

#endif /* CONTROLLER_IDS_H */
