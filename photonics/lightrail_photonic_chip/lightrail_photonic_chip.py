#!/usr/bin/env python3
"""
LightRail Photonic Chip — parametric layout + GDSII + render.

Technology first: generic abstract layers and geometry targets only.
Foundry / packaging / driver are selected against this spec, in that
order of priority. No foundry, PDK, or process name appears in the
layout, layer map, or labels.

Baseline (locked decisions): 1550 nm, 2 lanes/direction (2x200G PAM-4
target, 4x100G fallback is a re-parameterisation), both directions on one
PIC between Die A (west) and Die B (east), 127 um fibre facet pitch.
This is a design scaffold, NOT fab-ready: no foundry DRC/LVS, no measured
Vpi / loss / bandwidth / BER, detector is a hybrid interface (TFLN has no
native photodiode), RF termination / heater / bias are interface geometry
to be qualified against the chosen foundry kit.

Outputs: .gds (pure-Python GDSII writer, 1 nm database unit),
_render.png (drawn from the exact polygon list written to GDS),
_manifest.json, _spec.md
"""
from __future__ import annotations
import json, math, struct
from pathlib import Path

# ---- generic abstract layer map (remap wholesale to the chosen foundry kit) ----
LAYERS = {  # name: (layer, datatype, render colour, alpha, zorder)
    "WG":      (1, 0, "#22d3ee", 1.00, 6),   # TFLN ridge waveguide
    "SLAB":    (2, 0, "#155e75", 0.35, 1),   # slab / etch keep region
    "RF":      (3, 0, "#f59e0b", 0.95, 5),   # travelling-wave electrodes
    "DC":      (4, 0, "#a78bfa", 0.90, 4),   # bias / heater feeds
    "HEATER":  (5, 0, "#f472b6", 0.90, 7),   # thermal phase trim
    "TERM":    (6, 0, "#ef4444", 0.95, 7),   # RF termination interface
    "PAD":     (7, 0, "#facc15", 1.00, 8),   # probe / bond pads
    "MON":     (8, 0, "#34d399", 0.90, 6),   # monitor tap waveguide
    "KEEPOUT": (9, 0, "#475569", 0.55, 2),   # die frame / keep-out
    "ALIGN":   (10, 0, "#e2e8f0", 1.00, 9),  # alignment marks
    "TEXT":    (11, 0, "#e2e8f0", 1.00, 10),
}

# ---- spec parameters (um unless noted) ----
P = dict(
    wavelength_nm=1550, lanes_per_direction=2, directions=2,
    phase_length=8000.0,          # MZM interaction length (target)
    vpi_l_target_v_cm=1.8,        # TARGET only -> Vpi analytic 2.25 V
    arm_sep=30.0, wg_w=1.2, gap=5.0, sig_w=10.0, gnd_w=30.0,
    channel_pitch=300.0, split_len=200.0, fanout_len=900.0,
    taper_len=350.0, facet_pitch=127.0, pad=70.0, pad_pitch=110.0,
    margin=300.0,
)
# x stations
X0 = 0.0
X_TAPER = P["taper_len"]                       # facet taper ends
X_FAN = X_TAPER + P["fanout_len"]              # fan-out ends / split starts
X_ARM = X_FAN + P["split_len"]                 # arms + electrodes start
X_ARM_END = X_ARM + P["phase_length"]
X_COMB = X_ARM_END + P["split_len"]
X_FAN2 = X_COMB + P["fanout_len"]
X_END = X_FAN2 + P["taper_len"]
CHAN_Y = {"AB0": 150.0, "AB1": 450.0, "BA0": -150.0, "BA1": -450.0}
FACET_Y = {"BA1": -190.5, "BA0": -63.5, "AB0": 63.5, "AB1": 190.5}  # 127 pitch
DIE = (-P["margin"], -800.0, X_END + P["margin"], 800.0)

polys: list[tuple[str, list[tuple[float, float]]]] = []
labels: list[tuple[str, float, float]] = []

def rect(layer, x0, y0, x1, y1):
    polys.append((layer, [(x0, y0), (x1, y0), (x1, y1), (x0, y1)]))

def ribbon(layer, pts, width):
    left, right = [], []
    for i, (x, y) in enumerate(pts):
        x0, y0 = pts[max(i - 1, 0)]; x1, y1 = pts[min(i + 1, len(pts) - 1)]
        dx, dy = x1 - x0, y1 - y0; n = math.hypot(dx, dy) or 1.0
        nx, ny = -dy / n * width / 2, dx / n * width / 2
        left.append((x + nx, y + ny)); right.append((x - nx, y - ny))
    polys.append((layer, left + right[::-1]))

def sbend(layer, x0, y0, x1, y1, width, n=41):
    ribbon(layer, [(x0 + (x1 - x0) * t,
                    y0 + (y1 - y0) * (1 - math.cos(math.pi * t)) / 2)
                   for t in (i / (n - 1) for i in range(n))], width)

def taper(x0, x1, y, w0, w1):
    polys.append(("WG", [(x0, y - w0 / 2), (x1, y - w1 / 2),
                         (x1, y + w1 / 2), (x0, y + w0 / 2)]))

def pad(cx, cy, name):
    h = P["pad"] / 2
    rect("PAD", cx - h, cy - h, cx + h, cy + h)
    labels.append((name, cx, cy))

def channel(name):
    """One MZM. AB: west->east. BA: east->west (drawn mirrored in x)."""
    y = CHAN_Y[name]; fy = FACET_Y[name]; ab = name.startswith("AB")
    sgn = 1 if ab else -1
    # map local u (0=source facet .. X_END=dest facet) to die x
    def X(u): return u if ab else X_END - u
    def R(layer, u0, y0, u1, y1):  # rect in local coords
        xa, xb = sorted((X(u0), X(u1))); rect(layer, xa, y0, xb, y1)
    half = P["arm_sep"] / 2; w = P["wg_w"]
    # slab keep region under the channel
    R("SLAB", X_FAN - 60, y - 130, X_COMB + 60, y + 130)
    # facet taper + fan-out (source and destination)
    taper(min(X(0), X(X_TAPER)), max(X(0), X(X_TAPER)), fy,
          0.4 if ab else w, w if ab else 0.4)
    sbend("WG", X(X_TAPER), fy, X(X_FAN), y, w)
    sbend("WG", X(X_COMB), y, X(X_FAN2), fy, w)
    taper(min(X(X_FAN2), X(X_END)), max(X(X_FAN2), X(X_END)), fy,
          w if ab else 0.4, 0.4 if ab else w)
    # Y-split, arms, Y-combine
    for s in (+1, -1):
        sbend("WG", X(X_FAN), y, X(X_ARM), y + s * half, w)
        R("WG", X_ARM, y + s * half - w / 2, X_ARM_END, y + s * half + w / 2)
        sbend("WG", X(X_ARM_END), y + s * half, X(X_COMB), y, w)
    # GSG travelling-wave electrodes (push-pull, signal between arms)
    R("RF", X_ARM, y - P["sig_w"] / 2, X_ARM_END, y + P["sig_w"] / 2)
    g_in = half + w / 2 + P["gap"]
    for s in (+1, -1):
        y0, y1 = sorted((y + s * g_in, y + s * (g_in + P["gnd_w"])))
        R("RF", X_ARM, y0, X_ARM_END, y1)
    # RF GSG pads at driver (source) end, north row of the channel
    py = y + (120 if y > 0 else -120)
    for i, nm in enumerate(("G", "S", "G")):
        px = X(X_ARM + 250 + i * P["pad_pitch"])
        pad(px, py, nm)
        tgt = y if nm == "S" else y + g_in + P["gnd_w"] / 2
        rect("DC", px - 6, min(tgt, py), px + 6, max(tgt, py))
    # RF termination interface at far end of electrodes
    tx = X(X_ARM_END - 120)
    rect("TERM", tx - 25, y - 55, tx + 25, y + 55)
    labels.append(("TERM", tx, y))
    # DC bias pad + feed to south ground; heater over north arm near output
    bx = X(X_ARM_END - 450); pad(bx, py, "DC")
    rect("DC", bx - 6, min(y - g_in, py), bx + 6, max(y - g_in, py))
    hx0, hx1 = X_ARM_END - 1400, X_ARM_END - 700
    R("HEATER", hx0, y + half - 4, hx1, y + half + 4)
    hpx = X((hx0 + hx1) / 2); pad(hpx, py, "HTR")
    rect("DC", hpx - 6, min(y + half, py), hpx + 6, max(y + half, py))
    # monitor tap: parallel coupler stub off destination fan-out, to edge pad
    mu = X_COMB + 80
    sbend("MON", X(mu), y + 18, X(mu + 420), y + (95 if y > 0 else -95), 1.0)
    mpx = X(mu + 480); pad(mpx, y + (95 if y > 0 else -95), "MON")
    labels.append((name, X_END / 2, y))

for nm in ("AB0", "AB1", "BA0", "BA1"):
    channel(nm)

# die frame, dicing street, alignment marks, test waveguide (cutback stub)
x0, y0, x1, y1 = DIE; t = 12.0
for a, b, c, d in [(x0, y0, x1, y0 + t), (x0, y1 - t, x1, y1),
                   (x0, y0, x0 + t, y1), (x1 - t, y0, x1, y1)]:
    rect("KEEPOUT", a, b, c, d)
for cx, cy in [(x0 + 110, y0 + 110), (x1 - 110, y0 + 110),
               (x0 + 110, y1 - 110), (x1 - 110, y1 - 110)]:
    rect("ALIGN", cx - 45, cy - 6, cx + 45, cy + 6)
    rect("ALIGN", cx - 6, cy - 45, cx + 6, cy + 45)
sbend("WG", 400, -690, X_END - 400, -690, P["wg_w"], n=2)  # test waveguide
labels += [("TEST_WG", X_END / 2, -640), ("DIE_A_SIDE", 120, 0),
           ("DIE_B_SIDE", X_END - 120, 0),
           ("LIGHTRAIL_PHOTONIC_CHIP_NOT_FAB_READY", X_END / 2, y1 - 70)]

# ---------------- GDSII writer (1 nm db unit, coords in um here) --------
def rec(rtype, dtype, data=b""):
    return struct.pack(">HH", len(data) + 4, (rtype << 8) | dtype) + data

def gds_ints(vals): return b"".join(struct.pack(">i", v) for v in vals)
def gds_str(s):
    b = s.encode("ascii"); return b + (b"\x00" if len(b) % 2 else b"")
def gds_real8(v):  # excess-64
    if v == 0: return b"\x00" * 8
    sign = 0x80 if v < 0 else 0; v = abs(v); exp = 0
    while v >= 1: v /= 16; exp += 1
    while v < 1 / 16: v *= 16; exp -= 1
    mant = int(round(v * (1 << 56)))
    if mant >> 56: mant >>= 4; exp += 1
    return bytes([sign | (exp + 64)]) + mant.to_bytes(7, "big")

def write_gds(path):
    out = [rec(0x00, 2, struct.pack(">h", 600)),                      # HEADER
           rec(0x01, 2, struct.pack(">12h", 2026, 12, 17, 0, 0, 0,
                                    2026, 12, 17, 0, 0, 0)),          # BGNLIB
           rec(0x02, 6, gds_str("LIGHTRAIL_PHOTONIC_CHIP")),                         # LIBNAME
           rec(0x03, 5, gds_real8(1e-6) + gds_real8(1e-9)),           # UNITS um/nm
           rec(0x05, 2, struct.pack(">12h", 2026, 12, 17, 0, 0, 0,
                                    2026, 12, 17, 0, 0, 0)),          # BGNSTR
           rec(0x06, 6, gds_str("lightrail_photonic_chip"))]         # STRNAME
    for layer, pts in polys:
        lay, dt = LAYERS[layer][0], LAYERS[layer][1]
        xy = []
        for x, y in pts + [pts[0]]:
            xy += [int(round(x * 1000)), int(round(y * 1000))]
        out += [rec(0x08, 0), rec(0x0D, 2, struct.pack(">h", lay)),
                rec(0x0E, 2, struct.pack(">h", dt)),
                rec(0x10, 3, gds_ints(xy)), rec(0x11, 0)]
    lay, dt = LAYERS["TEXT"][0], LAYERS["TEXT"][1]
    for txt, x, y in labels:
        out += [rec(0x0C, 0), rec(0x0D, 2, struct.pack(">h", lay)),
                rec(0x0E, 2, struct.pack(">h", dt)),
                rec(0x10, 3, gds_ints([int(round(x * 1000)),
                                       int(round(y * 1000))])),
                rec(0x19, 6, gds_str(txt)), rec(0x11, 0)]
    out += [rec(0x07, 0), rec(0x04, 0)]                               # ENDSTR/ENDLIB
    Path(path).write_bytes(b"".join(out))

# ---------------- render from the same polygon list ---------------------
def render(path):
    import matplotlib
    matplotlib.use("Agg")
    import matplotlib.pyplot as plt
    from matplotlib.patches import Polygon as MplPoly, FancyArrow
    fig = plt.figure(figsize=(16, 7.2), facecolor="#0b1220")
    ax = fig.add_axes([0.035, 0.30, 0.93, 0.60]); ax.set_facecolor("#0b1220")
    for layer, pts in polys:
        _, _, col, alpha, z = LAYERS[layer]
        ax.add_patch(MplPoly(pts, closed=True, facecolor=col,
                             edgecolor=col if layer in ("WG","MON") else "none",
                             linewidth=1.6 if layer in ("WG","MON") else 0,
                             alpha=alpha, zorder=z))
    for txt, x, y in labels:
        if txt in ("G", "S", "DC", "HTR", "MON", "TERM"):
            ax.text(x, y, txt, color="#111827", fontsize=4.6, ha="center",
                    va="center", weight="bold", zorder=12)
    for nm, y in CHAN_Y.items():
        ab = nm.startswith("AB")
        ax.annotate("", xy=(X_END - 500 if ab else 500, y),
                    xytext=(X_END - 1500 if ab else 1500, y),
                    arrowprops=dict(arrowstyle="->", color="white", lw=1.4))
        ax.text(X_END / 2, y + 62, nm, color="white", fontsize=10,
                ha="center", weight="bold")
    ax.text(60, 0, "DIE A\nside", color="white", fontsize=11, ha="left",
            va="center", weight="bold")
    ax.text(X_END - 60, 0, "DIE B\nside", color="white", fontsize=11,
            ha="right", va="center", weight="bold")
    ax.set_xlim(DIE[0] - 100, DIE[2] + 100); ax.set_ylim(DIE[1] - 60, DIE[3] + 60)
    ax.set_aspect("equal"); ax.axis("off")
    ax.set_title("LightRail Photonic Chip — 2 lanes/direction, "
                 "1550 nm, 127 µm facet pitch  (design scaffold, NOT fab-ready)",
                 color="white", fontsize=14, weight="bold", pad=12)
    # zoom inset: Y-split + GSG electrodes of AB0
    axz = fig.add_axes([0.035, 0.04, 0.56, 0.22]); axz.set_facecolor("#0b1220")
    for layer, pts in polys:
        _, _, col, alpha, z = LAYERS[layer]
        axz.add_patch(MplPoly(pts, closed=True, facecolor=col,
                              edgecolor=col if layer in ("WG","MON") else "none",
                              linewidth=2.2 if layer in ("WG","MON") else 0,
                              alpha=alpha, zorder=z))
    axz.set_xlim(700, X_ARM + 2300); axz.set_ylim(-10, 330)
    axz.set_aspect("equal"); axz.axis("off")
    axz.set_title("Zoom: facet fan-out → Y-split → push-pull GSG electrodes (AB0)",
                  color="#cbd5e1", fontsize=10, loc="left")
    for sp in axz.spines.values(): sp.set_color("#334155")
    # legend / spec box
    names = [("WG", "waveguide"), ("RF", "GSG electrodes"), ("PAD", "pads"),
             ("DC", "bias/heater feed"), ("HEATER", "phase trim"),
             ("TERM", "RF termination"), ("MON", "monitor tap"),
             ("SLAB", "slab keep-out")]
    lx = 0.625
    fig.text(lx, 0.248, "Generic layers — remap to the chosen foundry kit",
             color="white", fontsize=10, weight="bold")
    for i, (k, desc) in enumerate(names):
        yy = 0.222 - i * 0.019
        fig.patches.append(plt.Rectangle((lx, yy), 0.018, 0.014,
                           transform=fig.transFigure, facecolor=LAYERS[k][2],
                           edgecolor="none", figure=fig))
        fig.text(lx + 0.024, yy, f"{k}  {desc}", color="#cbd5e1", fontsize=8.5)
    fig.text(lx, 0.012,
             f"Die {(DIE[2]-DIE[0])/1000:.1f} × {(DIE[3]-DIE[1])/1000:.1f} mm · "
             f"MZM phase {P['phase_length']/1000:.0f} mm · "
             f"Vπ≈{P['vpi_l_target_v_cm']/(P['phase_length']/1e4):.2f} V analytic (target)\n"
             "Technology first, foundry after. Detector = hybrid interface.\n"
             "Gate: foundry DRC/LVS + measured Vπ/loss/BW/BER.",
             color="#94a3b8", fontsize=8.5)
    fig.savefig(path, dpi=200, facecolor=fig.get_facecolor())
    plt.close(fig)

if __name__ == "__main__":
    here = Path(__file__).parent
    gds = here / "lightrail_photonic_chip.gds"
    png = here / "lightrail_photonic_chip_render.png"
    write_gds(gds); render(png)
    from collections import Counter
    manifest = {
        "status": "LIGHTRAIL PHOTONIC CHIP DESIGN SCAFFOLD - NOT FAB-READY",
        "name": "LightRail Photonic Chip",
        "spec": P, "die_um": DIE,
        "die_mm": [(DIE[2] - DIE[0]) / 1000, (DIE[3] - DIE[1]) / 1000],
        "x_stations_um": dict(taper=X_TAPER, fanout=X_FAN, arm=X_ARM,
                              arm_end=X_ARM_END, combine=X_COMB, end=X_END),
        "channels_y_um": CHAN_Y, "facet_y_um_127pitch": FACET_Y,
        "layers_generic": {k: v[:2] for k, v in LAYERS.items()},
        "polygon_count": len(polys),
        "polygons_per_layer": dict(Counter(l for l, _ in polys)),
        "label_count": len(labels),
        "analytic_only": {"vpi_v": P["vpi_l_target_v_cm"] / (P["phase_length"] / 1e4),
                          "note": "from TARGET Vpi*L; not measured"},
        "open_gates": ["foundry kit layer remap + DRC/LVS",
                       "edge-coupler / fibre-attach design + loss budget measured",
                       "driver/PHY selection against boundary timing spec",
                       "hybrid detector + monitor calibration",
                       "RF termination / bias / heater qualification",
                       "packaging quote within budget envelope",
                       "measured Vpi, insertion loss, bandwidth, BER"],
    }
    (here / "lightrail_photonic_chip_manifest.json").write_text(
        json.dumps(manifest, indent=2) + "\n")
    print(gds, gds.stat().st_size, "bytes;", len(polys), "polygons;",
          len(labels), "labels")
    print(png, png.stat().st_size, "bytes")
    print("die mm", manifest["die_mm"])
