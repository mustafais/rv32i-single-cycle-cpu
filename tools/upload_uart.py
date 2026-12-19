#!/usr/bin/env python3
"""Upload fixed-size IMEM and DMEM images over UART."""

import argparse
from pathlib import Path
import struct
import sys
import time

import serial


DEFAULT_IMEM_DEPTH = 4096
DEFAULT_DMEM_DEPTH = 4096
DEFAULT_BAUD = 115200
RECEIVER_KILL_BYTE = b"\x03"  # Ctrl-C / ETX


def load_image(path: Path, depth: int) -> bytes:
    expected_size = depth * 4
    raw = path.read_bytes()
    if len(raw) == expected_size:
        return raw

    # Also accept the repository's one-32-bit-word-per-line .mem format and
    # zero-fill the remainder of the fixed-size memory image.
    words = []
    for line in raw.decode("ascii").splitlines():
        token = line.split("#", 1)[0].strip()
        if token:
            words.append(int(token, 16))
    if len(words) > depth or any(word < 0 or word > 0xFFFFFFFF for word in words):
        raise ValueError(f"hex image contains more than {depth} words")
    return b"".join(struct.pack("<I", word) for word in words).ljust(expected_size, b"\0")


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("port", help="serial port, e.g. COM5 or /dev/ttyUSB0")
    parser.add_argument("image", type=Path, help="binary or .mem instruction image")
    parser.add_argument("--data-image", type=Path,
                        help="optional binary or .mem data-memory image")
    parser.add_argument("--imem-depth", type=int, default=DEFAULT_IMEM_DEPTH)
    parser.add_argument("--dmem-depth", type=int, default=DEFAULT_DMEM_DEPTH)
    parser.add_argument("--baud", type=int, default=DEFAULT_BAUD)
    args = parser.parse_args()

    try:
        imem = load_image(args.image, args.imem_depth)
        dmem = (load_image(args.data_image, args.dmem_depth)
                if args.data_image else b"\0" * (args.dmem_depth * 4))
    except (UnicodeDecodeError, ValueError) as error:
        parser.error(str(error))

    # The loader expects IMEM first, then DMEM, with each word little-endian.
    image = imem + dmem
    with serial.Serial(args.port, args.baud, bytesize=8, parity="N",
                       stopbits=1, timeout=0.1, xonxoff=False,
                       rtscts=False, dsrdtr=False) as port:
        port.write(image)
        port.flush()

        print("Upload finished. Listening for CPU output...")

        try:
            while True:
                received = port.read(port.in_waiting or 1)

                if received:
                    if RECEIVER_KILL_BYTE in received:
                        print("\nKill byte received; stopping UART monitor.",
                              file=sys.stderr)
                        break
                    print(
                        received.decode("ascii", errors="replace"),
                        end="",
                        flush=True
                    )

        except KeyboardInterrupt:
            port.write(RECEIVER_KILL_BYTE)
            port.flush()

            print("\nKill command transmitted to CPU.")
            print("Waiting for acknowledgment...")

            deadline = time.monotonic() + 2.0

            while time.monotonic() < deadline:
                received = port.read(1)

                if received == RECEIVER_KILL_BYTE:
                    print("CPU acknowledged kill command.")
                    break
            else:
                print("ERROR: CPU did not acknowledge kill command.")


if __name__ == "__main__":
    raise SystemExit(main())
