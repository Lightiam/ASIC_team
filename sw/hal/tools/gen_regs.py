#!/usr/bin/env python3
"""Generate nce_regs.h from the CSR RTL.

The register map lives in exactly one place -- the SystemVerilog that decodes
it. This script reads that file and emits the C header, so software can never
describe a register the hardware does not implement.

Usage:  python3 sw/hal/tools/gen_regs.py <path-to-nce_axi_csr_backend.sv> <out.h> \
            [path-to-lr_host_if_integrated.v]

With the optional host-interface RTL, the header also describes the
nce_axi_host_if_top register space (host IRQ/DMA/peripheral-divider
registers), parsed from that RTL -- never hand-edited. Without it, the
output is byte-identical to the historical CSR-only header.
"""
import re, sys, io

def main(rtl_path, out_path, host_path=None):
    src = io.open(rtl_path, encoding="utf-8", errors="replace").read()

    regs = [(n[5:], int(v.replace("_", ""), 16)) for n, v in
            re.findall(r"localparam logic \[31:0\] (ADDR_[A-Z0-9_]+)\s*=\s*32'h([0-9A-F_]+)", src)]
    devid  = re.search(r"DEVICE_ID_VALUE\s*=\s*32'h([0-9A-F_]+)", src).group(1).replace("_", "")
    verval = re.search(r"VERSION_VALUE\s*=\s*32'h([0-9A-F_]+)", src).group(1).replace("_", "")

    # Writable set = every address the write-accept decoder does not reject.
    m = re.search(r"if \(write_addr_i\[1:0\] != 2'b00\).*?endcase", src, re.S)
    writable = set(re.findall(r"(ADDR_[A-Z0-9_]+)", m.group(0))) if m else set()

    host_regs, regions = [], {}
    if host_path:
        hsrc = io.open(host_path, encoding="utf-8", errors="replace").read()
        host_regs = [(n, int(v, 16)) for n, v in re.findall(
            r"localparam \[11:0\] (A_[A-Z_]+)\s*=\s*12'h([0-9A-Fa-f]+)", hsrc)]
        host_regs += [(n, int(v, 16)) for n, v in re.findall(
            r"localparam \[11:0\] (P_[A-Z0-9_]+)\s*=\s*12'h([0-9A-Fa-f]+)", hsrc)]
        regions = {n: int(v, 16) for n, v in re.findall(
            r"localparam \[3:0\] REGION_([A-Z]+)\s*=\s*4'h([0-9A-Fa-f])", hsrc)}
        # DMA channel offsets are case labels in the RTL decode; verify
        # each documented offset still exists there before emitting it.
        for off in (0x00, 0x04, 0x08, 0x0C, 0x10):
            assert ("6'h%02X" % off) in hsrc, "DMA offset %02x not in RTL" % off
        assert host_regs and regions, "host RTL parse failed"

    span = max(a for _, a in regs) + 4
    ascii_id = "".join(chr((int(devid, 16) >> s) & 0xFF) for s in (24, 16, 8, 0))

    o = []
    o.append("// " + "=" * 75)
    o.append("// nce_regs.h -- NCE AXI4-Lite control/status register map")
    o.append("//")
    o.append("// GENERATED FROM RTL. Do not hand-edit.")
    o.append("//   source : rtl/bus/nce_axi_csr_backend.sv")
    o.append("//   tool   : sw/hal/tools/gen_regs.py")
    o.append("//")
    o.append("// Interface reality, because it is easy to assume otherwise:")
    o.append("//   * AXI4-Lite, 32-bit address. There is no PCIe in this design")
    o.append("//     (docs/spec/ARCHITECTURE.md defers it), so there is no BAR and no")
    o.append("//     fixed physical base. The base is wherever the integrator maps the")
    o.append("//     slave, which is why it is a constructor argument, not a constant.")
    if host_path:
        o.append("//   * CSR offsets span 0x000..0x%03X from the slave base (legacy" % (span - 4))
        o.append("//     window) and are aliased at NCE_HOST_ACCEL_BASE+offset.")
        o.append("//     Host/DMA/peripheral registers exist ONLY at their region")
        o.append("//     bases below (nce_axi_host_if_top); the legacy window does")
        o.append("//     not decode them. The integrator must map a window covering")
        o.append("//     NCE_HOST_PERIPH_BASE or the host space is unreachable.")
    else:
        o.append("//   * The entire file spans 0x000..0x%03X. No paged subsystem windows." % (span - 4))
    o.append("//   * Writes must be 32-bit aligned and use a full byte strobe.")
    o.append("//   * There are no thermal, laser, HBM or ECC registers. Those blocks")
    o.append("//     do not exist in this RTL.")
    o.append("// " + "=" * 75)
    o.append("")
    o.append("#pragma once")
    o.append("")
    o.append("#include <stdint.h>")
    o.append("")
    o.append("/* Identity. DEVICE_ID reads ASCII %r. */" % ascii_id)
    o.append("#define NCE_DEVICE_ID_VALUE   0x%sU" % devid)
    o.append("#define NCE_VERSION_VALUE     0x%sU" % verval)
    o.append("#define NCE_REG_SPAN_BYTES    0x%03XU" % span)
    o.append("")
    o.append("/* Offsets in bytes from the slave base. RW = accepted by the write")
    o.append("   decoder; RO = reads back, writes are rejected with an error. */")
    for n, a in regs:
        o.append("#define NCE_REG_%-22s 0x%03XU   /* %s */" %
                 (n, a, "RW" if ("ADDR_" + n) in writable else "RO"))
    if host_path:
        o.append("")
        o.append("/* Host-interface space (nce_axi_host_if_top only), generated")
        o.append("   from rtl/host_if/lr_host_if_integrated.v. Absolute offsets")
        o.append("   from the same slave base as the CSR offsets above. */")
        for name in ("ACCEL", "DMA", "PERIPH"):
            o.append("#define NCE_HOST_%-22s 0x%08XU" % (name + "_BASE", regions[name] << 28))
        pretty = {"A_IRQ_ST": "IRQ_STATUS", "A_IRQ_EN": "IRQ_ENABLE",
                  "A_SCRATCH": "SCRATCH", "A_HCTRL": "HOST_CTRL",
                  "A_HSTATUS": "HOST_STATUS"}
        for n, a in host_regs:
            if n in pretty:
                o.append("#define NCE_HOST_%-22s 0x%08XU" % (pretty[n], (regions["ACCEL"] << 28) + a))
            elif n.startswith("P_"):
                o.append("#define NCE_HOST_%-22s 0x%08XU" % (n[2:], (regions["PERIPH"] << 28) + a))
        o.append("#define NCE_HOST_DMA_CH_STRIDE          0x40U")
        for n, a in (("SRC_ADDR", 0x00), ("DST_ADDR", 0x04), ("LEN_WORDS", 0x08),
                     ("CTRL", 0x0C), ("STATUS", 0x10)):
            o.append("#define NCE_HOST_DMA_%-19s 0x%02XU   /* + ch*NCE_HOST_DMA_CH_STRIDE */" % (n, a))
        o.append("/* IRQ_STATUS/IRQ_ENABLE bits: 0 accel done, 1 DMA ch0,")
        o.append("   2 DMA ch1, 3 error. HOST_STATUS: 0 busy, 1 done, 2 error")
        o.append("   (done/error W1C). HOST_CTRL: 0 IRQ master, 1 soft reset. */")
    o.append("")
    o.append("/* STATUS (0x%03X) bits, from the RTL read path: command handshake and" %
             dict(regs)["STATUS"])
    o.append("   IEEE-754 exception flags. */")
    st = re.search(r"ADDR_STATUS: begin(.*?)\n\s*end", src, re.S)
    if st:
        for mm in re.finditer(r"read_data_o\[(\d+)(?::(\d+))?\]\s*=\s*(\w+)", st.group(1)):
            hi, lo, sig = mm.group(1), mm.group(2), mm.group(3)
            name = re.sub(r"_(i|q)$", "", sig).upper()
            if lo:
                o.append("#define %-40s %sU" % ("NCE_STATUS_" + name + "_SHIFT", lo))
                o.append("#define %-40s 0x%XU" % ("NCE_STATUS_" + name + "_MASK",
                                                  (1 << (int(hi) - int(lo) + 1)) - 1))
            else:
                o.append("#define %-40s (1U << %s)" % ("NCE_STATUS_" + name, hi))

    io.open(out_path, "w", encoding="utf-8", newline="\n").write("\n".join(o) + "\n")
    print("generated %s: %d registers, %d writable, DEVICE_ID=0x%s (%r)%s" %
          (out_path, len(regs), len(writable & {"ADDR_" + n for n, _ in regs}), devid, ascii_id,
           ", +%d host registers" % len(host_regs) if host_path else ""))

if __name__ == "__main__":
    main(sys.argv[1], sys.argv[2], sys.argv[3] if len(sys.argv) > 3 else None)
