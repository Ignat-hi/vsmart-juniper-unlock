#!/usr/bin/env python3
"""Find code xrefs to string addresses in the unpacked ABL PE32 image (AArch64)."""
import sys
import struct
from capstone import Cs, CS_ARCH_ARM64, CS_MODE_ARM
from capstone.arm64 import ARM64_OP_IMM, ARM64_OP_REG

TARGETS = {
    0x5281c: "permission denied, auth needed.",
    0x52894: "vsm unlock",
    0x526c0: "unlock bootloader, force to use vsm lock",
    0x52acc: "IsAllowUnlock is %d",
    0x52009: "flashing unlock",
    0x51fe6: "flashing get_unlock_ability",
    0x54ada: "oeminfo",
    0x54ae2: "oeminfo_read",
    0x5374a: "Unable to Update DevInfo",
    0x538c2: "Device unlocked: %a",
    0x538d6: "Device critical unlocked: %a",
    0x526b6: "unlocked!",
    0x53764: "get_unlock_ability: %d",
    0x54352: "Device unlocked/critical_unlocked on AVB %d",
}


def main():
    path = sys.argv[1] if len(sys.argv) > 1 else "firmware/abl_unpacked2/003_pe32.bin"
    d = open(path, "rb").read()
    text_off, text_va, text_size = 0x1000, 0x1000, 0x56000
    code = d[text_off:text_off + text_size]
    md = Cs(CS_ARCH_ARM64, CS_MODE_ARM)
    md.detail = True
    insns = []
    for ins in md.disasm(code, text_va):
        insns.append(ins)
    print(f"disassembled {len(insns)} insns", file=sys.stderr)
    # map target pages
    tgt_pages = {}
    for a in TARGETS:
        tgt_pages.setdefault(a & ~0xFFF, []).append(a)
    hits = []
    for i, ins in enumerate(insns):
        if ins.mnemonic != "adrp":
            continue
        # adrp xN, page
        ops = ins.operands
        if len(ops) < 2 or ops[1].type != ARM64_OP_IMM:
            continue
        page = ops[1].imm
        if page not in tgt_pages:
            continue
        reg = ins.reg_name(ops[0].reg)
        # look ahead a few insns for add reg, reg, #imm
        for j in range(i + 1, min(i + 8, len(insns))):
            n = insns[j]
            if n.mnemonic == "add" and len(n.operands) == 3 and n.operands[0].type == ARM64_OP_REG and \
               n.operands[1].type == ARM64_OP_REG and n.reg_name(n.operands[1].reg) == reg and \
               n.operands[2].type == ARM64_OP_IMM:
                addr = page + n.operands[2].imm
                if addr in TARGETS:
                    hits.append((ins.address, addr, TARGETS[addr], reg))
        # also if page itself equals target page & =? no
    for h in hits:
        print(f"xref @ {h[0]:#x} -> {h[1]:#x} {h[2]!r} (reg {h[3]})")
    # direct literal references (ldr xN, #imm) to addresses
    lit = []
    for ins in insns:
        if ins.mnemonic == "ldr" and len(ins.operands) >= 2 and ins.operands[1].type == ARM64_OP_IMM:
            a = ins.operands[1].imm
            if a in TARGETS:
                lit.append((ins.address, a, TARGETS[a]))
    for h in lit:
        print(f"ldr-lit @ {h[0]:#x} -> {h[1]:#x} {h[2]!r}")


if __name__ == "__main__":
    main()
