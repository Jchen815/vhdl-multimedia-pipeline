#!/usr/bin/env python3
"""Convert assembly into one 25-bit binary instruction per line."""

import argparse
import re
from pathlib import Path

R4 = (
    "SIMALS", "SIMAHS", "SIMSLS", "SIMSHS",
    "SLMALS", "SLMAHS", "SLMSLS", "SLMSHS",
)
R3 = (
    "NOP", "ABSDB", "AU", "CNT1W", "AHS", "AND", "BCW", "MAXWS",
    "MINWS", "MLHU", "MLHCU", "OR", "CNTLZ", "ROTW", "SFWU", "SFHS",
)
UNARY = {"CNT1W", "BCW", "CNTLZ"}
COUNTS = {
    "LI": 3,
    **{op: 4 for op in R4},
    **{op: 3 for op in R3},
    **{op: 2 for op in UNARY},
    "NOP": 0,
}


def number(token, maximum):
    value = int(token, 16 if token.lower().startswith("0x") else 10)
    if not 0 <= value <= maximum:
        raise ValueError(f"{token}: expected a value from 0 to {maximum}")
    return value


def register(token):
    if not re.fullmatch(r"[rR][0-9]+", token):
        raise ValueError(f"{token}: expected a register from r0 to r31")
    return number(token[1:], 31)


def assemble_line(line):
    line = re.split(r"[;#]", line, maxsplit=1)[0].strip()
    if not line:
        return None
    tokens = line.replace(",", " ").split()
    op, args = tokens[0].upper(), tokens[1:]
    if op not in COUNTS:
        raise ValueError(f"unknown instruction: {op}")
    if len(args) != COUNTS[op]:
        raise ValueError(f"{op} requires {COUNTS[op]} operands")
    if op == "NOP":
        return 3 << 23

    rd = register(args[0])
    if op == "LI":
        lane = number(args[1], 7)
        immediate = number(args[2], 65535)
        return (lane << 21) | (immediate << 5) | rd

    rs1 = register(args[1])
    if op in R4:
        rs2, rs3 = register(args[2]), register(args[3])
        return ((2 << 23) | (R4.index(op) << 20) | (rs3 << 15)
                | (rs2 << 10) | (rs1 << 5) | rd)

    if op in UNARY:
        rs2 = 0
    elif op == "MLHCU":
        rs2 = number(args[2], 31)
    else:
        rs2 = register(args[2])
    return (3 << 23) | (R3.index(op) << 15) | (rs2 << 10) | (rs1 << 5) | rd


def assemble_text(source):
    words = []
    for line_number, line in enumerate(source.splitlines(), 1):
        try:
            word = assemble_line(line)
        except ValueError as error:
            raise ValueError(f"line {line_number}: {error}") from error
        if word is not None:
            words.append(word)
    if not 1 <= len(words) <= 64:
        raise ValueError("the program must contain between 1 and 64 instructions")
    return words


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("source", type=Path)
    parser.add_argument("-o", "--output", type=Path)
    args = parser.parse_args()
    output = args.output or args.source.with_suffix(".txt")
    if output.resolve() == args.source.resolve():
        parser.error("source and output must be different files")
    try:
        words = assemble_text(args.source.read_text(encoding="utf-8-sig"))
        output.write_text("".join(f"{word:025b}\n" for word in words), encoding="ascii")
    except (OSError, UnicodeError, ValueError) as error:
        parser.error(str(error))
    print(f"{len(words)} instructions written to {output}")


if __name__ == "__main__":
    main()
