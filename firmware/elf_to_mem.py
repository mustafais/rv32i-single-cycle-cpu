#!/usr/bin/env python3
"""Convert ELF .text and .data sections to fixed-size word memory files."""

import argparse
import subprocess
from pathlib import Path
from tempfile import TemporaryDirectory


def extract_section(elf: Path, section: str, output: Path) -> bytes:
    subprocess.run(
        [
            "riscv64-unknown-elf-objcopy",
            "-O", "binary",
            f"--only-section={section}",
            str(elf),
            str(output),
        ],
        check=True,
    )
    return output.read_bytes()


def write_mem(data: bytes, output: Path, depth: int, fill_word: int) -> None:
    if len(data) > depth * 4:
        raise ValueError(f"{output}: section exceeds {depth} words")

    data += bytes((-len(data)) % 4)
    words = [
        int.from_bytes(data[index:index + 4], byteorder="little")
        for index in range(0, len(data), 4)
    ]
    used_words = len(words)
    words.extend([fill_word] * (depth - len(words)))
    output.write_text("\n".join(f"{word:08X}" for word in words) + "\n")
    print(f"{output}: {used_words}/{depth} words used")


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("elf", type=Path)
    parser.add_argument("--imem-words", type=int, required=True)
    parser.add_argument("--dmem-words", type=int, required=True)
    parser.add_argument("--program-out", type=Path, default=Path("program.mem"))
    parser.add_argument("--data-out", type=Path, default=Path("memory.mem"))
    args = parser.parse_args()

    with TemporaryDirectory() as directory:
        directory = Path(directory)
        text = extract_section(args.elf, ".text", directory / "text.bin")
        data = extract_section(args.elf, ".data", directory / "data.bin")

    write_mem(text, args.program_out, args.imem_words, 0x00000013)
    write_mem(data, args.data_out, args.dmem_words, 0x00000000)


if __name__ == "__main__":
    main()
