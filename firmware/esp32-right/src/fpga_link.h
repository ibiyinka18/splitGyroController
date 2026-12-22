/* Receives the sensor packet the FPGA streams over uart.
 *
 * Packet, 31 bytes, as built by fpga/uart_tx_rx/sensor_packet.v:
 *
 *   0xAA 0x55 | seq | status | 12 sensor | 4 angle | 8 stick | 2 digital | xor
 *
 * Status byte:  [0] calibrated  [1] is_still  [3:2] cart_a  [5:4] cart_b
 * A receptacle id of 0b11 means nothing is inserted. The right hand has one
 * receptacle, so cart_b always reads 0b11 there.
 *
 * Both receptacles' sticks are always present. Only the ones whose receptacle
 * id says "stick" mean anything.
 *
 * Multi-byte fields are big endian. Note this is the opposite of how the
 * ICM-45686 returns them on the wire - the RTL already swaps them, so by the
 * time a packet reaches here everything is in the conventional order.
 *
 * A uart stream has no packet boundaries, so the receiver cannot simply read
 * 31 bytes at a time. Start mid-packet and every read after it is offset by
 * the same few bytes forever, producing values that look plausible and are
 * completely wrong. Hence the sync hunt, and the checksum before trusting
 * anything.
 */

#ifndef FPGA_LINK_H
#define FPGA_LINK_H

#include <zephyr/kernel.h>
#include <zephyr/device.h>

#define CART_NONE 0x3  /* 0b11 - nothing in the receptacle */

struct sensor_packet {
	uint8_t seq;
	bool    calibrated;	/* gyro bias has been learned */
	bool    is_still;	/* controller currently stationary */
	uint8_t cart_a;		/* receptacle ids, CART_NONE if empty */
	uint8_t cart_b;

	int16_t accel_x, accel_y, accel_z;
	int16_t gyro_x,  gyro_y,  gyro_z;
	int16_t pitch,   roll;	/* fused, +/-180 deg over the 16-bit range */

	/* Raw ADC counts, 0-4095, resting near 2048. Not yet calibrated. */
	uint16_t stick_a_x, stick_a_y;
	uint16_t stick_b_x, stick_b_y;

	/* Debounced by the FPGA, 1 = pressed */
	uint8_t cart_a_lines;	/* [3:0], the receptacle's four shared lines */
	uint8_t cart_b_lines;
	uint8_t extras;		/* [1:0] rear 1-2, [5:2] face 1-4. Same order as
				 * enum extra_input from EXTRA_R_BACK_1 up.
				 * Always 0 on the left hand
				 */
};

/* Start receiving. The uart ISR fills a ring buffer; fpga_link_get drains it.
 * Returns 0 on success, negative errno otherwise.
 */
int fpga_link_init(const struct device *uart);

/* Non-blocking. Returns true and fills out when a whole, checksum-valid
 * packet is ready.
 */
bool fpga_link_get(struct sensor_packet *out);

/* Diagnostics. A rising bad-checksum count usually means a baud mismatch or
 * a noisy link; rising drops mean packets are being lost upstream.
 */
uint32_t fpga_link_bad_checksums(void);
uint32_t fpga_link_dropped(void);
uint32_t fpga_link_overruns(void);

#endif /* FPGA_LINK_H */
