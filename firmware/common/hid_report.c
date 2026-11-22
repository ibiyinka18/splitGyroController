/* HID report descriptors.
 *
 * One copy, shared by the dongle and by the right hand's wired mode. Two
 * implementations would drift, and a descriptor mismatch between the two
 * paths would show up as "it works wired but not wireless" - the kind of
 * bug that costs days.
 *
 * NOT YET VALIDATED. These are written against the HID specification and
 * the report structs in hid_report.h, and the byte counts have been checked
 * to agree with those structs, but no host has parsed them. A wrong byte
 * here produces a device that enumerates and then behaves strangely, with
 * no useful error message. Before relying on them, run the bytes through a
 * descriptor parser (hidrd, or the USB-IF HID Descriptor Tool) and confirm
 * the decoded item list matches the intent in the comments.
 *
 * Layout notes, so the structs and the descriptors can be checked against
 * each other:
 *
 *   gamepad   1 id + 11 buttons + 5 pad (2 B) + hat (1 B)
 *             + 4 axes x 16 bit (8 B) + 2 triggers x 8 bit (2 B)
 *             + 6 motion x 16 bit (12 B) = 26 B
 *   keyboard  1 id + modifiers (1 B) + reserved (1 B) + 6 keys (6 B) = 9 B
 *   mouse     1 id + 3 buttons + 5 pad (1 B) + dx,dy x 16 bit (4 B)
 *             + wheel (1 B) = 7 B
 */

#include "hid_report.h"

/* The gamepad collection. The standard XInput control set - 11 buttons, a
 * hat and 6 axes - because that is what SDL recognises without a per-device
 * mapping entry, followed by six motion axes under a vendor usage page.
 *
 * The extras are not here; they go out as keystrokes instead.
 */
#define GAMEPAD_COLLECTION \
	0x05, 0x01,             /* Usage Page (Generic Desktop)        */ \
	0x09, 0x05,             /* Usage (Game Pad)                    */ \
	0xA1, 0x01,             /* Collection (Application)            */ \
	0x85, REPORT_ID_GAMEPAD,/*   Report ID                         */ \
	                                                                  \
	0x05, 0x09,             /*   Usage Page (Button)               */ \
	0x19, 0x01,             /*   Usage Minimum (Button 1)          */ \
	0x29, 0x0B,             /*   Usage Maximum (Button 11)         */ \
	0x15, 0x00,             /*   Logical Minimum (0)               */ \
	0x25, 0x01,             /*   Logical Maximum (1)               */ \
	0x75, 0x01,             /*   Report Size (1)                   */ \
	0x95, 0x0B,             /*   Report Count (11)                 */ \
	0x81, 0x02,             /*   Input (Data,Var,Abs)              */ \
	0x75, 0x01,             /*   Report Size (1)                   */ \
	0x95, 0x05,             /*   Report Count (5)                  */ \
	0x81, 0x03,             /*   Input (Const) - pad to 16 bits    */ \
	                                                                  \
	0x05, 0x01,             /*   Usage Page (Generic Desktop)      */ \
	0x09, 0x39,             /*   Usage (Hat switch)                */ \
	0x15, 0x00,             /*   Logical Minimum (0)               */ \
	0x25, 0x07,             /*   Logical Maximum (7)               */ \
	0x35, 0x00,             /*   Physical Minimum (0)              */ \
	0x46, 0x3B, 0x01,       /*   Physical Maximum (315 degrees)    */ \
	0x65, 0x14,             /*   Unit (Degrees)                    */ \
	0x75, 0x08,             /*   Report Size (8)                   */ \
	0x95, 0x01,             /*   Report Count (1)                  */ \
	0x81, 0x42,             /*   Input (Data,Var,Abs,Null) - 8 is  */ \
	                        /*     centred, hence the null state   */ \
	0x65, 0x00,             /*   Unit (None)                       */ \
	                                                                  \
	0x09, 0x30,             /*   Usage (X)   - left stick          */ \
	0x09, 0x31,             /*   Usage (Y)                         */ \
	0x09, 0x33,             /*   Usage (Rx)  - right stick         */ \
	0x09, 0x34,             /*   Usage (Ry)                        */ \
	0x16, 0x00, 0x80,       /*   Logical Minimum (-32768)          */ \
	0x26, 0xFF, 0x7F,       /*   Logical Maximum (32767)           */ \
	0x75, 0x10,             /*   Report Size (16)                  */ \
	0x95, 0x04,             /*   Report Count (4)                  */ \
	0x81, 0x02,             /*   Input (Data,Var,Abs)              */ \
	                                                                  \
	0x09, 0x32,             /*   Usage (Z)   - left trigger        */ \
	0x09, 0x35,             /*   Usage (Rz)  - right trigger       */ \
	0x15, 0x00,             /*   Logical Minimum (0)               */ \
	0x26, 0xFF, 0x00,       /*   Logical Maximum (255)             */ \
	0x75, 0x08,             /*   Report Size (8)                   */ \
	0x95, 0x02,             /*   Report Count (2)                  */ \
	0x81, 0x02,             /*   Input (Data,Var,Abs)              */ \
	                                                                  \
	/* Motion: 3-axis gyro rate then 3-axis acceleration, raw.        \
	 * A vendor-defined usage page rather than Generic Desktop,       \
	 * because the rotation usages are already spent on the right     \
	 * stick and the triggers, and because no generic host parses     \
	 * motion out of a gamepad collection anyway. A future SDL        \
	 * HIDAPI driver keyed to this VID/PID knows where to look;       \
	 * every other host ignores these harmlessly.                     \
	 */                                                               \
	0x06, 0x00, 0xFF,       /*   Usage Page (Vendor Defined FF00)  */ \
	0x09, 0x20,             /*   Usage (Vendor 0x20) - motion      */ \
	0x16, 0x00, 0x80,       /*   Logical Minimum (-32768)          */ \
	0x26, 0xFF, 0x7F,       /*   Logical Maximum (32767)           */ \
	0x75, 0x10,             /*   Report Size (16)                  */ \
	0x95, 0x06,             /*   Report Count (6)                  */ \
	0x81, 0x02,             /*   Input (Data,Var,Abs)              */ \
	0xC0                    /* End Collection                      */

/* Carries the ten assignable extras and the capture button as real
 * keystrokes. This is what makes them work with no driver, no vendor
 * software and no Steam - the thing Flydigi's spare-bytes approach cannot
 * do.
 */
#define KEYBOARD_COLLECTION \
	0x05, 0x01,             /* Usage Page (Generic Desktop)        */ \
	0x09, 0x06,             /* Usage (Keyboard)                    */ \
	0xA1, 0x01,             /* Collection (Application)            */ \
	0x85, REPORT_ID_KEYBOARD,/*  Report ID                         */ \
	                                                                  \
	0x05, 0x07,             /*   Usage Page (Keyboard)             */ \
	0x19, 0xE0,             /*   Usage Minimum (Left Control)      */ \
	0x29, 0xE7,             /*   Usage Maximum (Right GUI)         */ \
	0x15, 0x00,             /*   Logical Minimum (0)               */ \
	0x25, 0x01,             /*   Logical Maximum (1)               */ \
	0x75, 0x01,             /*   Report Size (1)                   */ \
	0x95, 0x08,             /*   Report Count (8)                  */ \
	0x81, 0x02,             /*   Input (Data,Var,Abs) - modifiers  */ \
	                                                                  \
	0x75, 0x08,             /*   Report Size (8)                   */ \
	0x95, 0x01,             /*   Report Count (1)                  */ \
	0x81, 0x03,             /*   Input (Const) - reserved byte     */ \
	                                                                  \
	0x19, 0x00,             /*   Usage Minimum (0)                 */ \
	0x29, 0xFF,             /*   Usage Maximum (255)               */ \
	0x15, 0x00,             /*   Logical Minimum (0)               */ \
	0x26, 0xFF, 0x00,       /*   Logical Maximum (255)             */ \
	0x75, 0x08,             /*   Report Size (8)                   */ \
	0x95, 0x06,             /*   Report Count (6)                  */ \
	0x81, 0x00,             /*   Input (Data,Array) - key slots    */ \
	0xC0                    /* End Collection                      */

/* Gyro as cursor movement, so gyro aiming works in games with no
 * controller support at all. Relative, never absolute - deltas do not
 * accumulate, so nothing drifts into a screen corner.
 */
#define MOUSE_COLLECTION \
	0x05, 0x01,             /* Usage Page (Generic Desktop)        */ \
	0x09, 0x02,             /* Usage (Mouse)                       */ \
	0xA1, 0x01,             /* Collection (Application)            */ \
	0x85, REPORT_ID_MOUSE,  /*   Report ID                         */ \
	0x09, 0x01,             /*   Usage (Pointer)                   */ \
	0xA1, 0x00,             /*   Collection (Physical)             */ \
	                                                                  \
	0x05, 0x09,             /*     Usage Page (Button)             */ \
	0x19, 0x01,             /*     Usage Minimum (Button 1)        */ \
	0x29, 0x03,             /*     Usage Maximum (Button 3)        */ \
	0x15, 0x00,             /*     Logical Minimum (0)             */ \
	0x25, 0x01,             /*     Logical Maximum (1)             */ \
	0x75, 0x01,             /*     Report Size (1)                 */ \
	0x95, 0x03,             /*     Report Count (3)                */ \
	0x81, 0x02,             /*     Input (Data,Var,Abs)            */ \
	0x75, 0x05,             /*     Report Size (5)                 */ \
	0x95, 0x01,             /*     Report Count (1)                */ \
	0x81, 0x03,             /*     Input (Const) - pad to a byte   */ \
	                                                                  \
	0x05, 0x01,             /*     Usage Page (Generic Desktop)    */ \
	0x09, 0x30,             /*     Usage (X)                       */ \
	0x09, 0x31,             /*     Usage (Y)                       */ \
	0x16, 0x00, 0x80,       /*     Logical Minimum (-32768)        */ \
	0x26, 0xFF, 0x7F,       /*     Logical Maximum (32767)         */ \
	0x75, 0x10,             /*     Report Size (16)                */ \
	0x95, 0x02,             /*     Report Count (2)                */ \
	0x81, 0x06,             /*     Input (Data,Var,Rel)            */ \
	                                                                  \
	0x09, 0x38,             /*     Usage (Wheel)                   */ \
	0x15, 0x81,             /*     Logical Minimum (-127)          */ \
	0x25, 0x7F,             /*     Logical Maximum (127)           */ \
	0x75, 0x08,             /*     Report Size (8)                 */ \
	0x95, 0x01,             /*     Report Count (1)                */ \
	0x81, 0x06,             /*     Input (Data,Var,Rel)            */ \
	0xC0,                   /*   End Collection                    */ \
	0xC0                    /* End Collection                      */

/* Everything, for the normal profiles. */
const uint8_t hid_descriptor_full[] = {
	GAMEPAD_COLLECTION,
	KEYBOARD_COLLECTION,
	MOUSE_COLLECTION
};
const uint16_t hid_descriptor_full_len = sizeof(hid_descriptor_full);

/* The keyboard-and-mouse profile. The gamepad collection is absent rather
 * than idle: games check whether a gamepad interface EXISTS, so leaving it
 * present and quiet does not achieve the goal. Switching to this descriptor
 * requires a re-enumeration.
 */
const uint8_t hid_descriptor_kb_mouse[] = {
	KEYBOARD_COLLECTION,
	MOUSE_COLLECTION
};
const uint16_t hid_descriptor_kb_mouse_len = sizeof(hid_descriptor_kb_mouse);
