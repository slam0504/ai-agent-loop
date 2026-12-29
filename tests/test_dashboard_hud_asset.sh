#!/usr/bin/env bash
# Automated verification test for assets/dashboard-hud.png and README.md consistency.
# Compatible with macOS built-in /bin/bash 3.2+.
#
# Known limitation:
# 僅驗證檔案存在、非空、PNG 格式有效性（CRC/IHDR/IDAT 解壓）與 README 路徑一致性；圖片視覺內容是否與現行 UI 語意一致無法以腳本驗證，列為剩餘揭露風險。

set -euo pipefail

export LC_ALL=C
export PYTHONDONTWRITEBYTECODE=1

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd -P)"
SCRIPT_PATH="${SCRIPT_DIR}/$(basename "${BASH_SOURCE[0]}")"

ASSET_PATH="${ASSET_PATH_OVERRIDE:-${REPO_ROOT}/assets/dashboard-hud.png}"
README_PATH="${README_PATH_OVERRIDE:-${REPO_ROOT}/README.md}"

SCRATCH_ROOT="${REPO_ROOT}/.scratch"
SCRATCH_LH="${SCRATCH_ROOT}/loop-hardening"
SELF_TEST_DIR=""

cleanup() {
  if [ -n "$SELF_TEST_DIR" ] && [ -d "$SELF_TEST_DIR" ]; then
    rm -rf "$SELF_TEST_DIR"
  fi
  rmdir "$SCRATCH_LH" 2>/dev/null || true
  rmdir "$SCRATCH_ROOT" 2>/dev/null || true
}
trap cleanup EXIT

display_rel_path() {
  local target_path="$1"
  case "$target_path" in
    "${REPO_ROOT}/"*)
      printf '%s' "${target_path#${REPO_ROOT}/}"
      ;;
    *)
      basename "$target_path"
      ;;
  esac
}

validate_target() {
  local asset_path="$1"
  local readme_path="$2"
  local asset_label
  local readme_label
  asset_label="$(display_rel_path "$asset_path")"
  readme_label="$(display_rel_path "$readme_path")"

  if [ -L "$asset_path" ]; then
    printf '[FAIL] asset must be a regular file, not a symlink: %s\n' "$asset_label" >&2
    return 1
  fi

  if [ ! -e "$asset_path" ] || [ ! -f "$asset_path" ]; then
    printf '[FAIL] asset file missing or not a regular file: %s\n' "$asset_label" >&2
    return 1
  fi

  if [ ! -s "$asset_path" ]; then
    printf '[FAIL] asset file is empty: %s\n' "$asset_label" >&2
    return 1
  fi

  if [ ! -e "$readme_path" ] || [ ! -f "$readme_path" ]; then
    printf '[FAIL] README file missing or not a regular file: %s\n' "$readme_label" >&2
    return 1
  fi

  python3 -B -c '
import os
import re
import stat
import struct
import sys
import zlib

asset_path = sys.argv[1]
readme_path = sys.argv[2]
asset_label = sys.argv[3]
readme_label = sys.argv[4]

if os.path.islink(asset_path):
    sys.stderr.write(f"[FAIL] symlink rejected by python check: {asset_label}\n")
    sys.exit(1)

st = os.lstat(asset_path)
if not stat.S_ISREG(st.st_mode) or st.st_size <= 0:
    sys.stderr.write(f"[FAIL] asset must be non-empty regular file: {asset_label}\n")
    sys.exit(1)

with open(asset_path, "rb") as f:
    data = f.read()

png_sig = b"\x89PNG\r\n\x1a\n"
if len(data) < 8 or data[:8] != png_sig:
    sys.stderr.write(f"[FAIL] invalid PNG 8-byte signature: {asset_label}\n")
    sys.exit(1)

COLOR_TYPE_SPEC = {
    0: (1, {1, 2, 4, 8, 16}),
    2: (3, {8, 16}),
    3: (1, {1, 2, 4, 8}),
    4: (2, {8, 16}),
    6: (4, {8, 16}),
}

CRITICAL_CHUNKS = {b"IHDR", b"PLTE", b"IDAT", b"IEND"}

SINGLE_ANCILLARY_CHUNKS = {
    b"cHRM",
    b"gAMA",
    b"iCCP",
    b"sBIT",
    b"sRGB",
    b"cICP",
    b"mDCV",
    b"cLLI",
    b"bKGD",
    b"hIST",
    b"pHYs",
    b"tIME",
    b"eXIf",
    b"acTL",
}

PRE_PLTE_CHUNKS = {
    b"cHRM",
    b"gAMA",
    b"iCCP",
    b"sBIT",
    b"sRGB",
    b"cICP",
    b"mDCV",
    b"cLLI",
}

SBIT_LENGTHS = {0: 1, 2: 3, 3: 3, 4: 2, 6: 4}
BKGD_LENGTHS = {0: 2, 2: 6, 3: 1, 4: 2, 6: 6}

def _valid_png_keyword(raw: bytes) -> bool:
    return (
        1 <= len(raw) <= 79
        and raw[0] != 0x20
        and raw[-1] != 0x20
        and b"  " not in raw
        and all((0x20 <= b <= 0x7E) or (0xA1 <= b <= 0xFF) for b in raw)
    )

def _check_zlib_strict(raw: bytes, chunk_name: str) -> bytes:
    try:
        decomp = zlib.decompressobj()
        decompressed = decomp.decompress(raw) + decomp.flush()
    except zlib.error as exc:
        sys.stderr.write(
            f"[FAIL] PNG {chunk_name} zlib decompression failed in {asset_label}: {exc}\n"
        )
        sys.exit(1)
    if not decomp.eof or decomp.unused_data != b"" or decomp.unconsumed_tail != b"":
        sys.stderr.write(
            f"[FAIL] PNG {chunk_name} zlib stream incomplete or has trailing bytes in {asset_label}\n"
        )
        sys.exit(1)
    return decompressed

def _validate_image_stream(raw_zlib: bytes, img_w: int, img_h: int, label_kind: str) -> None:
    decompressed = _check_zlib_strict(raw_zlib, label_kind)
    channels = COLOR_TYPE_SPEC[color_type][0]
    valid_filters = (0, 1, 2, 3, 4)

    if interlace == 0:
        row_stride = 1 + (img_w * channels * bit_depth + 7) // 8
        scanline_passes = [(0, img_w, img_h, row_stride)]
    else:
        adam7_passes = (
            (0, 8, 0, 8),
            (4, 8, 0, 8),
            (0, 4, 4, 8),
            (2, 4, 0, 4),
            (0, 2, 2, 4),
            (1, 2, 0, 2),
            (0, 1, 1, 2),
        )
        scanline_passes = []
        for pass_idx, (x0, dx, y0, dy) in enumerate(adam7_passes, start=1):
            pw = (img_w - x0 + dx - 1) // dx if img_w > x0 else 0
            ph = (img_h - y0 + dy - 1) // dy if img_h > y0 else 0
            if pw > 0 and ph > 0:
                pass_row_stride = 1 + (pw * channels * bit_depth + 7) // 8
                scanline_passes.append((pass_idx, pw, ph, pass_row_stride))

    expected_decompressed_len = sum(ph * stride for _, _, ph, stride in scanline_passes)
    if len(decompressed) != expected_decompressed_len:
        sys.stderr.write(
            f"[FAIL] PNG {label_kind} decompressed byte length mismatch (got {len(decompressed)}, expected {expected_decompressed_len}): {asset_label}\n"
        )
        sys.exit(1)

    offset = 0
    for pass_idx, pw, ph, stride in scanline_passes:
        row_bytes = stride - 1
        prev_row = bytearray(row_bytes) if color_type == 3 else None
        for row in range(ph):
            row_start = offset + row * stride
            filter_byte = decompressed[row_start]
            if filter_byte not in valid_filters:
                loc = f"row {row}" if pass_idx == 0 else f"pass {pass_idx} row {row}"
                sys.stderr.write(
                    f"[FAIL] invalid PNG {label_kind} scanline filter byte ({filter_byte}) at {loc}: {asset_label}\n"
                )
                sys.exit(1)
            if color_type == 3:
                raw = decompressed[row_start + 1 : row_start + stride]
                if filter_byte == 0:
                    recon = raw
                elif filter_byte == 1:
                    recon = bytearray(row_bytes)
                    a = 0
                    for i, x in enumerate(raw):
                        a = (x + a) & 0xFF
                        recon[i] = a
                elif filter_byte == 2:
                    recon = bytearray((x + b) & 0xFF for x, b in zip(raw, prev_row))
                elif filter_byte == 3:
                    recon = bytearray(row_bytes)
                    a = 0
                    for i, (x, b) in enumerate(zip(raw, prev_row)):
                        a = (x + ((a + b) >> 1)) & 0xFF
                        recon[i] = a
                else:
                    recon = bytearray(row_bytes)
                    a = 0
                    c = 0
                    for i, (x, b) in enumerate(zip(raw, prev_row)):
                        p = a + b - c
                        pa = p - a if p >= a else a - p
                        pb = p - b if p >= b else b - p
                        pc = p - c if p >= c else c - p
                        if pa <= pb and pa <= pc:
                            pr = a
                        elif pb <= pc:
                            pr = b
                        else:
                            pr = c
                        a = (x + pr) & 0xFF
                        recon[i] = a
                        c = b
                if bit_depth == 8:
                    if max(recon) >= plte_entries:
                        for col, pixel_idx in enumerate(recon):
                            if pixel_idx >= plte_entries:
                                loc = f"row {row} col {col}" if pass_idx == 0 else f"pass {pass_idx} row {row} col {col}"
                                sys.stderr.write(
                                    f"[FAIL] PNG {label_kind} palette index ({pixel_idx}) out of bounds (PLTE entries {plte_entries}) at {loc}: {asset_label}\n"
                                )
                                sys.exit(1)
                else:
                    mask = (1 << bit_depth) - 1
                    col = 0
                    for byte_val in recon:
                        shift = 8 - bit_depth
                        while shift >= 0 and col < pw:
                            pixel_idx = (byte_val >> shift) & mask
                            if pixel_idx >= plte_entries:
                                loc = f"row {row} col {col}" if pass_idx == 0 else f"pass {pass_idx} row {row} col {col}"
                                sys.stderr.write(
                                    f"[FAIL] PNG {label_kind} palette index ({pixel_idx}) out of bounds (PLTE entries {plte_entries}) at {loc}: {asset_label}\n"
                                )
                                sys.exit(1)
                            col += 1
                            shift -= bit_depth
                prev_row = recon
        offset += ph * stride

    if offset != len(decompressed):
        sys.stderr.write(
            f"[FAIL] PNG {label_kind} consumed length mismatch (consumed {offset}, got {len(decompressed)}): {asset_label}\n"
        )
        sys.exit(1)

pos = 8
chunks = []
ihdr = None
idat_parts = []
total_idat_bytes = 0
has_plte = False
plte_entries = 0
has_trns = False
seen_ancillary = set()
seen_splt_keywords = set()
seen_idat = False
idat_ended = False
seen_iend = False
has_actl = False
actl_num_frames = 0
expected_apng_seq = 0
fctl_count = 0
pre_idat_fctl = False
active_fctl = None
active_fdat_parts = []
active_fdat_bytes = 0
active_fdat_started = False
fdat_frames = []
while pos < len(data):
    if pos + 12 > len(data):
        sys.stderr.write(f"[FAIL] truncated PNG chunk header in {asset_label}\n")
        sys.exit(1)
    length, ctype = struct.unpack(">I4s", data[pos : pos + 8])
    if length > 0x7FFFFFFF:
        sys.stderr.write(
            f"[FAIL] PNG chunk length exceeds 31-bit maximum ({length}): {asset_label}\n"
        )
        sys.exit(1)
    chunk_data_start = pos + 8
    chunk_data_end = chunk_data_start + length
    chunk_end = chunk_data_end + 4
    if chunk_end > len(data):
        sys.stderr.write(f"[FAIL] truncated PNG chunk in {asset_label}\n")
        sys.exit(1)
    chunk_data = data[chunk_data_start:chunk_data_end]
    expected_crc = struct.unpack(">I", data[chunk_data_end:chunk_end])[0]
    actual_crc = zlib.crc32(ctype + chunk_data) & 0xFFFFFFFF
    if actual_crc != expected_crc:
        sys.stderr.write(f"[FAIL] PNG chunk CRC-32 mismatch in {asset_label}\n")
        sys.exit(1)

    if not all((65 <= b <= 90) or (97 <= b <= 122) for b in ctype):
        sys.stderr.write(
            f"[FAIL] PNG chunk type must contain only ASCII letters ({ctype!r}): {asset_label}\n"
        )
        sys.exit(1)
    if not (65 <= ctype[2] <= 90):
        ctype_name = ctype.decode("ascii")
        sys.stderr.write(
            f"[FAIL] PNG chunk reserved bit (byte 3) must be uppercase ({ctype_name}): {asset_label}\n"
        )
        sys.exit(1)
    ctype_name = ctype.decode("ascii")
    if (ctype[0] & 0x20) == 0 and ctype not in CRITICAL_CHUNKS:
        sys.stderr.write(
            f"[FAIL] unrecognized critical PNG chunk ({ctype_name}): {asset_label}\n"
        )
        sys.exit(1)
    if seen_iend:
        sys.stderr.write(
            f"[FAIL] PNG chunk ({ctype_name}) found after IEND in {asset_label}\n"
        )
        sys.exit(1)

    if not chunks:
        if ctype != b"IHDR" or length != 13:
            sys.stderr.write(f"[FAIL] first PNG chunk must be 13-byte IHDR: {asset_label}\n")
            sys.exit(1)
        width, height, bit_depth, color_type, compression, filter_method, interlace = struct.unpack(
            ">IIBBBBB", chunk_data
        )
        if width <= 0 or height <= 0 or width > 0x7FFFFFFF or height > 0x7FFFFFFF:
            sys.stderr.write(
                f"[FAIL] PNG IHDR dimensions must be in 1..2147483647: {asset_label}\n"
            )
            sys.exit(1)
        if color_type not in COLOR_TYPE_SPEC or bit_depth not in COLOR_TYPE_SPEC[color_type][1]:
            sys.stderr.write(
                f"[FAIL] invalid PNG IHDR color_type/bit_depth ({color_type}/{bit_depth}): {asset_label}\n"
            )
            sys.exit(1)
        if compression != 0 or filter_method != 0 or interlace not in (0, 1):
            sys.stderr.write(
                f"[FAIL] invalid PNG IHDR compression/filter/interlace ({compression}/{filter_method}/{interlace}): {asset_label}\n"
            )
            sys.exit(1)
        ihdr = (width, height, bit_depth, color_type, interlace)
    else:
        if ctype == b"IHDR":
            sys.stderr.write(f"[FAIL] duplicate PNG IHDR chunk in {asset_label}\n")
            sys.exit(1)

    if ctype in SINGLE_ANCILLARY_CHUNKS:
        if ctype in seen_ancillary:
            sys.stderr.write(f"[FAIL] duplicate PNG {ctype_name} chunk in {asset_label}\n")
            sys.exit(1)
        seen_ancillary.add(ctype)

    if ctype in PRE_PLTE_CHUNKS and (has_plte or seen_idat):
        sys.stderr.write(
            f"[FAIL] PNG {ctype_name} chunk must appear before PLTE and IDAT in {asset_label}\n"
        )
        sys.exit(1)

    if ctype == b"PLTE":
        if color_type in (0, 4):
            sys.stderr.write(
                f"[FAIL] PNG PLTE chunk is forbidden for grayscale color_type ({color_type}): {asset_label}\n"
            )
            sys.exit(1)
        if has_plte:
            sys.stderr.write(f"[FAIL] duplicate PNG PLTE chunk in {asset_label}\n")
            sys.exit(1)
        if has_trns:
            sys.stderr.write(f"[FAIL] PNG PLTE chunk must appear before tRNS in {asset_label}\n")
            sys.exit(1)
        if b"bKGD" in seen_ancillary:
            sys.stderr.write(f"[FAIL] PNG PLTE chunk must appear before bKGD in {asset_label}\n")
            sys.exit(1)
        if seen_idat:
            sys.stderr.write(f"[FAIL] PNG PLTE chunk must appear before IDAT in {asset_label}\n")
            sys.exit(1)
        if length == 0 or length % 3 != 0:
            sys.stderr.write(
                f"[FAIL] invalid PNG PLTE chunk byte length ({length}): {asset_label}\n"
            )
            sys.exit(1)
        plte_entries = length // 3
        max_entries = (1 << bit_depth) if color_type == 3 else 256
        if not (1 <= plte_entries <= max_entries):
            sys.stderr.write(
                f"[FAIL] invalid PNG PLTE entry count ({plte_entries}, max {max_entries}): {asset_label}\n"
            )
            sys.exit(1)
        has_plte = True
    elif ctype == b"cHRM":
        if length != 32:
            sys.stderr.write(
                f"[FAIL] invalid PNG cHRM byte length ({length}, expected 32): {asset_label}\n"
            )
            sys.exit(1)
    elif ctype == b"gAMA":
        if length != 4:
            sys.stderr.write(
                f"[FAIL] invalid PNG gAMA byte length ({length}, expected 4): {asset_label}\n"
            )
            sys.exit(1)
    elif ctype == b"iCCP":
        if b"sRGB" in seen_ancillary:
            sys.stderr.write(
                f"[FAIL] PNG iCCP and sRGB chunks must not coexist in {asset_label}\n"
            )
            sys.exit(1)
        sep = chunk_data.find(b"\x00")
        if sep == -1 or not _valid_png_keyword(chunk_data[:sep]):
            sys.stderr.write(f"[FAIL] invalid PNG iCCP profile name in {asset_label}\n")
            sys.exit(1)
        if sep + 1 >= length or chunk_data[sep + 1] != 0:
            sys.stderr.write(
                f"[FAIL] invalid PNG iCCP compression method in {asset_label}\n"
            )
            sys.exit(1)
        icc_profile = _check_zlib_strict(chunk_data[sep + 2 :], "iCCP")
        if not icc_profile:
            sys.stderr.write(
                f"[FAIL] PNG iCCP decompressed profile must not be empty in {asset_label}\n"
            )
            sys.exit(1)
    elif ctype == b"sBIT":
        expected_len = SBIT_LENGTHS[color_type]
        if length != expected_len:
            sys.stderr.write(
                f"[FAIL] invalid PNG sBIT byte length ({length}, expected {expected_len}): {asset_label}\n"
            )
            sys.exit(1)
        max_sbit = 8 if color_type == 3 else bit_depth
        if any(b < 1 or b > max_sbit for b in chunk_data):
            sys.stderr.write(
                f"[FAIL] invalid PNG sBIT value (must be 1..{max_sbit}) in {asset_label}\n"
            )
            sys.exit(1)
    elif ctype == b"sRGB":
        if b"iCCP" in seen_ancillary:
            sys.stderr.write(
                f"[FAIL] PNG sRGB and iCCP chunks must not coexist in {asset_label}\n"
            )
            sys.exit(1)
        if length != 1 or chunk_data[0] not in (0, 1, 2, 3):
            sys.stderr.write(
                f"[FAIL] invalid PNG sRGB chunk payload (expected 1 byte in 0..3): {asset_label}\n"
            )
            sys.exit(1)
    elif ctype == b"cICP":
        if length != 4 or chunk_data[2] != 0 or chunk_data[3] not in (0, 1):
            sys.stderr.write(
                f"[FAIL] invalid PNG cICP chunk payload (expected 4 bytes, matrix coefficients 0, full-range flag 0 or 1): {asset_label}\n"
            )
            sys.exit(1)
    elif ctype == b"mDCV":
        if length != 24:
            sys.stderr.write(
                f"[FAIL] invalid PNG mDCV byte length ({length}, expected 24): {asset_label}\n"
            )
            sys.exit(1)
    elif ctype == b"cLLI":
        if length != 8:
            sys.stderr.write(
                f"[FAIL] invalid PNG cLLI byte length ({length}, expected 8): {asset_label}\n"
            )
            sys.exit(1)
    elif ctype == b"bKGD":
        if seen_idat:
            sys.stderr.write(f"[FAIL] PNG bKGD chunk must appear before IDAT in {asset_label}\n")
            sys.exit(1)
        if color_type == 3 and not has_plte:
            sys.stderr.write(
                f"[FAIL] PNG bKGD chunk must appear after PLTE for indexed color: {asset_label}\n"
            )
            sys.exit(1)
        expected_len = BKGD_LENGTHS[color_type]
        if length != expected_len:
            sys.stderr.write(
                f"[FAIL] invalid PNG bKGD byte length ({length}, expected {expected_len}): {asset_label}\n"
            )
            sys.exit(1)
        if color_type == 3:
            if chunk_data[0] >= plte_entries:
                sys.stderr.write(
                    f"[FAIL] PNG bKGD palette index ({chunk_data[0]}) out of bounds (PLTE entries {plte_entries}): {asset_label}\n"
                )
                sys.exit(1)
        else:
            max_sample = (1 << bit_depth) - 1
            samples = struct.unpack(f">{length // 2}H", chunk_data)
            if any(sample > max_sample for sample in samples):
                sys.stderr.write(
                    f"[FAIL] PNG bKGD sample value exceeds max ({max_sample}): {asset_label}\n"
                )
                sys.exit(1)
    elif ctype == b"hIST":
        if not has_plte or seen_idat:
            sys.stderr.write(
                f"[FAIL] PNG hIST chunk must appear after PLTE and before IDAT in {asset_label}\n"
            )
            sys.exit(1)
        if length != 2 * plte_entries:
            sys.stderr.write(
                f"[FAIL] invalid PNG hIST byte length ({length}, expected {2 * plte_entries}): {asset_label}\n"
            )
            sys.exit(1)
    elif ctype == b"pHYs":
        if seen_idat:
            sys.stderr.write(f"[FAIL] PNG pHYs chunk must appear before IDAT in {asset_label}\n")
            sys.exit(1)
        if length != 9 or chunk_data[8] not in (0, 1):
            sys.stderr.write(
                f"[FAIL] invalid PNG pHYs chunk payload (expected 9 bytes, unit specifier 0 or 1): {asset_label}\n"
            )
            sys.exit(1)
    elif ctype == b"sPLT":
        if seen_idat:
            sys.stderr.write(f"[FAIL] PNG sPLT chunk must appear before IDAT in {asset_label}\n")
            sys.exit(1)
        sep = chunk_data.find(b"\x00")
        if sep == -1 or not _valid_png_keyword(chunk_data[:sep]):
            sys.stderr.write(f"[FAIL] invalid PNG sPLT palette name in {asset_label}\n")
            sys.exit(1)
        splt_name = chunk_data[:sep]
        if splt_name in seen_splt_keywords:
            sys.stderr.write(f"[FAIL] duplicate PNG sPLT palette name in {asset_label}\n")
            sys.exit(1)
        seen_splt_keywords.add(splt_name)
        if sep + 1 >= length or chunk_data[sep + 1] not in (8, 16):
            sys.stderr.write(f"[FAIL] invalid PNG sPLT sample depth in {asset_label}\n")
            sys.exit(1)
        entry_size = 6 if chunk_data[sep + 1] == 8 else 10
        if (length - (sep + 2)) % entry_size != 0:
            sys.stderr.write(
                f"[FAIL] invalid PNG sPLT entry payload length in {asset_label}\n"
            )
            sys.exit(1)
    elif ctype == b"tIME":
        if length != 7:
            sys.stderr.write(
                f"[FAIL] invalid PNG tIME byte length ({length}, expected 7): {asset_label}\n"
            )
            sys.exit(1)
        _year, month, day, hour, minute, second = struct.unpack(">HBBBBB", chunk_data)
        if not (
            1 <= month <= 12
            and 1 <= day <= 31
            and 0 <= hour <= 23
            and 0 <= minute <= 59
            and 0 <= second <= 60
        ):
            sys.stderr.write(
                f"[FAIL] invalid PNG tIME field values ({month}/{day} {hour}:{minute}:{second}): {asset_label}\n"
            )
            sys.exit(1)
    elif ctype == b"eXIf":
        if seen_idat:
            sys.stderr.write(f"[FAIL] PNG eXIf chunk must appear before IDAT in {asset_label}\n")
            sys.exit(1)
        if length < 8 or chunk_data[:4] not in (b"II\x2a\x00", b"MM\x00\x2a"):
            sys.stderr.write(
                f"[FAIL] invalid PNG eXIf TIFF header or length in {asset_label}\n"
            )
            sys.exit(1)
    elif ctype == b"tEXt":
        sep = chunk_data.find(b"\x00")
        if sep == -1 or not _valid_png_keyword(chunk_data[:sep]):
            sys.stderr.write(f"[FAIL] invalid PNG tEXt keyword in {asset_label}\n")
            sys.exit(1)
        if b"\x00" in chunk_data[sep + 1 :]:
            sys.stderr.write(
                f"[FAIL] PNG tEXt text field must not contain NUL bytes in {asset_label}\n"
            )
            sys.exit(1)
    elif ctype == b"zTXt":
        sep = chunk_data.find(b"\x00")
        if sep == -1 or not _valid_png_keyword(chunk_data[:sep]):
            sys.stderr.write(f"[FAIL] invalid PNG zTXt keyword in {asset_label}\n")
            sys.exit(1)
        if sep + 1 >= length or chunk_data[sep + 1] != 0:
            sys.stderr.write(
                f"[FAIL] invalid PNG zTXt compression method in {asset_label}\n"
            )
            sys.exit(1)
        _check_zlib_strict(chunk_data[sep + 2 :], "zTXt")
    elif ctype == b"iTXt":
        sep1 = chunk_data.find(b"\x00")
        if sep1 == -1 or not _valid_png_keyword(chunk_data[:sep1]):
            sys.stderr.write(f"[FAIL] invalid PNG iTXt keyword in {asset_label}\n")
            sys.exit(1)
        if sep1 + 2 >= length:
            sys.stderr.write(f"[FAIL] truncated PNG iTXt header in {asset_label}\n")
            sys.exit(1)
        comp_flag = chunk_data[sep1 + 1]
        comp_method = chunk_data[sep1 + 2]
        if comp_flag not in (0, 1) or comp_method != 0:
            sys.stderr.write(
                f"[FAIL] invalid PNG iTXt compression flag/method ({comp_flag}/{comp_method}): {asset_label}\n"
            )
            sys.exit(1)
        sep2 = chunk_data.find(b"\x00", sep1 + 3)
        if sep2 == -1:
            sys.stderr.write(f"[FAIL] PNG iTXt missing language tag terminator in {asset_label}\n")
            sys.exit(1)
        sep3 = chunk_data.find(b"\x00", sep2 + 1)
        if sep3 == -1:
            sys.stderr.write(
                f"[FAIL] PNG iTXt missing translated keyword terminator in {asset_label}\n"
            )
            sys.exit(1)
        try:
            chunk_data[sep2 + 1 : sep3].decode("utf-8")
        except UnicodeDecodeError as exc:
            sys.stderr.write(
                f"[FAIL] invalid PNG iTXt translated keyword UTF-8 in {asset_label}: {exc}\n"
            )
            sys.exit(1)
        text_raw = chunk_data[sep3 + 1 :]
        text_bytes = _check_zlib_strict(text_raw, "iTXt") if comp_flag == 1 else text_raw
        try:
            text_bytes.decode("utf-8")
        except UnicodeDecodeError as exc:
            sys.stderr.write(
                f"[FAIL] invalid PNG iTXt text UTF-8 in {asset_label}: {exc}\n"
            )
            sys.exit(1)
    elif ctype == b"tRNS":
        if has_trns:
            sys.stderr.write(f"[FAIL] duplicate PNG tRNS chunk in {asset_label}\n")
            sys.exit(1)
        if seen_idat:
            sys.stderr.write(f"[FAIL] PNG tRNS chunk must appear before IDAT in {asset_label}\n")
            sys.exit(1)
        if color_type in (4, 6):
            sys.stderr.write(
                f"[FAIL] PNG tRNS chunk is forbidden for color_type with alpha ({color_type}): {asset_label}\n"
            )
            sys.exit(1)
        if color_type == 0:
            if length != 2:
                sys.stderr.write(
                    f"[FAIL] invalid PNG tRNS byte length for grayscale ({length}, expected 2): {asset_label}\n"
                )
                sys.exit(1)
            max_sample = (1 << bit_depth) - 1
            gray_sample = struct.unpack(">H", chunk_data)[0]
            if gray_sample > max_sample:
                sys.stderr.write(
                    f"[FAIL] PNG tRNS grayscale sample value ({gray_sample}) exceeds max ({max_sample}): {asset_label}\n"
                )
                sys.exit(1)
        if color_type == 2:
            if length != 6:
                sys.stderr.write(
                    f"[FAIL] invalid PNG tRNS byte length for truecolor ({length}, expected 6): {asset_label}\n"
                )
                sys.exit(1)
            max_sample = (1 << bit_depth) - 1
            rgb_samples = struct.unpack(">3H", chunk_data)
            if any(sample > max_sample for sample in rgb_samples):
                sys.stderr.write(
                    f"[FAIL] PNG tRNS truecolor sample value exceeds max ({max_sample}): {asset_label}\n"
                )
                sys.exit(1)
        if color_type == 3:
            if not has_plte:
                sys.stderr.write(
                    f"[FAIL] PNG tRNS chunk must appear after PLTE for indexed color: {asset_label}\n"
                )
                sys.exit(1)
            if length > plte_entries:
                sys.stderr.write(
                    f"[FAIL] invalid PNG tRNS entry count ({length}, max {plte_entries}): {asset_label}\n"
                )
                sys.exit(1)
        has_trns = True
    elif ctype == b"acTL":
        if seen_idat:
            sys.stderr.write(
                f"[FAIL] PNG acTL chunk must appear before IDAT in {asset_label}\n"
            )
            sys.exit(1)
        if length != 8:
            sys.stderr.write(
                f"[FAIL] invalid PNG acTL byte length ({length}, expected 8): {asset_label}\n"
            )
            sys.exit(1)
        num_frames, _num_plays = struct.unpack(">II", chunk_data)
        if num_frames < 1:
            sys.stderr.write(
                f"[FAIL] invalid PNG acTL num_frames ({num_frames}, must be >= 1): {asset_label}\n"
            )
            sys.exit(1)
        has_actl = True
        actl_num_frames = num_frames
    elif ctype == b"fcTL":
        if not has_actl:
            sys.stderr.write(
                f"[FAIL] PNG fcTL chunk requires preceding acTL in {asset_label}\n"
            )
            sys.exit(1)
        if length != 26:
            sys.stderr.write(
                f"[FAIL] invalid PNG fcTL byte length ({length}, expected 26): {asset_label}\n"
            )
            sys.exit(1)
        seq_num, fw, fh, x_off, y_off, _delay_num, _delay_den, dispose_op, blend_op = struct.unpack(
            ">IIIIIHHBB", chunk_data
        )
        if seq_num != expected_apng_seq:
            sys.stderr.write(
                f"[FAIL] invalid PNG APNG fcTL sequence number ({seq_num}, expected {expected_apng_seq}): {asset_label}\n"
            )
            sys.exit(1)
        expected_apng_seq += 1
        if fw == 0 or fh == 0 or x_off + fw > width or y_off + fh > height:
            sys.stderr.write(
                f"[FAIL] invalid PNG fcTL frame bounds ({fw}x{fh}+{x_off}+{y_off} for {width}x{height}): {asset_label}\n"
            )
            sys.exit(1)
        if dispose_op not in (0, 1, 2) or blend_op not in (0, 1):
            sys.stderr.write(
                f"[FAIL] invalid PNG fcTL dispose_op/blend_op ({dispose_op}/{blend_op}): {asset_label}\n"
            )
            sys.exit(1)
        if not seen_idat:
            if pre_idat_fctl:
                sys.stderr.write(
                    f"[FAIL] multiple PNG fcTL chunks before IDAT in {asset_label}\n"
                )
                sys.exit(1)
            if fw != width or fh != height or x_off != 0 or y_off != 0:
                sys.stderr.write(
                    f"[FAIL] default-image PNG fcTL must match IHDR dimensions at (0,0): {asset_label}\n"
                )
                sys.exit(1)
            pre_idat_fctl = True
        else:
            if active_fctl is not None:
                if not active_fdat_started or active_fdat_bytes <= 0:
                    sys.stderr.write(
                        f"[FAIL] PNG APNG fcTL frame {active_fctl[2]} missing non-empty fdAT data in {asset_label}\n"
                    )
                    sys.exit(1)
                fdat_frames.append(
                    (active_fctl[0], active_fctl[1], active_fctl[2], b"".join(active_fdat_parts))
                )
            active_fctl = (fw, fh, fctl_count)
            active_fdat_parts = []
            active_fdat_bytes = 0
            active_fdat_started = False
        fctl_count += 1
    elif ctype == b"fdAT":
        if not has_actl or not seen_idat or active_fctl is None:
            sys.stderr.write(
                f"[FAIL] PNG fdAT chunk must appear after acTL, IDAT, and a post-IDAT fcTL in {asset_label}\n"
            )
            sys.exit(1)
        if length < 4:
            sys.stderr.write(
                f"[FAIL] invalid PNG fdAT byte length ({length}, must be >= 4): {asset_label}\n"
            )
            sys.exit(1)
        seq_num = struct.unpack(">I", chunk_data[:4])[0]
        if seq_num != expected_apng_seq:
            sys.stderr.write(
                f"[FAIL] invalid PNG APNG fdAT sequence number ({seq_num}, expected {expected_apng_seq}): {asset_label}\n"
            )
            sys.exit(1)
        expected_apng_seq += 1
        active_fdat_started = True
        active_fdat_parts.append(chunk_data[4:])
        active_fdat_bytes += length - 4
    elif ctype == b"IDAT":
        if idat_ended:
            sys.stderr.write(f"[FAIL] non-consecutive PNG IDAT chunks in {asset_label}\n")
            sys.exit(1)
        seen_idat = True
        idat_parts.append(chunk_data)
        total_idat_bytes += length
    elif ctype == b"IEND":
        if length != 0 or chunk_end != len(data):
            sys.stderr.write(
                f"[FAIL] PNG IEND must have length 0 at end of file without trailing bytes: {asset_label}\n"
            )
            sys.exit(1)
        seen_iend = True

    if seen_idat and ctype != b"IDAT":
        idat_ended = True

    chunks.append((ctype, length))
    pos = chunk_end

if pos != len(data) or ihdr is None or not chunks or chunks[-1] != (b"IEND", 0):
    sys.stderr.write(f"[FAIL] PNG must end with valid IEND chunk without trailing bytes: {asset_label}\n")
    sys.exit(1)

width, height, bit_depth, color_type, interlace = ihdr
if color_type == 3 and not has_plte:
    sys.stderr.write(f"[FAIL] indexed-color PNG missing PLTE chunk: {asset_label}\n")
    sys.exit(1)
if b"mDCV" in seen_ancillary and b"cICP" not in seen_ancillary:
    sys.stderr.write(f"[FAIL] PNG mDCV chunk requires cICP chunk in {asset_label}\n")
    sys.exit(1)

if total_idat_bytes <= 0:
    sys.stderr.write(f"[FAIL] PNG missing non-empty IDAT chunk: {asset_label}\n")
    sys.exit(1)

_validate_image_stream(b"".join(idat_parts), width, height, "IDAT")

if has_actl:
    if active_fctl is not None:
        if not active_fdat_started or active_fdat_bytes <= 0:
            sys.stderr.write(
                f"[FAIL] PNG APNG fcTL frame {active_fctl[2]} missing non-empty fdAT data in {asset_label}\n"
            )
            sys.exit(1)
        fdat_frames.append(
            (active_fctl[0], active_fctl[1], active_fctl[2], b"".join(active_fdat_parts))
        )
        active_fctl = None
    if fctl_count != actl_num_frames:
        sys.stderr.write(
            f"[FAIL] PNG APNG fcTL count ({fctl_count}) does not match acTL num_frames ({actl_num_frames}): {asset_label}\n"
        )
        sys.exit(1)
    for fw, fh, frame_idx, raw_fdat in fdat_frames:
        _validate_image_stream(raw_fdat, fw, fh, f"fdAT frame {frame_idx}")

readme_dir = os.path.dirname(os.path.abspath(readme_path))
abs_asset = os.path.abspath(asset_path)
expected_rel = os.path.relpath(abs_asset, start=readme_dir).replace(os.sep, "/")

with open(readme_path, "r", encoding="utf-8") as f:
    readme_text = f.read()

img_pattern = re.compile(r"!\[[^\]]*\]\(([^)]+)\)")
matched_valid_ref = False
for raw_ref in img_pattern.findall(readme_text):
    candidate = raw_ref.strip()
    if candidate.startswith("<") and ">" in candidate:
        candidate = candidate[1:candidate.index(">")].strip()
    else:
        candidate = candidate.split()[0] if candidate else ""
    if not candidate or candidate.startswith("/") or "://" in candidate:
        continue
    resolved = os.path.normpath(os.path.join(readme_dir, candidate))
    if (
        candidate == expected_rel
        and resolved == os.path.normpath(abs_asset)
        and os.path.realpath(resolved) == os.path.realpath(abs_asset)
    ):
        matched_valid_ref = True
        break

if not matched_valid_ref:
    sys.stderr.write(
        f"[FAIL] {readme_label} missing Markdown image reference matching {expected_rel}\n"
    )
    sys.exit(1)

print(
    f"[PASS] {asset_label} valid PNG ({width}x{height}, {len(data)} bytes) "
    f"and {readme_label} references {expected_rel}"
)
' "$asset_path" "$readme_path" "$asset_label" "$readme_label"
}

run_expect_pass() {
  local case_label="$1"
  local test_asset="$2"
  local test_readme="$3"
  local out_file="$4"

  if ! ASSET_PATH_OVERRIDE="$test_asset" README_PATH_OVERRIDE="$test_readme" /bin/bash "$SCRIPT_PATH" >"$out_file" 2>&1; then
    printf '[FAIL] positive self-test unexpectedly failed: %s\n' "$case_label" >&2
    cat "$out_file" >&2
    return 1
  fi
  if ! grep -Fq -- "[PASS]" "$out_file"; then
    printf '[FAIL] positive self-test passed without [PASS] diagnostic: %s\n' "$case_label" >&2
    return 1
  fi
  if grep -Fq -- "/Users/" "$out_file" || grep -Fq -- "/home/" "$out_file"; then
    printf '[FAIL] positive self-test leaked host absolute path: %s\n' "$case_label" >&2
    return 1
  fi
  printf '[PASS] positive self-test passed as expected: %s\n' "$case_label"
  return 0
}

run_expect_fail() {
  local case_label="$1"
  local test_asset="$2"
  local test_readme="$3"
  local out_file="$4"
  local expected_substr="${5:-}"

  if ASSET_PATH_OVERRIDE="$test_asset" README_PATH_OVERRIDE="$test_readme" /bin/bash "$SCRIPT_PATH" >"$out_file" 2>&1; then
    printf '[FAIL] negative self-test unexpectedly passed: %s\n' "$case_label" >&2
    return 1
  fi
  if ! grep -Fq -- "[FAIL]" "$out_file"; then
    printf '[FAIL] negative self-test failed without [FAIL] diagnostic: %s\n' "$case_label" >&2
    return 1
  fi
  if [ -n "$expected_substr" ] && ! grep -Fq -- "$expected_substr" "$out_file"; then
    printf '[FAIL] negative self-test failed with unexpected diagnostic (expected %s): %s\n' "$expected_substr" "$case_label" >&2
    cat "$out_file" >&2
    return 1
  fi
  if grep -Fq -- "/Users/" "$out_file" || grep -Fq -- "/home/" "$out_file"; then
    printf '[FAIL] negative self-test leaked host absolute path: %s\n' "$case_label" >&2
    return 1
  fi
  printf '[PASS] negative self-test rejected as expected: %s\n' "$case_label"
  return 0
}

run_negative_self_tests() {
  mkdir -p "$SCRATCH_LH"
  SELF_TEST_DIR="${SCRATCH_LH}/m11_asset_$$"
  mkdir -p "$SELF_TEST_DIR"

  local valid_png="${REPO_ROOT}/assets/dashboard-hud.png"
  local case_dir=""
  local out_file="${SELF_TEST_DIR}/case_output.log"

  # 1. Missing asset file -> fail
  case_dir="${SELF_TEST_DIR}/case_missing"
  mkdir -p "${case_dir}/assets"
  printf '![HUD](assets/dashboard-hud.png)\n' > "${case_dir}/README.md"
  run_expect_fail "missing asset file" "${case_dir}/assets/dashboard-hud.png" "${case_dir}/README.md" "$out_file"

  # 2a. Non-PNG header -> fail
  case_dir="${SELF_TEST_DIR}/case_bad_header"
  mkdir -p "${case_dir}/assets"
  printf 'NOT_A_REAL_PNG_PAYLOAD\n' > "${case_dir}/assets/dashboard-hud.png"
  printf '![HUD](assets/dashboard-hud.png)\n' > "${case_dir}/README.md"
  run_expect_fail "non-PNG header file" "${case_dir}/assets/dashboard-hud.png" "${case_dir}/README.md" "$out_file"

  # 2b. Corrupted PNG missing IEND -> fail
  case_dir="${SELF_TEST_DIR}/case_corrupt_png"
  mkdir -p "${case_dir}/assets"
  python3 -B -c '
import struct, sys, zlib
ihdr_data = struct.pack(">IIBBBBB", 64, 64, 8, 6, 0, 0, 0)
ihdr_crc = struct.pack(">I", zlib.crc32(b"IHDR" + ihdr_data) & 0xffffffff)
with open(sys.argv[1], "wb") as f:
    f.write(b"\x89PNG\r\n\x1a\n")
    f.write(struct.pack(">I4s", 13, b"IHDR") + ihdr_data + ihdr_crc)
' "${case_dir}/assets/dashboard-hud.png"
  printf '![HUD](assets/dashboard-hud.png)\n' > "${case_dir}/README.md"
  run_expect_fail "corrupted PNG without IEND" "${case_dir}/assets/dashboard-hud.png" "${case_dir}/README.md" "$out_file"

  # 2c. 45-byte PNG missing IDAT (signature + valid IHDR + valid IEND) -> fail
  case_dir="${SELF_TEST_DIR}/case_missing_idat"
  mkdir -p "${case_dir}/assets"
  python3 -B -c '
import struct, sys, zlib
def make_chunk(ctype, cdata):
    crc = zlib.crc32(ctype + cdata) & 0xffffffff
    return struct.pack(">I4s", len(cdata), ctype) + cdata + struct.pack(">I", crc)
ihdr_data = struct.pack(">IIBBBBB", 1, 1, 8, 2, 0, 0, 0)
payload = b"\x89PNG\r\n\x1a\n" + make_chunk(b"IHDR", ihdr_data) + make_chunk(b"IEND", b"")
assert len(payload) == 45
with open(sys.argv[1], "wb") as f:
    f.write(payload)
' "${case_dir}/assets/dashboard-hud.png"
  printf '![HUD](assets/dashboard-hud.png)\n' > "${case_dir}/README.md"
  run_expect_fail "45-byte PNG missing IDAT" "${case_dir}/assets/dashboard-hud.png" "${case_dir}/README.md" "$out_file"

  # 2d. PNG with corrupted CRC-32 -> fail
  case_dir="${SELF_TEST_DIR}/case_bad_crc"
  mkdir -p "${case_dir}/assets"
  python3 -B -c '
import struct, sys, zlib
def make_chunk(ctype, cdata, xor_crc=0):
    crc = (zlib.crc32(ctype + cdata) & 0xffffffff) ^ xor_crc
    return struct.pack(">I4s", len(cdata), ctype) + cdata + struct.pack(">I", crc)
ihdr_data = struct.pack(">IIBBBBB", 1, 1, 8, 2, 0, 0, 0)
idat_data = zlib.compress(b"\x00\x00\x00\x00")
payload = (
    b"\x89PNG\r\n\x1a\n"
    + make_chunk(b"IHDR", ihdr_data)
    + make_chunk(b"IDAT", idat_data, xor_crc=1)
    + make_chunk(b"IEND", b"")
)
with open(sys.argv[1], "wb") as f:
    f.write(payload)
' "${case_dir}/assets/dashboard-hud.png"
  printf '![HUD](assets/dashboard-hud.png)\n' > "${case_dir}/README.md"
  run_expect_fail "PNG with corrupted CRC-32" "${case_dir}/assets/dashboard-hud.png" "${case_dir}/README.md" "$out_file"

  # 2e. PNG with corrupted IDAT zlib stream -> fail
  case_dir="${SELF_TEST_DIR}/case_bad_zlib"
  mkdir -p "${case_dir}/assets"
  python3 -B -c '
import struct, sys, zlib
def make_chunk(ctype, cdata):
    crc = zlib.crc32(ctype + cdata) & 0xffffffff
    return struct.pack(">I4s", len(cdata), ctype) + cdata + struct.pack(">I", crc)
ihdr_data = struct.pack(">IIBBBBB", 1, 1, 8, 2, 0, 0, 0)
payload = (
    b"\x89PNG\r\n\x1a\n"
    + make_chunk(b"IHDR", ihdr_data)
    + make_chunk(b"IDAT", b"CORRUPTED_ZLIB_PAYLOAD")
    + make_chunk(b"IEND", b"")
)
with open(sys.argv[1], "wb") as f:
    f.write(payload)
' "${case_dir}/assets/dashboard-hud.png"
  printf '![HUD](assets/dashboard-hud.png)\n' > "${case_dir}/README.md"
  run_expect_fail "PNG with corrupted IDAT zlib stream" "${case_dir}/assets/dashboard-hud.png" "${case_dir}/README.md" "$out_file"

  # 2f. 1x1 non-interlaced RGB PNG with illegal scanline filter byte (5) -> fail
  case_dir="${SELF_TEST_DIR}/case_invalid_filter"
  mkdir -p "${case_dir}/assets"
  python3 -B -c '
import struct, sys, zlib
def make_chunk(ctype, cdata):
    crc = zlib.crc32(ctype + cdata) & 0xffffffff
    return struct.pack(">I4s", len(cdata), ctype) + cdata + struct.pack(">I", crc)
ihdr_data = struct.pack(">IIBBBBB", 1, 1, 8, 2, 0, 0, 0)
idat_data = zlib.compress(b"\x05\x00\x00\x00")
payload = (
    b"\x89PNG\r\n\x1a\n"
    + make_chunk(b"IHDR", ihdr_data)
    + make_chunk(b"IDAT", idat_data)
    + make_chunk(b"IEND", b"")
)
with open(sys.argv[1], "wb") as f:
    f.write(payload)
' "${case_dir}/assets/dashboard-hud.png"
  printf '![HUD](assets/dashboard-hud.png)\n' > "${case_dir}/README.md"
  run_expect_fail "PNG with illegal scanline filter byte" "${case_dir}/assets/dashboard-hud.png" "${case_dir}/README.md" "$out_file"

  # 2g. 1x1 Adam7 interlaced RGB PNG with empty decompressed IDAT -> fail
  case_dir="${SELF_TEST_DIR}/case_empty_adam7"
  mkdir -p "${case_dir}/assets"
  python3 -B -c '
import struct, sys, zlib
def make_chunk(ctype, cdata):
    crc = zlib.crc32(ctype + cdata) & 0xffffffff
    return struct.pack(">I4s", len(cdata), ctype) + cdata + struct.pack(">I", crc)
ihdr_data = struct.pack(">IIBBBBB", 1, 1, 8, 2, 0, 0, 1)
idat_data = zlib.compress(b"")
payload = (
    b"\x89PNG\r\n\x1a\n"
    + make_chunk(b"IHDR", ihdr_data)
    + make_chunk(b"IDAT", idat_data)
    + make_chunk(b"IEND", b"")
)
with open(sys.argv[1], "wb") as f:
    f.write(payload)
' "${case_dir}/assets/dashboard-hud.png"
  printf '![HUD](assets/dashboard-hud.png)\n' > "${case_dir}/README.md"
  run_expect_fail "Adam7 PNG with empty decompressed IDAT" "${case_dir}/assets/dashboard-hud.png" "${case_dir}/README.md" "$out_file"

  # 2h. 1x1 8-bit grayscale PNG (color_type=0) with valid-CRC PLTE -> fail
  case_dir="${SELF_TEST_DIR}/case_grayscale_with_plte"
  mkdir -p "${case_dir}/assets"
  python3 -B -c '
import struct, sys, zlib
def make_chunk(ctype, cdata):
    crc = zlib.crc32(ctype + cdata) & 0xffffffff
    return struct.pack(">I4s", len(cdata), ctype) + cdata + struct.pack(">I", crc)
ihdr_data = struct.pack(">IIBBBBB", 1, 1, 8, 0, 0, 0, 0)
plte_data = b"\x00\x00\x00"
idat_data = zlib.compress(b"\x00\x00")
payload = (
    b"\x89PNG\r\n\x1a\n"
    + make_chunk(b"IHDR", ihdr_data)
    + make_chunk(b"PLTE", plte_data)
    + make_chunk(b"IDAT", idat_data)
    + make_chunk(b"IEND", b"")
)
with open(sys.argv[1], "wb") as f:
    f.write(payload)
' "${case_dir}/assets/dashboard-hud.png"
  printf '![HUD](assets/dashboard-hud.png)\n' > "${case_dir}/README.md"
  run_expect_fail "grayscale PNG with forbidden PLTE" "${case_dir}/assets/dashboard-hud.png" "${case_dir}/README.md" "$out_file"

  # 2i. 1x1 8-bit indexed PNG (color_type=3) with 1 PLTE entry and pixel index 1 -> fail
  case_dir="${SELF_TEST_DIR}/case_palette_index_oob"
  mkdir -p "${case_dir}/assets"
  python3 -B -c '
import struct, sys, zlib
def make_chunk(ctype, cdata):
    crc = zlib.crc32(ctype + cdata) & 0xffffffff
    return struct.pack(">I4s", len(cdata), ctype) + cdata + struct.pack(">I", crc)
ihdr_data = struct.pack(">IIBBBBB", 1, 1, 8, 3, 0, 0, 0)
plte_data = b"\x10\x20\x30"
idat_data = zlib.compress(b"\x00\x01")
payload = (
    b"\x89PNG\r\n\x1a\n"
    + make_chunk(b"IHDR", ihdr_data)
    + make_chunk(b"PLTE", plte_data)
    + make_chunk(b"IDAT", idat_data)
    + make_chunk(b"IEND", b"")
)
with open(sys.argv[1], "wb") as f:
    f.write(payload)
' "${case_dir}/assets/dashboard-hud.png"
  printf '![HUD](assets/dashboard-hud.png)\n' > "${case_dir}/README.md"
  run_expect_fail "indexed PNG with out-of-bounds palette index" "${case_dir}/assets/dashboard-hud.png" "${case_dir}/README.md" "$out_file"

  # 2j. 1x1 8-bit RGB PNG with valid-CRC non-alphabetic chunk type (1234) -> fail
  case_dir="${SELF_TEST_DIR}/case_non_alpha_chunk"
  mkdir -p "${case_dir}/assets"
  python3 -B -c '
import struct, sys, zlib
def make_chunk(ctype, cdata):
    crc = zlib.crc32(ctype + cdata) & 0xffffffff
    return struct.pack(">I4s", len(cdata), ctype) + cdata + struct.pack(">I", crc)
ihdr_data = struct.pack(">IIBBBBB", 1, 1, 8, 2, 0, 0, 0)
idat_data = zlib.compress(b"\x00\x00\x00\x00")
payload = (
    b"\x89PNG\r\n\x1a\n"
    + make_chunk(b"IHDR", ihdr_data)
    + make_chunk(b"1234", b"")
    + make_chunk(b"IDAT", idat_data)
    + make_chunk(b"IEND", b"")
)
with open(sys.argv[1], "wb") as f:
    f.write(payload)
' "${case_dir}/assets/dashboard-hud.png"
  printf '![HUD](assets/dashboard-hud.png)\n' > "${case_dir}/README.md"
  run_expect_fail "PNG with non-alphabetic chunk type" "${case_dir}/assets/dashboard-hud.png" "${case_dir}/README.md" "$out_file"

  # 2k. 1x1 8-bit RGB PNG with valid-CRC lowercase reserved bit chunk type (vpag) -> fail
  case_dir="${SELF_TEST_DIR}/case_reserved_bit_chunk"
  mkdir -p "${case_dir}/assets"
  python3 -B -c '
import struct, sys, zlib
def make_chunk(ctype, cdata):
    crc = zlib.crc32(ctype + cdata) & 0xffffffff
    return struct.pack(">I4s", len(cdata), ctype) + cdata + struct.pack(">I", crc)
ihdr_data = struct.pack(">IIBBBBB", 1, 1, 8, 2, 0, 0, 0)
idat_data = zlib.compress(b"\x00\x00\x00\x00")
payload = (
    b"\x89PNG\r\n\x1a\n"
    + make_chunk(b"IHDR", ihdr_data)
    + make_chunk(b"vpag", b"")
    + make_chunk(b"IDAT", idat_data)
    + make_chunk(b"IEND", b"")
)
with open(sys.argv[1], "wb") as f:
    f.write(payload)
' "${case_dir}/assets/dashboard-hud.png"
  printf '![HUD](assets/dashboard-hud.png)\n' > "${case_dir}/README.md"
  run_expect_fail "PNG with invalid reserved bit chunk type" "${case_dir}/assets/dashboard-hud.png" "${case_dir}/README.md" "$out_file"

  # 2l. 1x1 8-bit RGB PNG with valid-CRC unknown critical chunk (FAKE) -> fail
  case_dir="${SELF_TEST_DIR}/case_unknown_critical_chunk"
  mkdir -p "${case_dir}/assets"
  python3 -B -c '
import struct, sys, zlib
def make_chunk(ctype, cdata):
    crc = zlib.crc32(ctype + cdata) & 0xffffffff
    return struct.pack(">I4s", len(cdata), ctype) + cdata + struct.pack(">I", crc)
ihdr_data = struct.pack(">IIBBBBB", 1, 1, 8, 2, 0, 0, 0)
idat_data = zlib.compress(b"\x00\x00\x00\x00")
payload = (
    b"\x89PNG\r\n\x1a\n"
    + make_chunk(b"IHDR", ihdr_data)
    + make_chunk(b"FAKE", b"")
    + make_chunk(b"IDAT", idat_data)
    + make_chunk(b"IEND", b"")
)
with open(sys.argv[1], "wb") as f:
    f.write(payload)
' "${case_dir}/assets/dashboard-hud.png"
  printf '![HUD](assets/dashboard-hud.png)\n' > "${case_dir}/README.md"
  run_expect_fail "PNG with unrecognized critical chunk" "${case_dir}/assets/dashboard-hud.png" "${case_dir}/README.md" "$out_file"

  # 2m. 1x1 8-bit RGB PNG with trailing garbage bytes after valid zlib EOF in IDAT -> fail
  case_dir="${SELF_TEST_DIR}/case_idat_trailing_zlib_bytes"
  mkdir -p "${case_dir}/assets"
  python3 -B -c '
import struct, sys, zlib
def make_chunk(ctype, cdata):
    crc = zlib.crc32(ctype + cdata) & 0xffffffff
    return struct.pack(">I4s", len(cdata), ctype) + cdata + struct.pack(">I", crc)
ihdr_data = struct.pack(">IIBBBBB", 1, 1, 8, 2, 0, 0, 0)
idat_data = zlib.compress(b"\x00\x00\x00\x00") + b"\x00"
payload = (
    b"\x89PNG\r\n\x1a\n"
    + make_chunk(b"IHDR", ihdr_data)
    + make_chunk(b"IDAT", idat_data)
    + make_chunk(b"IEND", b"")
)
with open(sys.argv[1], "wb") as f:
    f.write(payload)
' "${case_dir}/assets/dashboard-hud.png"
  printf '![HUD](assets/dashboard-hud.png)\n' > "${case_dir}/README.md"
  run_expect_fail "PNG with trailing bytes after IDAT zlib EOF" "${case_dir}/assets/dashboard-hud.png" "${case_dir}/README.md" "$out_file"

  # 2n. 1x1 8-bit RGB PNG with empty sRGB chunk -> fail
  case_dir="${SELF_TEST_DIR}/case_empty_srgb"
  mkdir -p "${case_dir}/assets"
  python3 -B -c '
import struct, sys, zlib
def make_chunk(ctype, cdata):
    crc = zlib.crc32(ctype + cdata) & 0xffffffff
    return struct.pack(">I4s", len(cdata), ctype) + cdata + struct.pack(">I", crc)
ihdr_data = struct.pack(">IIBBBBB", 1, 1, 8, 2, 0, 0, 0)
idat_data = zlib.compress(b"\x00\x00\x00\x00")
payload = (
    b"\x89PNG\r\n\x1a\n"
    + make_chunk(b"IHDR", ihdr_data)
    + make_chunk(b"sRGB", b"")
    + make_chunk(b"IDAT", idat_data)
    + make_chunk(b"IEND", b"")
)
with open(sys.argv[1], "wb") as f:
    f.write(payload)
' "${case_dir}/assets/dashboard-hud.png"
  printf '![HUD](assets/dashboard-hud.png)\n' > "${case_dir}/README.md"
  run_expect_fail "PNG with empty sRGB chunk" "${case_dir}/assets/dashboard-hud.png" "${case_dir}/README.md" "$out_file"

  # 2o. 1x1 8-bit RGB PNG with invalid sRGB rendering intent (0xFF) -> fail
  case_dir="${SELF_TEST_DIR}/case_invalid_srgb_intent"
  mkdir -p "${case_dir}/assets"
  python3 -B -c '
import struct, sys, zlib
def make_chunk(ctype, cdata):
    crc = zlib.crc32(ctype + cdata) & 0xffffffff
    return struct.pack(">I4s", len(cdata), ctype) + cdata + struct.pack(">I", crc)
ihdr_data = struct.pack(">IIBBBBB", 1, 1, 8, 2, 0, 0, 0)
idat_data = zlib.compress(b"\x00\x00\x00\x00")
payload = (
    b"\x89PNG\r\n\x1a\n"
    + make_chunk(b"IHDR", ihdr_data)
    + make_chunk(b"sRGB", b"\xff")
    + make_chunk(b"IDAT", idat_data)
    + make_chunk(b"IEND", b"")
)
with open(sys.argv[1], "wb") as f:
    f.write(payload)
' "${case_dir}/assets/dashboard-hud.png"
  printf '![HUD](assets/dashboard-hud.png)\n' > "${case_dir}/README.md"
  run_expect_fail "PNG with invalid sRGB rendering intent" "${case_dir}/assets/dashboard-hud.png" "${case_dir}/README.md" "$out_file"

  # 2p. 1x1 8-bit RGB PNG with empty gAMA chunk -> fail
  case_dir="${SELF_TEST_DIR}/case_empty_gama"
  mkdir -p "${case_dir}/assets"
  python3 -B -c '
import struct, sys, zlib
def make_chunk(ctype, cdata):
    crc = zlib.crc32(ctype + cdata) & 0xffffffff
    return struct.pack(">I4s", len(cdata), ctype) + cdata + struct.pack(">I", crc)
ihdr_data = struct.pack(">IIBBBBB", 1, 1, 8, 2, 0, 0, 0)
idat_data = zlib.compress(b"\x00\x00\x00\x00")
payload = (
    b"\x89PNG\r\n\x1a\n"
    + make_chunk(b"IHDR", ihdr_data)
    + make_chunk(b"gAMA", b"")
    + make_chunk(b"IDAT", idat_data)
    + make_chunk(b"IEND", b"")
)
with open(sys.argv[1], "wb") as f:
    f.write(payload)
' "${case_dir}/assets/dashboard-hud.png"
  printf '![HUD](assets/dashboard-hud.png)\n' > "${case_dir}/README.md"
  run_expect_fail "PNG with empty gAMA chunk" "${case_dir}/assets/dashboard-hud.png" "${case_dir}/README.md" "$out_file"

  # 2q. 1x1 8-bit RGB PNG with invalid pHYs unit specifier (2) -> fail
  case_dir="${SELF_TEST_DIR}/case_invalid_phys_unit"
  mkdir -p "${case_dir}/assets"
  python3 -B -c '
import struct, sys, zlib
def make_chunk(ctype, cdata):
    crc = zlib.crc32(ctype + cdata) & 0xffffffff
    return struct.pack(">I4s", len(cdata), ctype) + cdata + struct.pack(">I", crc)
ihdr_data = struct.pack(">IIBBBBB", 1, 1, 8, 2, 0, 0, 0)
phys_data = struct.pack(">IIB", 2835, 2835, 2)
idat_data = zlib.compress(b"\x00\x00\x00\x00")
payload = (
    b"\x89PNG\r\n\x1a\n"
    + make_chunk(b"IHDR", ihdr_data)
    + make_chunk(b"pHYs", phys_data)
    + make_chunk(b"IDAT", idat_data)
    + make_chunk(b"IEND", b"")
)
with open(sys.argv[1], "wb") as f:
    f.write(payload)
' "${case_dir}/assets/dashboard-hud.png"
  printf '![HUD](assets/dashboard-hud.png)\n' > "${case_dir}/README.md"
  run_expect_fail "PNG with invalid pHYs unit specifier" "${case_dir}/assets/dashboard-hud.png" "${case_dir}/README.md" "$out_file"

  # 2r. Positive: 1x1 8-bit RGB PNG with valid 24-byte mDCV before IDAT and valid cICP (09 10 00 01) -> pass
  case_dir="${SELF_TEST_DIR}/case_valid_mdcv_cicp"
  mkdir -p "${case_dir}/assets"
  python3 -B -c '
import struct, sys, zlib
def make_chunk(ctype, cdata):
    crc = zlib.crc32(ctype + cdata) & 0xffffffff
    return struct.pack(">I4s", len(cdata), ctype) + cdata + struct.pack(">I", crc)
ihdr_data = struct.pack(">IIBBBBB", 1, 1, 8, 2, 0, 0, 0)
cicp_data = bytes.fromhex("09100001")
mdcv_data = struct.pack(">HHHHHHHHII", 34000, 16000, 13250, 34500, 7500, 3000, 15635, 16450, 10000000, 50)
idat_data = zlib.compress(b"\x00\x00\x00\x00")
payload = (
    b"\x89PNG\r\n\x1a\n"
    + make_chunk(b"IHDR", ihdr_data)
    + make_chunk(b"cICP", cicp_data)
    + make_chunk(b"mDCV", mdcv_data)
    + make_chunk(b"IDAT", idat_data)
    + make_chunk(b"IEND", b"")
)
with open(sys.argv[1], "wb") as f:
    f.write(payload)
' "${case_dir}/assets/dashboard-hud.png"
  printf '![HUD](assets/dashboard-hud.png)\n' > "${case_dir}/README.md"
  run_expect_pass "PNG with valid 24-byte mDCV before IDAT and valid cICP 09 10 00 01" "${case_dir}/assets/dashboard-hud.png" "${case_dir}/README.md" "$out_file"

  # 2s. Negative: 1x1 8-bit RGB PNG with empty mDCV before IDAT -> fail
  case_dir="${SELF_TEST_DIR}/case_empty_mdcv"
  mkdir -p "${case_dir}/assets"
  python3 -B -c '
import struct, sys, zlib
def make_chunk(ctype, cdata):
    crc = zlib.crc32(ctype + cdata) & 0xffffffff
    return struct.pack(">I4s", len(cdata), ctype) + cdata + struct.pack(">I", crc)
ihdr_data = struct.pack(">IIBBBBB", 1, 1, 8, 2, 0, 0, 0)
cicp_data = bytes.fromhex("09100001")
idat_data = zlib.compress(b"\x00\x00\x00\x00")
payload = (
    b"\x89PNG\r\n\x1a\n"
    + make_chunk(b"IHDR", ihdr_data)
    + make_chunk(b"cICP", cicp_data)
    + make_chunk(b"mDCV", b"")
    + make_chunk(b"IDAT", idat_data)
    + make_chunk(b"IEND", b"")
)
with open(sys.argv[1], "wb") as f:
    f.write(payload)
' "${case_dir}/assets/dashboard-hud.png"
  printf '![HUD](assets/dashboard-hud.png)\n' > "${case_dir}/README.md"
  run_expect_fail "PNG with empty mDCV before IDAT" "${case_dir}/assets/dashboard-hud.png" "${case_dir}/README.md" "$out_file" "invalid PNG mDCV byte length"

  # 2t. Negative: 1x1 8-bit RGB PNG with valid 24-byte mDCV after IDAT -> fail
  case_dir="${SELF_TEST_DIR}/case_mdcv_after_idat"
  mkdir -p "${case_dir}/assets"
  python3 -B -c '
import struct, sys, zlib
def make_chunk(ctype, cdata):
    crc = zlib.crc32(ctype + cdata) & 0xffffffff
    return struct.pack(">I4s", len(cdata), ctype) + cdata + struct.pack(">I", crc)
ihdr_data = struct.pack(">IIBBBBB", 1, 1, 8, 2, 0, 0, 0)
cicp_data = bytes.fromhex("09100001")
mdcv_data = struct.pack(">HHHHHHHHII", 34000, 16000, 13250, 34500, 7500, 3000, 15635, 16450, 10000000, 50)
idat_data = zlib.compress(b"\x00\x00\x00\x00")
payload = (
    b"\x89PNG\r\n\x1a\n"
    + make_chunk(b"IHDR", ihdr_data)
    + make_chunk(b"cICP", cicp_data)
    + make_chunk(b"IDAT", idat_data)
    + make_chunk(b"mDCV", mdcv_data)
    + make_chunk(b"IEND", b"")
)
with open(sys.argv[1], "wb") as f:
    f.write(payload)
' "${case_dir}/assets/dashboard-hud.png"
  printf '![HUD](assets/dashboard-hud.png)\n' > "${case_dir}/README.md"
  run_expect_fail "PNG with 24-byte mDCV after IDAT" "${case_dir}/assets/dashboard-hud.png" "${case_dir}/README.md" "$out_file" "mDCV chunk must appear before PLTE and IDAT"

  # 2u. Negative: 1x1 8-bit RGB PNG with cICP Matrix Coefficients non-zero (09 10 01 01) -> fail
  case_dir="${SELF_TEST_DIR}/case_invalid_cicp_matrix"
  mkdir -p "${case_dir}/assets"
  python3 -B -c '
import struct, sys, zlib
def make_chunk(ctype, cdata):
    crc = zlib.crc32(ctype + cdata) & 0xffffffff
    return struct.pack(">I4s", len(cdata), ctype) + cdata + struct.pack(">I", crc)
ihdr_data = struct.pack(">IIBBBBB", 1, 1, 8, 2, 0, 0, 0)
cicp_data = bytes.fromhex("09100101")
idat_data = zlib.compress(b"\x00\x00\x00\x00")
payload = (
    b"\x89PNG\r\n\x1a\n"
    + make_chunk(b"IHDR", ihdr_data)
    + make_chunk(b"cICP", cicp_data)
    + make_chunk(b"IDAT", idat_data)
    + make_chunk(b"IEND", b"")
)
with open(sys.argv[1], "wb") as f:
    f.write(payload)
' "${case_dir}/assets/dashboard-hud.png"
  printf '![HUD](assets/dashboard-hud.png)\n' > "${case_dir}/README.md"
  run_expect_fail "PNG with cICP non-zero Matrix Coefficients (09 10 01 01)" "${case_dir}/assets/dashboard-hud.png" "${case_dir}/README.md" "$out_file" "invalid PNG cICP chunk payload"

  # 2ua. Negative: 1x1 8-bit RGB PNG with valid 24-byte mDCV before IDAT missing cICP -> fail
  case_dir="${SELF_TEST_DIR}/case_mdcv_missing_cicp"
  mkdir -p "${case_dir}/assets"
  python3 -B -c '
import struct, sys, zlib
def make_chunk(ctype, cdata):
    crc = zlib.crc32(ctype + cdata) & 0xffffffff
    return struct.pack(">I4s", len(cdata), ctype) + cdata + struct.pack(">I", crc)
ihdr_data = struct.pack(">IIBBBBB", 1, 1, 8, 2, 0, 0, 0)
mdcv_data = struct.pack(">HHHHHHHHII", 34000, 16000, 13250, 34500, 7500, 3000, 15635, 16450, 10000000, 50)
idat_data = zlib.compress(b"\x00\x00\x00\x00")
payload = (
    b"\x89PNG\r\n\x1a\n"
    + make_chunk(b"IHDR", ihdr_data)
    + make_chunk(b"mDCV", mdcv_data)
    + make_chunk(b"IDAT", idat_data)
    + make_chunk(b"IEND", b"")
)
with open(sys.argv[1], "wb") as f:
    f.write(payload)
' "${case_dir}/assets/dashboard-hud.png"
  printf '![HUD](assets/dashboard-hud.png)\n' > "${case_dir}/README.md"
  run_expect_fail "PNG with valid 24-byte mDCV before IDAT missing cICP" "${case_dir}/assets/dashboard-hud.png" "${case_dir}/README.md" "$out_file" "mDCV chunk requires cICP chunk"

  # 2v. Negative: 1x1 8-bit grayscale PNG with tRNS sample exceeding 2^bit_depth - 1 -> fail
  case_dir="${SELF_TEST_DIR}/case_trns_gray_oob"
  mkdir -p "${case_dir}/assets"
  python3 -B -c '
import struct, sys, zlib
def make_chunk(ctype, cdata):
    crc = zlib.crc32(ctype + cdata) & 0xffffffff
    return struct.pack(">I4s", len(cdata), ctype) + cdata + struct.pack(">I", crc)
ihdr_data = struct.pack(">IIBBBBB", 1, 1, 8, 0, 0, 0, 0)
trns_data = struct.pack(">H", 256)
idat_data = zlib.compress(b"\x00\x00")
payload = (
    b"\x89PNG\r\n\x1a\n"
    + make_chunk(b"IHDR", ihdr_data)
    + make_chunk(b"tRNS", trns_data)
    + make_chunk(b"IDAT", idat_data)
    + make_chunk(b"IEND", b"")
)
with open(sys.argv[1], "wb") as f:
    f.write(payload)
' "${case_dir}/assets/dashboard-hud.png"
  printf '![HUD](assets/dashboard-hud.png)\n' > "${case_dir}/README.md"
  run_expect_fail "grayscale PNG with out-of-range tRNS sample" "${case_dir}/assets/dashboard-hud.png" "${case_dir}/README.md" "$out_file" "tRNS grayscale sample value"

  # 2w. Negative: 1x1 8-bit RGB PNG with tRNS sample exceeding 2^bit_depth - 1 -> fail
  case_dir="${SELF_TEST_DIR}/case_trns_rgb_oob"
  mkdir -p "${case_dir}/assets"
  python3 -B -c '
import struct, sys, zlib
def make_chunk(ctype, cdata):
    crc = zlib.crc32(ctype + cdata) & 0xffffffff
    return struct.pack(">I4s", len(cdata), ctype) + cdata + struct.pack(">I", crc)
ihdr_data = struct.pack(">IIBBBBB", 1, 1, 8, 2, 0, 0, 0)
trns_data = struct.pack(">3H", 0, 256, 0)
idat_data = zlib.compress(b"\x00\x00\x00\x00")
payload = (
    b"\x89PNG\r\n\x1a\n"
    + make_chunk(b"IHDR", ihdr_data)
    + make_chunk(b"tRNS", trns_data)
    + make_chunk(b"IDAT", idat_data)
    + make_chunk(b"IEND", b"")
)
with open(sys.argv[1], "wb") as f:
    f.write(payload)
' "${case_dir}/assets/dashboard-hud.png"
  printf '![HUD](assets/dashboard-hud.png)\n' > "${case_dir}/README.md"
  run_expect_fail "truecolor PNG with out-of-range tRNS sample" "${case_dir}/assets/dashboard-hud.png" "${case_dir}/README.md" "$out_file" "tRNS truecolor sample value"

  # 2x. Negative: APNG with acTL num_frames == 0 -> fail
  case_dir="${SELF_TEST_DIR}/case_actl_zero_frames"
  mkdir -p "${case_dir}/assets"
  python3 -B -c '
import struct, sys, zlib
def make_chunk(ctype, cdata):
    crc = zlib.crc32(ctype + cdata) & 0xffffffff
    return struct.pack(">I4s", len(cdata), ctype) + cdata + struct.pack(">I", crc)
ihdr_data = struct.pack(">IIBBBBB", 1, 1, 8, 2, 0, 0, 0)
actl_data = struct.pack(">II", 0, 0)
idat_data = zlib.compress(b"\x00\x00\x00\x00")
payload = (
    b"\x89PNG\r\n\x1a\n"
    + make_chunk(b"IHDR", ihdr_data)
    + make_chunk(b"acTL", actl_data)
    + make_chunk(b"IDAT", idat_data)
    + make_chunk(b"IEND", b"")
)
with open(sys.argv[1], "wb") as f:
    f.write(payload)
' "${case_dir}/assets/dashboard-hud.png"
  printf '![HUD](assets/dashboard-hud.png)\n' > "${case_dir}/README.md"
  run_expect_fail "APNG with acTL num_frames == 0" "${case_dir}/assets/dashboard-hud.png" "${case_dir}/README.md" "$out_file" "invalid PNG acTL num_frames"

  # 2y. Negative: APNG with acTL placed after IDAT -> fail
  case_dir="${SELF_TEST_DIR}/case_actl_after_idat"
  mkdir -p "${case_dir}/assets"
  python3 -B -c '
import struct, sys, zlib
def make_chunk(ctype, cdata):
    crc = zlib.crc32(ctype + cdata) & 0xffffffff
    return struct.pack(">I4s", len(cdata), ctype) + cdata + struct.pack(">I", crc)
ihdr_data = struct.pack(">IIBBBBB", 1, 1, 8, 2, 0, 0, 0)
actl_data = struct.pack(">II", 1, 0)
idat_data = zlib.compress(b"\x00\x00\x00\x00")
payload = (
    b"\x89PNG\r\n\x1a\n"
    + make_chunk(b"IHDR", ihdr_data)
    + make_chunk(b"IDAT", idat_data)
    + make_chunk(b"acTL", actl_data)
    + make_chunk(b"IEND", b"")
)
with open(sys.argv[1], "wb") as f:
    f.write(payload)
' "${case_dir}/assets/dashboard-hud.png"
  printf '![HUD](assets/dashboard-hud.png)\n' > "${case_dir}/README.md"
  run_expect_fail "APNG with acTL after IDAT" "${case_dir}/assets/dashboard-hud.png" "${case_dir}/README.md" "$out_file" "acTL chunk must appear before IDAT"

  # 2z. Positive: valid 2-frame APNG (2x2 RGB with 1x1 sub-frame fdAT) -> pass
  case_dir="${SELF_TEST_DIR}/case_valid_apng"
  mkdir -p "${case_dir}/assets"
  python3 -B -c '
import struct, sys, zlib
def make_chunk(ctype, cdata):
    crc = zlib.crc32(ctype + cdata) & 0xffffffff
    return struct.pack(">I4s", len(cdata), ctype) + cdata + struct.pack(">I", crc)
ihdr_data = struct.pack(">IIBBBBB", 2, 2, 8, 2, 0, 0, 0)
actl_data = struct.pack(">II", 2, 0)
fctl0 = struct.pack(">IIIIIHHBB", 0, 2, 2, 0, 0, 1, 10, 0, 0)
idat_data = zlib.compress((b"\x00" + b"\x00\x00\x00" * 2) * 2)
fctl1 = struct.pack(">IIIIIHHBB", 1, 1, 1, 1, 1, 1, 10, 1, 1)
fdat1 = struct.pack(">I", 2) + zlib.compress(b"\x00\xff\x00\x00")
payload = (
    b"\x89PNG\r\n\x1a\n"
    + make_chunk(b"IHDR", ihdr_data)
    + make_chunk(b"acTL", actl_data)
    + make_chunk(b"fcTL", fctl0)
    + make_chunk(b"IDAT", idat_data)
    + make_chunk(b"fcTL", fctl1)
    + make_chunk(b"fdAT", fdat1)
    + make_chunk(b"IEND", b"")
)
with open(sys.argv[1], "wb") as f:
    f.write(payload)
' "${case_dir}/assets/dashboard-hud.png"
  printf '![HUD](assets/dashboard-hud.png)\n' > "${case_dir}/README.md"
  run_expect_pass "valid 2-frame APNG with sub-frame fcTL and fdAT" "${case_dir}/assets/dashboard-hud.png" "${case_dir}/README.md" "$out_file"

  # 2aa. Negative: APNG with post-IDAT fcTL missing fdAT -> fail
  case_dir="${SELF_TEST_DIR}/case_apng_missing_fdat"
  mkdir -p "${case_dir}/assets"
  python3 -B -c '
import struct, sys, zlib
def make_chunk(ctype, cdata):
    crc = zlib.crc32(ctype + cdata) & 0xffffffff
    return struct.pack(">I4s", len(cdata), ctype) + cdata + struct.pack(">I", crc)
ihdr_data = struct.pack(">IIBBBBB", 1, 1, 8, 2, 0, 0, 0)
actl_data = struct.pack(">II", 2, 0)
fctl0 = struct.pack(">IIIIIHHBB", 0, 1, 1, 0, 0, 1, 10, 0, 0)
idat_data = zlib.compress(b"\x00\x00\x00\x00")
fctl1 = struct.pack(">IIIIIHHBB", 1, 1, 1, 0, 0, 1, 10, 0, 0)
payload = (
    b"\x89PNG\r\n\x1a\n"
    + make_chunk(b"IHDR", ihdr_data)
    + make_chunk(b"acTL", actl_data)
    + make_chunk(b"fcTL", fctl0)
    + make_chunk(b"IDAT", idat_data)
    + make_chunk(b"fcTL", fctl1)
    + make_chunk(b"IEND", b"")
)
with open(sys.argv[1], "wb") as f:
    f.write(payload)
' "${case_dir}/assets/dashboard-hud.png"
  printf '![HUD](assets/dashboard-hud.png)\n' > "${case_dir}/README.md"
  run_expect_fail "APNG post-IDAT fcTL missing fdAT" "${case_dir}/assets/dashboard-hud.png" "${case_dir}/README.md" "$out_file" "missing non-empty fdAT data"

  # 2ab. Positive: APNG with legal tEXt between same-frame fdAT chunks -> pass (valid per W3C PNG §4.9.2 / §11.3.6.3)
  case_dir="${SELF_TEST_DIR}/case_apng_interleaved_text_fdat"
  mkdir -p "${case_dir}/assets"
  python3 -B -c '
import struct, sys, zlib
def make_chunk(ctype, cdata):
    crc = zlib.crc32(ctype + cdata) & 0xffffffff
    return struct.pack(">I4s", len(cdata), ctype) + cdata + struct.pack(">I", crc)
ihdr_data = struct.pack(">IIBBBBB", 1, 1, 8, 2, 0, 0, 0)
actl_data = struct.pack(">II", 1, 0)
idat_data = zlib.compress(b"\x00\x00\x00\x00")
fctl0 = struct.pack(">IIIIIHHBB", 0, 1, 1, 0, 0, 1, 10, 0, 0)
z = zlib.compress(b"\x00\x00\x00\x00")
fdat0 = struct.pack(">I", 1) + z[:2]
text = b"Comment\x00split"
fdat1 = struct.pack(">I", 2) + z[2:]
payload = (
    b"\x89PNG\r\n\x1a\n"
    + make_chunk(b"IHDR", ihdr_data)
    + make_chunk(b"acTL", actl_data)
    + make_chunk(b"IDAT", idat_data)
    + make_chunk(b"fcTL", fctl0)
    + make_chunk(b"fdAT", fdat0)
    + make_chunk(b"tEXt", text)
    + make_chunk(b"fdAT", fdat1)
    + make_chunk(b"IEND", b"")
)
with open(sys.argv[1], "wb") as f:
    f.write(payload)
' "${case_dir}/assets/dashboard-hud.png"
  printf '![HUD](assets/dashboard-hud.png)\n' > "${case_dir}/README.md"
  run_expect_pass "APNG with tEXt interleaved between same-frame fdAT chunks" "${case_dir}/assets/dashboard-hud.png" "${case_dir}/README.md" "$out_file"

  # 2ac. Negative: APNG with invalid fdAT scanline filter byte -> fail
  case_dir="${SELF_TEST_DIR}/case_apng_bad_fdat_filter"
  mkdir -p "${case_dir}/assets"
  python3 -B -c '
import struct, sys, zlib
def make_chunk(ctype, cdata):
    crc = zlib.crc32(ctype + cdata) & 0xffffffff
    return struct.pack(">I4s", len(cdata), ctype) + cdata + struct.pack(">I", crc)
ihdr_data = struct.pack(">IIBBBBB", 1, 1, 8, 2, 0, 0, 0)
actl_data = struct.pack(">II", 1, 0)
idat_data = zlib.compress(b"\x00\x00\x00\x00")
fctl0 = struct.pack(">IIIIIHHBB", 0, 1, 1, 0, 0, 1, 10, 0, 0)
fdat0 = struct.pack(">I", 1) + zlib.compress(b"\x05\x00\x00\x00")
payload = (
    b"\x89PNG\r\n\x1a\n"
    + make_chunk(b"IHDR", ihdr_data)
    + make_chunk(b"acTL", actl_data)
    + make_chunk(b"IDAT", idat_data)
    + make_chunk(b"fcTL", fctl0)
    + make_chunk(b"fdAT", fdat0)
    + make_chunk(b"IEND", b"")
)
with open(sys.argv[1], "wb") as f:
    f.write(payload)
' "${case_dir}/assets/dashboard-hud.png"
  printf '![HUD](assets/dashboard-hud.png)\n' > "${case_dir}/README.md"
  run_expect_fail "APNG fdAT with illegal scanline filter byte" "${case_dir}/assets/dashboard-hud.png" "${case_dir}/README.md" "$out_file" "invalid PNG fdAT frame 0 scanline filter byte"

  # 2ad. Negative: APNG fcTL with non-monotonic sequence number -> fail
  case_dir="${SELF_TEST_DIR}/case_apng_bad_seq"
  mkdir -p "${case_dir}/assets"
  python3 -B -c '
import struct, sys, zlib
def make_chunk(ctype, cdata):
    crc = zlib.crc32(ctype + cdata) & 0xffffffff
    return struct.pack(">I4s", len(cdata), ctype) + cdata + struct.pack(">I", crc)
ihdr_data = struct.pack(">IIBBBBB", 1, 1, 8, 2, 0, 0, 0)
actl_data = struct.pack(">II", 1, 0)
idat_data = zlib.compress(b"\x00\x00\x00\x00")
fctl0 = struct.pack(">IIIIIHHBB", 1, 1, 1, 0, 0, 1, 10, 0, 0)
fdat0 = struct.pack(">I", 2) + zlib.compress(b"\x00\x00\x00\x00")
payload = (
    b"\x89PNG\r\n\x1a\n"
    + make_chunk(b"IHDR", ihdr_data)
    + make_chunk(b"acTL", actl_data)
    + make_chunk(b"IDAT", idat_data)
    + make_chunk(b"fcTL", fctl0)
    + make_chunk(b"fdAT", fdat0)
    + make_chunk(b"IEND", b"")
)
with open(sys.argv[1], "wb") as f:
    f.write(payload)
' "${case_dir}/assets/dashboard-hud.png"
  printf '![HUD](assets/dashboard-hud.png)\n' > "${case_dir}/README.md"
  run_expect_fail "APNG fcTL with non-monotonic sequence number" "${case_dir}/assets/dashboard-hud.png" "${case_dir}/README.md" "$out_file" "invalid PNG APNG fcTL sequence number"

  # 2ae. Negative: APNG fcTL with frame bounds exceeding IHDR -> fail
  case_dir="${SELF_TEST_DIR}/case_apng_oob_bounds"
  mkdir -p "${case_dir}/assets"
  python3 -B -c '
import struct, sys, zlib
def make_chunk(ctype, cdata):
    crc = zlib.crc32(ctype + cdata) & 0xffffffff
    return struct.pack(">I4s", len(cdata), ctype) + cdata + struct.pack(">I", crc)
ihdr_data = struct.pack(">IIBBBBB", 2, 2, 8, 2, 0, 0, 0)
actl_data = struct.pack(">II", 1, 0)
idat_data = zlib.compress((b"\x00" + b"\x00\x00\x00" * 2) * 2)
fctl0 = struct.pack(">IIIIIHHBB", 0, 2, 2, 1, 0, 1, 10, 0, 0)
fdat0 = struct.pack(">I", 1) + zlib.compress((b"\x00" + b"\x00\x00\x00" * 2) * 2)
payload = (
    b"\x89PNG\r\n\x1a\n"
    + make_chunk(b"IHDR", ihdr_data)
    + make_chunk(b"acTL", actl_data)
    + make_chunk(b"IDAT", idat_data)
    + make_chunk(b"fcTL", fctl0)
    + make_chunk(b"fdAT", fdat0)
    + make_chunk(b"IEND", b"")
)
with open(sys.argv[1], "wb") as f:
    f.write(payload)
' "${case_dir}/assets/dashboard-hud.png"
  printf '![HUD](assets/dashboard-hud.png)\n' > "${case_dir}/README.md"
  run_expect_fail "APNG fcTL with frame bounds exceeding IHDR" "${case_dir}/assets/dashboard-hud.png" "${case_dir}/README.md" "$out_file" "invalid PNG fcTL frame bounds"

  # 3. Symlink disguised asset -> fail
  case_dir="${SELF_TEST_DIR}/case_symlink"
  mkdir -p "${case_dir}/assets"
  ln -s "$valid_png" "${case_dir}/assets/dashboard-hud.png"
  printf '![HUD](assets/dashboard-hud.png)\n' > "${case_dir}/README.md"
  run_expect_fail "symlink disguised asset" "${case_dir}/assets/dashboard-hud.png" "${case_dir}/README.md" "$out_file"

  # 4a. README references wrong path -> fail
  case_dir="${SELF_TEST_DIR}/case_wrong_readme_path"
  mkdir -p "${case_dir}/assets"
  cp "$valid_png" "${case_dir}/assets/dashboard-hud.png"
  printf '![HUD](assets/wrong-dashboard.png)\n' > "${case_dir}/README.md"
  run_expect_fail "README wrong image path" "${case_dir}/assets/dashboard-hud.png" "${case_dir}/README.md" "$out_file"

  # 4b. README omits Markdown image reference -> fail
  case_dir="${SELF_TEST_DIR}/case_missing_readme_img"
  mkdir -p "${case_dir}/assets"
  cp "$valid_png" "${case_dir}/assets/dashboard-hud.png"
  printf 'Plain text mention assets/dashboard-hud.png without Markdown image syntax.\n' > "${case_dir}/README.md"
  run_expect_fail "README missing Markdown image syntax" "${case_dir}/assets/dashboard-hud.png" "${case_dir}/README.md" "$out_file"
}

validate_target "$ASSET_PATH" "$README_PATH"

if [ -z "${ASSET_PATH_OVERRIDE:-}" ] && [ -z "${README_PATH_OVERRIDE:-}" ]; then
  run_negative_self_tests
  printf '[NOTE] 已知限制：僅驗證檔案存在、非空、PNG 格式有效性（CRC/IHDR/IDAT 解壓）與 README 路徑一致性；圖片視覺內容是否與現行 UI 語意一致無法以腳本驗證，列為剩餘揭露風險。\n'
  printf '[OK] All dashboard-hud.png asset and README consistency checks passed.\n'
fi
