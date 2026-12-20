#!/usr/bin/env python3
"""Minimal dependency-free DXBC (SM4/SM5) parser & disassembler for Unity shader recovery.

Parses:
  - RDEF: constant buffers (exact variable names, byte offsets, types) & resource bindings
  - ISGN / OSGN: input/output signatures
  - SHDR / SHEX: readable instruction stream with register, swizzle, immediate, and resource tokens
"""

from __future__ import annotations

import pathlib
import struct
import sys

# Core SM4/SM5 opcode table (numeric ID -> mnemonic)
OPCODES = {
    0: "add", 1: "and", 2: "break", 3: "breakc", 4: "call", 5: "callc", 6: "case",
    7: "continue", 8: "continuec", 9: "cut", 10: "default", 11: "deriv_rtx",
    12: "deriv_rty", 13: "discard", 14: "div", 15: "dp2", 16: "dp3", 17: "dp4",
    18: "else", 19: "emitthencut", 20: "emit", 21: "endif", 22: "endloop", 23: "endswitch",
    24: "eq", 25: "exp", 26: "frc", 27: "ftoi", 28: "ftou", 29: "ge", 30: "iadd",
    31: "if", 32: "ieq", 33: "ige", 34: "ilt", 35: "imad", 36: "imax", 37: "imin",
    38: "imul", 39: "ine", 40: "ineg", 41: "ishl", 42: "ishr", 43: "itof", 44: "label",
    45: "ld", 46: "ld_ms", 47: "log", 48: "loop", 49: "lt", 50: "mad", 51: "min",
    52: "max", 53: "customdata", 54: "mov", 55: "movc", 56: "mul", 57: "ne", 58: "nop",
    59: "not", 60: "or", 61: "resinfo", 62: "ret", 63: "retc", 64: "round_ne",
    65: "round_ni", 66: "round_pi", 67: "round_z", 68: "rsq", 69: "sample", 70: "sample_c",
    71: "sample_c_lz", 72: "sample_l", 73: "sample_d", 74: "sample_b", 75: "sqrt",
    76: "switch", 77: "sincos", 78: "udiv", 79: "ult", 80: "uge", 81: "umul", 82: "umad",
    83: "umax", 84: "umin", 85: "ushr", 86: "utof", 87: "xor", 88: "dcl_resource",
    89: "dcl_constant_buffer", 90: "dcl_sampler", 91: "dcl_index_range",
    92: "dcl_gs_output_primitive_topology", 93: "dcl_gs_input_primitive",
    94: "dcl_max_output_vertex_count", 95: "dcl_input", 96: "dcl_input_sgv",
    97: "dcl_input_siv", 98: "dcl_input_ps", 99: "dcl_input_ps_sgv", 100: "dcl_input_ps_siv",
    101: "dcl_output", 102: "dcl_output_sgv", 103: "dcl_output_siv", 104: "dcl_temps",
    105: "dcl_indexable_temp", 106: "dcl_globalFlags", 113: "deriv_rtx_coarse",
    114: "deriv_rtx_fine", 115: "deriv_rty_coarse", 116: "deriv_rty_fine",
    130: "ld_raw", 131: "store_raw", 132: "ld_structured", 133: "store_structured",
    134: "ld_uav_typed", 135: "store_uav_typed", 136: "dcl_uav_typed",
    137: "dcl_uav_raw", 138: "dcl_uav_structured",
}

REG_NAMES = {
    0: "r", 1: "v", 2: "o", 3: "x", 4: "l", 5: "l", 6: "s", 7: "t", 8: "cb",
    9: "icb", 10: "label", 11: "primID", 12: "oDepth", 13: "null", 14: "raster",
    15: "oMask", 16: "stream", 17: "fn", 18: "fp", 19: "ft", 20: "this",
    21: "oDepthGE", 22: "oDepthLE", 23: "oStencilRef", 30: "u", 31: "g", 32: "vThreadID",
    33: "vThreadGroupID", 34: "vThreadIDInGroup", 35: "vThreadIDInGroupFlattened",
}

SWZ = "xyzw"


def read_cstr(buf: bytes, off: int) -> str:
    end = buf.find(b"\x00", off)
    if end < 0:
        end = len(buf)
    return buf[off:end].decode("ascii", errors="replace")


def parse_chunks(dxbc: bytes) -> dict[str, bytes]:
    if dxbc[:4] != b"DXBC":
        raise ValueError("Not a DXBC blob")
    total_size, chunk_count = struct.unpack_from("<II", dxbc, 24)
    offsets = struct.unpack_from(f"<{chunk_count}I", dxbc, 32)
    chunks: dict[str, bytes] = {}
    for off in offsets:
        tag = dxbc[off : off + 4].decode("ascii", errors="replace")
        size = struct.unpack_from("<I", dxbc, off + 4)[0]
        chunks[tag] = dxbc[off + 8 : off + 8 + size]
    return chunks


def parse_rdef(buf: bytes) -> dict:
    cb_count, cb_off, res_count, res_off, major, minor, prog_type, flags = struct.unpack_from("<IIIIBBHI", buf, 0)
    resources = []
    for i in range(res_count):
        ro = res_off + i * 32
        name_off, rtype, ret_type, dim, num_samples, bind_pt, bind_cnt, rflags = struct.unpack_from("<IIIIIIII", buf, ro)
        resources.append({"name": read_cstr(buf, name_off), "type": rtype, "bind": bind_pt, "count": bind_cnt})
    cbuffers = []
    for i in range(cb_count):
        co = cb_off + i * 24
        name_off, var_count, var_off, size, cflags, ctype = struct.unpack_from("<IIIIII", buf, co)
        vars_out = []
        for j in range(var_count):
            # SM5 RDEF variable descriptor is 40 bytes (SM4 is 24 bytes)
            stride = 40 if major >= 5 else 24
            vo = var_off + j * stride
            vname_off, start_off, vlen, vflags, vtype_off, def_off = struct.unpack_from("<IIIIII", buf, vo)
            tclass, ttype, rows, cols = struct.unpack_from("<HHHH", buf, vtype_off)
            vars_out.append({
                "name": read_cstr(buf, vname_off),
                "offset": start_off,
                "size": vlen,
                "shape": f"{rows}x{cols}",
                "type": ttype,
            })
        cbuffers.append({"name": read_cstr(buf, name_off), "size": size, "vars": vars_out})
    return {"version": f"{major}.{minor}", "type": prog_type, "resources": resources, "cbuffers": cbuffers}


def parse_sig(buf: bytes) -> list[dict]:
    cnt, off = struct.unpack_from("<II", buf, 0)
    out = []
    for i in range(cnt):
        so = off + i * 24
        name_off, sem_idx, sys_val, comp_type, reg, mask, rw_mask = struct.unpack_from("<IIIIIBB", buf, so)
        out.append({"semantic": f"{read_cstr(buf, name_off)}{sem_idx}", "reg": reg, "mask": f"{mask:04b}"})
    return out


def format_operand(tokens: list[int], idx: int, n: int) -> tuple[str, int]:
    t0 = tokens[idx]
    idx += 1
    num_comps = t0 & 0x3
    sel_mode = (t0 >> 2) & 0x3
    reg_type = (t0 >> 12) & 0xFF
    index_dim = (t0 >> 20) & 0x3
    extended = (t0 >> 31) & 0x1

    neg = False
    abs_mod = False
    while extended:
        ext = tokens[idx]
        idx += 1
        etype = ext & 0x3F
        if etype == 1:
            neg = bool((ext >> 6) & 1)
            abs_mod = bool((ext >> 7) & 1)
        extended = (ext >> 31) & 0x1

    swz_str = ""
    if num_comps == 2:  # 4-component
        if sel_mode == 0:  # mask
            m = (t0 >> 4) & 0xF
            swz_str = "." + "".join(SWZ[k] for k in range(4) if m & (1 << k))
        elif sel_mode == 1:  # swizzle
            s = (t0 >> 4) & 0xFF
            swz_str = "." + "".join(SWZ[(s >> (2 * k)) & 3] for k in range(4))
        elif sel_mode == 2:  # scalar
            swz_str = "." + SWZ[(t0 >> 4) & 3]

    if reg_type == 4:  # IMM32
        cnt = 1 if num_comps == 1 else 4
        vals = []
        for _ in range(cnt):
            raw = tokens[idx]
            idx += 1
            fval = struct.unpack("<f", struct.pack("<I", raw))[0]
            if abs(fval) > 1e-6 and abs(fval) < 1e7 or raw == 0:
                vals.append(f"{fval:.5g}")
            else:
                vals.append(f"0x{raw:x}")
        s = f"l({', '.join(vals)})"
        return (f"-{s}" if neg else s), idx

    indices = []
    for _ in range(index_dim):
        rep = (t0 >> (22 + 3 * len(indices))) & 0x7
        if rep == 0:
            indices.append(str(tokens[idx]))
            idx += 1
        elif rep == 1:
            indices.append(str(struct.unpack("<Q", struct.pack("<II", tokens[idx], tokens[idx + 1]))[0]))
            idx += 2
        else:
            rel_s, idx = format_operand(tokens, idx, n)
            if rep == 2:
                indices.append(rel_s)
            else:
                off_val = tokens[idx]
                idx += 1
                indices.append(f"{off_val}+{rel_s}")

    base = REG_NAMES.get(reg_type, f"reg{reg_type}")
    if reg_type == 8 and len(indices) == 2:
        name = f"cb{indices[0]}[{indices[1]}]"
    elif indices:
        name = f"{base}{indices[0]}" + (f"[{','.join(indices[1:])}]" if len(indices) > 1 else "")
    else:
        name = base

    out = f"{name}{swz_str}"
    if abs_mod:
        out = f"|{out}|"
    if neg:
        out = f"-{out}"
    return out, idx


def disasm_shex(buf: bytes, max_ins: int = 220) -> list[str]:
    ver, length_dwords = struct.unpack_from("<II", buf, 0)
    prog_type = (ver >> 16) & 0xFFFF
    major = (ver >> 4) & 0xF
    minor = ver & 0xF
    kind = {0: "ps", 1: "vs", 2: "gs", 3: "hs", 4: "ds", 5: "cs"}.get(prog_type, f"t{prog_type}")
    lines = [f"{kind}_{major}_{minor}"]
    tokens = list(struct.unpack_from(f"<{length_dwords - 2}I", buf, 8))
    i = 0
    n = len(tokens)
    while i < n and len(lines) <= max_ins:
        op_tok = tokens[i]
        opcode = op_tok & 0x7FF
        op_len = (op_tok >> 24) & 0x7F
        extended = (op_tok >> 31) & 0x1
        if opcode == 53:  # customdata
            cd_len = tokens[i + 1]
            i += cd_len
            continue
        if op_len == 0:
            break
        end = min(n, i + op_len)
        name = OPCODES.get(opcode, f"op_{opcode}")
        if (op_tok >> 13) & 1 and opcode not in (31, 3, 8, 63, 5, 88, 89, 90, 95, 96, 97, 98, 99, 100, 101, 102, 103, 104, 106):
            name += "_sat"
        j = i + 1
        while extended and j < end:
            ext = tokens[j]
            j += 1
            extended = (ext >> 31) & 0x1
        if name.startswith("dcl_"):
            # Skip raw dcl details to keep listing compact
            lines.append(f"  {name} ...")
        elif name in ("if", "breakc", "continuec", "retc", "discard"):
            mod = "_nz" if ((op_tok >> 18) & 1) else "_z"
            ops = []
            while j < end:
                s, j = format_operand(tokens, j, end)
                ops.append(s)
            lines.append(f"  {name}{mod} {', '.join(ops)}")
        else:
            ops = []
            while j < end:
                try:
                    s, j = format_operand(tokens, j, end)
                    ops.append(s)
                except Exception:
                    ops.append(f"<tok@{j}>")
                    break
            lines.append(f"  {name} {', '.join(ops)}")
        i = end
    if i < n:
        lines.append(f"  ... ({n - i} trailing dwords truncated)")
    return lines


def disassemble_dxbc(dxbc: bytes, max_ins: int = 220) -> str:
    chunks = parse_chunks(dxbc)
    out = []
    if "RDEF" in chunks:
        rdef = parse_rdef(chunks["RDEF"])
        out.append(f"RDEF v{rdef['version']} resources={[(r['name'], r['bind']) for r in rdef['resources']]}")
        for cb in rdef["cbuffers"]:
            if cb["vars"]:
                vs = ", ".join(f"{v['name']}@{v['offset']}({v['shape']})" for v in cb["vars"])
                out.append(f"  cb {cb['name']} ({cb['size']}B): {vs}")
    if "ISGN" in chunks:
        out.append("ISGN: " + ", ".join(f"v{x['reg']}:{x['semantic']}({x['mask']})" for x in parse_sig(chunks["ISGN"])))
    if "OSGN" in chunks:
        out.append("OSGN: " + ", ".join(f"o{x['reg']}:{x['semantic']}({x['mask']})" for x in parse_sig(chunks["OSGN"])))
    code_tag = "SHEX" if "SHEX" in chunks else ("SHDR" if "SHDR" in chunks else None)
    if code_tag:
        out.extend(disasm_shex(chunks[code_tag], max_ins=max_ins))
    return "\n".join(out)


def extract_dxbc_blobs(data: bytes) -> list[bytes]:
    out = []
    pos = 0
    while True:
        idx = data.find(b"DXBC", pos)
        if idx < 0 or idx + 28 > len(data):
            break
        size = struct.unpack_from("<I", data, idx + 24)[0]
        if 32 <= size <= len(data) - idx:
            out.append(data[idx : idx + size])
            pos = idx + size
        else:
            pos = idx + 4
    return out


if __name__ == "__main__":
    p = pathlib.Path(sys.argv[1])
    blobs = extract_dxbc_blobs(p.read_bytes())
    for i, b in enumerate(blobs):
        print(f"=== DXBC #{i} ({len(b)}B) ===")
        print(disassemble_dxbc(b))
