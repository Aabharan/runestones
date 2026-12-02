# Runestones MPU on the Tang Nano 9K

The target is the Sipeed Tang Nano 9K, board revision 3674, with the
GW1NR-LV9QN88PC6/I5 FPGA in the QN88P package. nextpnr and Apycula use the
`GW1N-9C` chip database for this part. The constraints were checked against
Sipeed's board specification and production schematic, and placed and routed
with this exact part string.
[Sipeed board specification](https://en.wiki.sipeed.com/hardware/en/tang/Tang-Nano-9K/Nano-9K.html) ·
[Sipeed 3674 schematic](https://dl.sipeed.com/fileList/TANG/Nano%209K/2_Schematic/Tang_nano_9K_3674_schematics.pdf) ·
[Apycula device table](https://github.com/YosysHQ/apicula/wiki/Nextpnr%E2%80%90Himbaechel-Gowin)

| Signal | Package pin | Board function | I/O standard |
| --- | ---: | --- | --- |
| `clk` | 52 | Onboard 27 MHz oscillator | LVCMOS33 |
| `reset_n` | 3 | Active-low S1 user button | LVCMOS18 |
| `uart_rx` | 18 | FPGA receives from BL702 | LVCMOS33 |
| `uart_tx` | 17 | FPGA transmits to BL702 | LVCMOS33 |
| `led_n[0]` | 10 | LED1, overheat | LVCMOS18 |
| `led_n[1]` | 11 | LED2, vibration | LVCMOS18 |
| `led_n[2]` | 13 | LED3, supply fault | LVCMOS18 |

The FPGA drives the LEDs low to light them. Pin 3 is the user reset input for
this design. The JTAG-selection button on pin 4 is unused.
[Sipeed BL702 production pin map](https://github.com/sipeed/RV-Debugger-BL702#tang-nano-9k-3674-production-pin-map) ·
[Apycula electrical constraints](https://github.com/YosysHQ/apicula/blob/master/examples/tangnano9k.cst)

## Program and verify

Use the USB-C data cable and onboard programmer. From the repository root with
the CAD tools on your PATH, detect the part first, then load SRAM. The
configuration is volatile and can be restored by power cycling.

```sh
openFPGALoader -b tangnano9k --detect
make program
make check-board PORT=/dev/cu.usbmodem1234
```

Replace the example port with your board's serial device. Linux systems
typically expose it as `/dev/ttyACM0`. The checker runs on macOS and Linux,
sends each possible byte and compares each response with `models/sensors.json`.
It also prints the observed end-to-end replies per second. The first three LEDs
display the latest response mask. Press S1 to reset the interface and clear
the LEDs.

The protocol is 115200 baud, 8N1 with no flow control. Send one raw byte,
least-significant bit first as standard UART, and wait for one reply per
request. The reply contains the fault mask in bits 2:0 and zeros in bits 7:3.
Malformed start or stop bits are discarded. The receive path uses a two-flop
synchronizer followed by falling-edge detection and mid-bit sampling.
