#!/usr/bin/env bash
#
# Build and flash the FPGA design.
#
#   ./fpga/top/build.sh up5k          full design, iCE40UP5K-B-EVN
#   ./fpga/top/build.sh up5k prog     ...and flash it
#   ./fpga/top/build.sh icestick      cut-down subset, iCEstick (superseded)
#   ./fpga/top/build.sh icestick prog
#
# Defaults to up5k. The iCEstick target is kept only because the subset it
# runs is still a useful isolation test - the full design does not fit on it
# (~1700 LUTs against 1280).
#
# Run from the repository root.
#
set -euo pipefail

# Where the OSS CAD Suite binaries live. Set OSS in the environment to
# override, for a machine that keeps the suite somewhere else.
OSS="${OSS:-$HOME/oss-cad-suite/bin}"
BUILD="build"
BOARD="${1:-up5k}"

COMMON=(
    fpga/imu_controller/imu_controller.v
    fpga/spi_master/spi_master.v
    fpga/uart_tx_rx/sensor_packet.v
    fpga/uart_tx_rx/uart_tx.v
    fpga/cartridge_id/cartridge_id.v
)

case "$BOARD" in
    up5k)
        TOP="top_up5k"
        DEVICE="--up5k"
        PACKAGE="sg48"
        PCF="fpga/top/up5k_evn.pcf"
        SOURCES=(
            fpga/top/top_up5k.v
            "${COMMON[@]}"
            fpga/adc_controller/adc_controller.v
            fpga/adc_controller/adc_sequencer.v
            fpga/complementary_filter/gyro_bias.v
            fpga/complementary_filter/cordic_atan2.v
            fpga/complementary_filter/tilt_angles.v
            fpga/complementary_filter/complementary_filter.v
        )
        ;;
    icestick)
        TOP="top"
        DEVICE="--hx1k"
        PACKAGE="tq144"
        PCF="fpga/top/icestick.pcf"
        SOURCES=(
            fpga/top/top.v
            "${COMMON[@]}"
        )
        ;;
    *)
        echo "unknown board '$BOARD' - expected up5k or icestick" >&2
        exit 1
        ;;
esac

mkdir -p "$BUILD"

echo "==> synthesis (yosys), board $BOARD"
"$OSS/yosys" -q -p "synth_ice40 -top $TOP -json $BUILD/$TOP.json" "${SOURCES[@]}"

echo "==> place and route (nextpnr-ice40)"
"$OSS/nextpnr-ice40" "$DEVICE" --package "$PACKAGE" \
    --json "$BUILD/$TOP.json" \
    --pcf  "$PCF" \
    --asc  "$BUILD/$TOP.asc" 2>&1 | grep -E "Device utilisation|ICESTORM_LC|SB_IO|Max frequency|ERROR"

echo "==> pack bitstream (icepack)"
"$OSS/icepack" "$BUILD/$TOP.asc" "$BUILD/$TOP.bin"

echo "==> built $BUILD/$TOP.bin"

# The UP5K breakout needs J6 shunted 1-2 and 3-4 to accept a direct
# configuration; in its shipped position iceprog talks to the SPI flash
# instead. J51 must be shunted either way or the FPGA gets no clock.
if [[ "${2:-}" == "prog" ]]; then
    echo "==> flashing (iceprog)"
    "$OSS/iceprog" "$BUILD/$TOP.bin"
    echo "==> done"
else
    echo "    to flash:  ./fpga/top/build.sh $BOARD prog"
fi
