#!/bin/bash
# Send commands to the GSC (cr50/Ti50) console via servod and print the output.
# Run inside cros_sdk on the DUT host:  bash gsc_console.sh version sysinfo ccd
P=$(sudo dut-control -o cr50_uart_pty 2>/dev/null)
echo "pty=$P"
[ -n "$P" ] || exit 1
sudo timeout $((2 + $# * 2)) cat "$P" > /tmp/gsc.out &
sleep 0.5
for c in "$@"; do printf '%s\r' "$c" | sudo tee "$P" > /dev/null; sleep 1.5; done
wait
sed 's/\r//g' /tmp/gsc.out
