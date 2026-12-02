"""Compare all 256 USB-UART replies with the exported sensor model on macOS/Linux."""

import argparse
import os
from pathlib import Path
import select
import termios
import time
import tty

from bench.export_sensor import read_sensor, reference


def verify(port, model, timeout):
    fd = os.open(port, os.O_RDWR | os.O_NOCTTY | os.O_NONBLOCK)
    try:
        original = termios.tcgetattr(fd)
        try:
            tty.setraw(fd)
            serial = termios.tcgetattr(fd)
            serial[2] |= termios.CLOCAL | termios.CREAD
            serial[2] &= ~getattr(termios, "CRTSCTS", 0)
            serial[4] = serial[5] = termios.B115200
            termios.tcsetattr(fd, termios.TCSANOW, serial)
            termios.tcflush(fd, termios.TCIOFLUSH)
            start = time.monotonic()
            for value in range(256):
                if not select.select([], [fd], [], timeout)[1]:
                    raise OSError(f"write timed out at input 0x{value:02x}")
                os.write(fd, bytes([value]))
                if not select.select([fd], [], [], timeout)[0]:
                    raise OSError(f"reply timed out at input 0x{value:02x}")
                actual = os.read(fd, 1)
                expected = bytes([reference(model, value)])
                if actual != expected:
                    raise ValueError(f"input 0x{value:02x}: expected {expected.hex()}, "
                                     f"got {actual.hex() or 'end of stream'}")
            return time.monotonic() - start
        finally:
            termios.tcsetattr(fd, termios.TCSANOW, original)
    finally:
        os.close(fd)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("model", type=Path)
    parser.add_argument("port", help="e.g. /dev/cu.usbmodem… or /dev/ttyACM0")
    parser.add_argument("--timeout", type=float, default=1.0, help="per-byte timeout in seconds")
    args = parser.parse_args()
    if not args.port or args.timeout <= 0:
        parser.error("a serial port and positive timeout are required")
    try:
        elapsed = verify(args.port, read_sensor(args.model), args.timeout)
    except (OSError, ValueError, termios.error) as error:
        parser.exit(1, f"FAIL: {error}\n")
    print(f"PASS: 256 board replies in {elapsed:.3f} s ({256 / elapsed:.0f} replies/s via USB UART)")


if __name__ == "__main__":
    main()
