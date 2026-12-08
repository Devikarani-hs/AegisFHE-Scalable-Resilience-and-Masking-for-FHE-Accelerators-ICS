import pathlib
import numpy as np
import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt
from matplotlib.patches import FancyBboxPatch, FancyArrowPatch

OUT = pathlib.Path("final_results/figures")
OUT.mkdir(parents=True, exist_ok=True)

# Clean ACM/IEEE publication styling
plt.rcParams.update({
    "font.family": "sans-serif",
    "font.sans-serif": ["DejaVu Sans", "Helvetica", "Arial"],
    "mathtext.fontset": "dejavusans",
    "font.size": 8.8,
    "axes.labelsize": 9.0,
    "xtick.labelsize": 8.0,
    "ytick.labelsize": 8.0,
    "legend.fontsize": 6.8,
    "axes.spines.top": False,
    "axes.spines.right": False,
    "axes.linewidth": 0.9,
    "pdf.fonttype": 42,
    "ps.fonttype": 42,
})

LEGEND_KW = dict(
    frameon=True,
    framealpha=0.96,
    edgecolor="#CCCCCC",
    borderpad=0.35,
    handlelength=1.4,
    handletextpad=0.45,
    columnspacing=0.9,
    labelspacing=0.3,
)

def save_fig(fig, name):
    fig.savefig(OUT / f"{name}.png", dpi=300, bbox_inches="tight", pad_inches=0.05)
    fig.savefig(OUT / f"{name}.pdf", bbox_inches="tight", pad_inches=0.05)
    plt.close(fig)
    print(f"Generated: {OUT / name}.{{png,pdf}}")

def draw_box(ax, x, y, w, h, text, fc="#F0F4F8", ec="#2B4C7E", lw=1.1,
             fontsize=7.3, bold=False, tc="#111111", linespacing=1.22):
    # pad=0 ensures exact coordinate boundaries so arrows touch flush with zero gap
    box = FancyBboxPatch(
        (x, y), w, h, boxstyle="round,pad=0,rounding_size=0.06",
        facecolor=fc, edgecolor=ec, linewidth=lw
    )
    ax.add_patch(box)
    ax.text(
        x + w / 2, y + h / 2, text, ha="center", va="center",
        fontsize=fontsize, fontweight=("bold" if bold else "normal"),
        color=tc, linespacing=linespacing
    )

def draw_arrow(ax, x1, y1, x2, y2, color="#222222", lw=1.15, ls="-", rad=0.0):
    arr = FancyArrowPatch(
        (x1, y1), (x2, y2),
        arrowstyle="-|>,head_length=5,head_width=2.8",
        shrinkA=0, shrinkB=0,
        color=color, linewidth=lw, linestyle=ls,
        connectionstyle=f"arc3,rad={rad}",
        zorder=5
    )
    ax.add_patch(arr)

# ==============================================================================
# FIGURE 1: Unified System Architecture Block Diagram
# ==============================================================================
def make_fig1():
    fig, ax = plt.subplots(figsize=(10.4, 4.35))
    ax.set_xlim(0, 11.4)
    ax.set_ylim(0, 4.70)
    ax.axis("off")

    outer = FancyBboxPatch((0.12, 0.12), 11.16, 4.46,
                           boxstyle="round,pad=0,rounding_size=0.08",
                           facecolor="#FAFAFA", edgecolor="#666666",
                           linewidth=1.0, linestyle="--")
    ax.add_patch(outer)

    # Top row boxes
    draw_box(ax, 0.35, 2.95, 1.90, 1.40,
             "Host Command &\nDMA Ingress\n(cmd, ch0/ch1)\n[Gated on Lockout]",
             fc="#E8EEF5", ec="#2B4C7E", fontsize=7.4, bold=True)

    draw_box(ax, 2.75, 2.95, 3.85, 1.40,
             "FHE Execution Datapath\nNTT/INTT, Auto, CRB, DOM-Masked Mul\n+ Shadow DMR (* DONT_TOUCH *)\n(Scalar F1 or 4-Lane SIMD CraterLake)",
             fc="#E6F2FF", ec="#1D5B9B", fontsize=7.4, bold=True)

    draw_box(ax, 7.10, 3.05, 1.95, 1.20,
             "De Morgan\nDual-Rail Gate\nwr_en_p && !wr_en_n\n(0-Cycle Block)",
             fc="#FDECEC", ec="#B22222", fontsize=7.3, bold=True)

    draw_box(ax, 9.50, 2.95, 1.55, 1.40,
             "Scratchpad /\nRegister File\n& DMA Egress\n(Share Banks)",
             fc="#E8F5E9", ec="#2E7D32", fontsize=7.4, bold=True)

    # Middle row: Violation monitors (widened for comfortable text padding)
    draw_box(ax, 1.95, 1.80, 5.45, 0.78,
             "4-Class Cycle-Exact Violation Monitors  v[3:0]\nv[0]: FSM Legal  |  v[1]: Zq < 12289  |  v[2]: DMR Eq  |  v[3]: Write-Auth",
             fc="#FFF8E1", ec="#C77C00", fontsize=6.5, bold=True)

    # Bottom row: Trust Hypervisor
    hyp_bg = FancyBboxPatch((2.15, 0.30), 8.90, 1.15,
                            boxstyle="round,pad=0,rounding_size=0.06",
                            facecolor="#F3E8FF", edgecolor="#6A1B9A", linewidth=1.2)
    ax.add_patch(hyp_bg)
    ax.text(6.60, 1.29,
            "fhe_trust_hypervisor  (211–212 LUTs, 122 FFs, 0 DSPs  |  0.26% of CraterLake)",
            fontsize=7.4, fontweight="bold", color="#4A148C", ha="center", va="center")

    draw_box(ax, 2.35, 0.40, 2.60, 0.72,
             "Trust Score Engine\nT_max=63, d-=-4, d+=+1\nSticky Flags[3:0]",
             fc="#FFFFFF", ec="#6A1B9A", lw=0.95, fontsize=7.1)
    draw_box(ax, 5.30, 0.40, 2.60, 0.72,
             "Mode & Lockout FSM\nMode 0 -> Mode 1 (m*<=4)\nMode 2 Lockout (n_safe=6)",
             fc="#FFFFFF", ec="#6A1B9A", lw=0.95, fontsize=7.1)
    draw_box(ax, 8.25, 0.40, 2.60, 0.72,
             "64-bit DICE Attestation\nHardware DEVICE_SECRET\nConstant-Time Digest",
             fc="#FFFFFF", ec="#6A1B9A", lw=0.95, fontsize=7.1)

    # Flush arrows (exact edge-to-edge coordinates)
    draw_arrow(ax, 2.25, 3.65, 2.75, 3.65)
    draw_arrow(ax, 6.60, 3.65, 7.10, 3.65)
    draw_arrow(ax, 9.05, 3.65, 9.50, 3.65)

    draw_arrow(ax, 4.675, 2.95, 4.675, 2.58, color="#C77C00")
    draw_arrow(ax, 4.675, 1.80, 4.675, 1.45, color="#6A1B9A")
    draw_arrow(ax, 4.95, 0.76, 5.30, 0.76, color="#6A1B9A")
    draw_arrow(ax, 7.90, 0.76, 8.25, 0.76, color="#6A1B9A")

    # Control feedback arrows (flush)
    draw_arrow(ax, 8.075, 1.45, 8.075, 3.05, color="#B22222", lw=1.2)
    ax.text(8.20, 2.25, "fault_any /\nsafe_lockout", fontsize=7.1, color="#B22222",
            ha="left", va="center", fontweight="bold",
            bbox=dict(facecolor="#FAFAFA", edgecolor="none", pad=1.0))

    draw_arrow(ax, 2.15, 0.85, 1.30, 2.95, color="#B22222", lw=1.15, ls="--", rad=-0.22)
    ax.text(0.88, 1.65, "Lockout:\nGate cmd_ready\n& DMA", fontsize=7.0, color="#B22222",
            ha="center", va="center", fontweight="bold",
            bbox=dict(facecolor="#FAFAFA", edgecolor="none", pad=1.0))

    save_fig(fig, "fig1_system_architecture")

# ==============================================================================
# FIGURE 2: Masked-Domain DOM Multiplier + Shadow DMR Microarchitecture
# ==============================================================================
def make_fig2():
    fig, ax = plt.subplots(figsize=(11.0, 4.25))
    ax.set_xlim(0, 12.0)
    ax.set_ylim(0, 4.55)
    ax.axis("off")

    # Left: Inputs & Mask PRNG
    draw_box(ax, 0.15, 2.65, 1.58, 1.50,
             "Masked Inputs\n(Z_q Shares)\na = (a0, a1)\nb = (b0, b1)",
             fc="#E8EEF5", ec="#2B4C7E", fontsize=7.4, bold=True)
    draw_box(ax, 0.15, 0.45, 1.58, 1.18,
             "Fresh Mask\nzq_mask_prng\nr in [0, q-1]\n(q = 12289)",
             fc="#FFF8E1", ec="#C77C00", fontsize=7.2, bold=True)

    # Center-Top: Primary DOM Multiplier container
    dom_bg = FancyBboxPatch((2.15, 1.98), 6.45, 2.38,
                            boxstyle="round,pad=0,rounding_size=0.06",
                            facecolor="#EEF6FF", edgecolor="#1D5B9B", linewidth=1.2)
    ax.add_patch(dom_bg)
    ax.text(5.375, 4.18,
            "Primary DOM Multiplier (2-Stage Pipelined, Exact 28-bit Barrett Reduction)",
            fontsize=7.5, fontweight="bold", color="#1D5B9B", ha="center", va="center")

    draw_box(ax, 2.32, 3.20, 2.08, 0.74,
             "Inner Products\np00 = a0*b0 mod q\np11 = a1*b1 mod q",
             fc="#FFFFFF", ec="#1D5B9B", lw=0.95, fontsize=7.0)
    draw_box(ax, 2.32, 2.13, 2.08, 0.86,
             "Cross Products + Remask\np01 = (a0*b1 + r) mod q\np10 = (a1*b0 - r) mod q",
             fc="#FFFFFF", ec="#1D5B9B", lw=0.95, fontsize=6.9)

    draw_box(ax, 4.78, 2.13, 1.26, 1.81,
             "Glitch\nIsolation\nRegisters\n(* DONT_\nTOUCH *)\nr_p00..r_p11",
             fc="#FFE8CC", ec="#D9480F", lw=1.2, fontsize=6.9, bold=True)

    draw_box(ax, 6.42, 2.32, 2.02, 1.42,
             "Domain Compression\nc0 = (r_p00 + r_p01) mod q\nc1 = (r_p10 + r_p11) mod q\n[No Share Recombination]",
             fc="#FFFFFF", ec="#1D5B9B", lw=0.95, fontsize=6.8)

    # Center-Bottom: Shadow DOM DMR
    draw_box(ax, 2.15, 0.38, 6.45, 1.25,
             "Independent Shadow DOM Multiplier  (* DONT_TOUCH = \"TRUE\" *)\nIdentical 2-Share Inputs (a0, a1, b0, b1) & Synchronized Mask r\nProduces Independent Redundant Output Shares (c0_sh, c1_sh)",
             fc="#F3E8FF", ec="#6A1B9A", lw=1.2, fontsize=7.3, bold=True)

    # Right: Share-Domain Comparator & Dual-Rail Gate (widened for comfortable text padding)
    draw_box(ax, 9.05, 2.38, 2.80, 1.45,
             "Share-Domain DMR Check\n(c0 != c0_sh) || (c1 != c1_sh)\n-> v[2] to Hypervisor\n(Zero Share Recombination)",
             fc="#FDECEC", ec="#B22222", lw=1.2, fontsize=7.1, bold=True)
    draw_box(ax, 9.05, 0.42, 2.80, 1.35,
             "De Morgan Dual-Rail Gate\nwr_en_dual = wr_en_p && !wr_en_n\nCommits (c0, c1) to Dual-Share\nBank Only if Clean",
             fc="#E8F5E9", ec="#2E7D32", lw=1.2, fontsize=6.9, bold=True)

    # Flush edge-to-edge arrows
    draw_arrow(ax, 1.73, 3.57, 2.32, 3.57)
    draw_arrow(ax, 1.73, 3.18, 2.32, 2.65)
    draw_arrow(ax, 1.73, 2.82, 2.15, 1.15, rad=0.14)
    draw_arrow(ax, 1.73, 1.28, 2.32, 2.35, color="#C77C00")
    draw_arrow(ax, 1.73, 0.90, 2.15, 0.90, color="#C77C00")

    draw_arrow(ax, 4.40, 3.57, 4.78, 3.57)
    draw_arrow(ax, 4.40, 2.56, 4.78, 2.56)
    draw_arrow(ax, 6.04, 3.03, 6.42, 3.03)

    draw_arrow(ax, 8.44, 3.10, 9.05, 3.10, color="#1D5B9B")
    draw_arrow(ax, 8.60, 1.00, 9.05, 2.72, color="#6A1B9A", rad=-0.16)
    draw_arrow(ax, 10.45, 2.38, 10.45, 1.77, color="#B22222")

    save_fig(fig, "fig2_dom_dmr_microarch")

# ==============================================================================
# FIGURE 3: Cycle-Accurate Trust Score Escalation
# ==============================================================================
def make_fig3():
    cycles = np.arange(1, 16)
    score  = np.array([63, 63, 59, 55, 56, 57, 58, 54, 50, 46, 42, 38, 34, 35, 36])

    fig, ax = plt.subplots(figsize=(6.8, 3.45))

    ax.axvspan(0.6, 9.5,  color="#E8F5E9", alpha=0.50, label="Mode 0: Nominal")
    ax.axvspan(9.5, 14.5, color="#FFF3E0", alpha=0.70, label="Mode 1: Degraded / DMR")
    ax.axvspan(14.5, 15.6, color="#FFEBEE", alpha=0.85, label="Mode 2: Safe Lockout")

    ax.axhline(48, color="#D9480F", linestyle="--", linewidth=1.15,
               label=r"Threshold ($\theta_{\mathrm{high}} = 48$)")

    ax.plot(cycles, score, marker="o", linewidth=1.8, markersize=5.0,
            color="#1D5B9B", zorder=4, label="Trust Score ($T$)")

    mut_cyc = [3, 4, 8, 9, 10, 11, 12, 13]
    mut_val = [score[c - 1] for c in mut_cyc]
    ax.scatter(mut_cyc, mut_val, s=66, facecolors="none", edgecolors="#B22222",
               linewidths=1.4, zorder=5, label="DICE Digest Mutated")

    ax.annotate("Transient FSM Fault\n(v[0], d- = -4)", xy=(3, 58.6), xytext=(1.3, 49.5),
                arrowprops=dict(arrowstyle="->", color="#B22222", lw=1.0),
                fontsize=7.4, color="#B22222", fontweight="bold")
    ax.annotate("Linear Recovery\n(d+ = +1/cyc)", xy=(6, 57.5), xytext=(4.8, 61.4),
                arrowprops=dict(arrowstyle="->", color="#2E7D32", lw=1.0),
                fontsize=7.4, color="#2E7D32", fontweight="bold")
    ax.annotate("Crosses < 48\nMode 1 (m* <= 4)", xy=(10, 46.5), xytext=(10.3, 54.0),
                arrowprops=dict(arrowstyle="->", color="#D9480F", lw=1.0),
                fontsize=7.4, color="#D9480F", fontweight="bold")
    ax.annotate("n_safe = 6 -> Mode 2\nSticky Lockout Latched", xy=(14.9, 35.6), xytext=(9.6, 28.4),
                arrowprops=dict(arrowstyle="->", color="#B22222", lw=1.05),
                fontsize=7.4, color="#B22222", fontweight="bold")

    ax.set_xlim(0.6, 15.6)
    ax.set_ylim(26, 66.5)
    ax.set_xticks(cycles)
    ax.set_xlabel("Clock Cycle (tb_trust_console Verification Trace)")
    ax.set_ylabel("Trust Score (0 – 63)")
    ax.grid(True, linestyle=":", alpha=0.5)

    ax.legend(loc="lower center", bbox_to_anchor=(0.5, 1.02), ncol=3, fontsize=6.8, **LEGEND_KW)
    fig.tight_layout()
    save_fig(fig, "fig3_trust_escalation")

# ==============================================================================
# FIGURE 4: First-Order TVLA (N = 10,000 Traces)
# ==============================================================================
def make_fig4():
    fig, (ax1, ax2) = plt.subplots(1, 2, figsize=(9.8, 3.85), sharey=True,
                                   gridspec_kw={"wspace": 0.14})

    # Panel (a)
    labels_a = ["F1 Base\nDatapath", "F1+Trust\nDatapath", "F1 Hyp.\n+ DICE",
                "CL Base\nDatapath", "CL+Trust\nDatapath", "CL Hyp.\n+ DICE"]
    clean_a = [217.29, 178.41, 0.05, 123.29, 123.29, 0.05]
    clean_a_txt = ["217.3", "178.4", "0.00", "123.3", "123.3", "0.00"]
    noisy_a = [119.76, 121.04, 2.23, 98.49, 98.87, 2.72]

    x1 = np.arange(len(labels_a))
    w = 0.36
    b1 = ax1.bar(x1 - w/2, clean_a, w, label="Noiseless |t|", color="#1F4E79", edgecolor="#111111", lw=0.6)
    b2 = ax1.bar(x1 + w/2, noisy_a, w, label=r"Noisy |t| ($\sigma=2.0$)", color="#6BAED6", edgecolor="#111111", lw=0.6)

    ax1.axhline(4.5, color="#C62828", linestyle="--", linewidth=1.2, label="Threshold (|t|=4.5)")
    ax1.set_yscale("log")
    ax1.set_ylim(0.03, 550)
    ax1.set_xticks(x1)
    ax1.set_xticklabels(labels_a, fontsize=7.4)
    ax1.set_ylabel("Max First-Order Welch's |t| (Log Scale)")
    ax1.grid(True, axis="y", linestyle=":", alpha=0.5)

    for rect, txt in zip(b1, clean_a_txt):
        y = rect.get_height()
        ax1.text(rect.get_x() + rect.get_width()/2, y * 1.16, txt,
                 ha="center", va="bottom", fontsize=6.7,
                 fontweight=("bold" if txt == "0.00" else "normal"))
    for rect, val in zip(b2, noisy_a):
        lbl = f"{val:.2f}" if val < 10 else f"{val:.1f}"
        ax1.text(rect.get_x() + rect.get_width()/2, val * 1.16, lbl,
                 ha="center", va="bottom", fontsize=6.7,
                 fontweight=("bold" if val < 4.5 else "normal"))

    # Compact external legend strictly above Panel (a)
    ax1.legend(loc="lower center", bbox_to_anchor=(0.5, 1.02), ncol=3, fontsize=6.6, **LEGEND_KW)
    ax1.text(0.5, -0.22, "(a)",
             transform=ax1.transAxes, ha="center", va="top", fontsize=8.3, fontweight="bold")

    # Panel (b)
    labels_b = ["F1 Arith\nBaseline", "F1 DOM\n+ Trust", "CL Arith\nBaseline", "CL DOM\n+ Trust"]
    clean_b = [220.83, 1.90, 120.87, 0.36]
    noisy_b = [123.21, 2.72, 97.37, 2.17]

    x2 = np.arange(len(labels_b))
    c1 = ax2.bar(x2 - w/2, clean_b, w, label="Noiseless |t|", color="#2E7D32", edgecolor="#111111", lw=0.6)
    c2 = ax2.bar(x2 + w/2, noisy_b, w, label=r"Noisy |t| ($\sigma=2.0$)", color="#81C784", edgecolor="#111111", lw=0.6)

    ax2.axhline(4.5, color="#C62828", linestyle="--", linewidth=1.2, label="Threshold (|t|=4.5)")
    ax2.set_xticks(x2)
    ax2.set_xticklabels(labels_b, fontsize=7.8)
    ax2.grid(True, axis="y", linestyle=":", alpha=0.5)

    for rect, val in zip(c1, clean_b):
        lbl = f"{val:.2f}" if val < 10 else f"{val:.1f}"
        ax2.text(rect.get_x() + rect.get_width()/2, val * 1.16, lbl,
                 ha="center", va="bottom", fontsize=7.0,
                 fontweight=("bold" if val < 4.5 else "normal"))
    for rect, val in zip(c2, noisy_b):
        lbl = f"{val:.2f}" if val < 10 else f"{val:.1f}"
        ax2.text(rect.get_x() + rect.get_width()/2, val * 1.16, lbl,
                 ha="center", va="bottom", fontsize=7.0,
                 fontweight=("bold" if val < 4.5 else "normal"))

    ax2.annotate("116x reduction\nPASS (< 4.5)", xy=(1.0, 4.0), xytext=(1.0, 26),
                 ha="center", arrowprops=dict(arrowstyle="->", color="#1B5E20", lw=1.05),
                 fontsize=7.2, color="#1B5E20", fontweight="bold")
    ax2.annotate("336x reduction\nPASS (< 4.5)", xy=(3.0, 3.3), xytext=(3.0, 26),
                 ha="center", arrowprops=dict(arrowstyle="->", color="#1B5E20", lw=1.05),
                 fontsize=7.2, color="#1B5E20", fontweight="bold")

    # Compact external legend strictly above Panel (b)
    ax2.legend(loc="lower center", bbox_to_anchor=(0.5, 1.02), ncol=3, fontsize=6.6, **LEGEND_KW)
    ax2.text(0.5, -0.22, "(b)",
             transform=ax2.transAxes, ha="center", va="top", fontsize=8.3, fontweight="bold")

    fig.subplots_adjust(bottom=0.22, top=0.88)
    save_fig(fig, "fig4_tvla_10k")

# ==============================================================================
# FIGURE 5: CraterLake Hierarchical Post-Route LUT Audit
# ==============================================================================
def make_fig5():
    cats = ["Top RF &\nControl", "u_auto\n(Auto16)", "u_ntt0\n(NTT16)", "u_ntt1\n(NTT16)",
            "SIMD[0..3]\nu_mul", "Isolated\nSecurity"]
    cl_base = [7000, 32180, 35746, 2410, 3655, 0]
    cl_prop = [40965, 2695, 4585, 2414, 3671, 1360]

    x = np.arange(len(cats))
    w = 0.36
    fig, ax = plt.subplots(figsize=(6.8, 3.45))

    b1 = ax.bar(x - w/2, cl_base, w,
                label="CL Baseline (80,914 LUTs, 10,460 FFs, 10 DSPs)",
                color="#78909C", edgecolor="#111111", lw=0.6)
    b2 = ax.bar(x + w/2, cl_prop, w,
                label="CL + Trust (55,669 LUTs, 10,604 FFs, 14 DSPs)",
                color="#1F4E79", edgecolor="#111111", lw=0.6)

    for rect, val in zip(b1, cl_base):
        ax.text(rect.get_x() + rect.get_width()/2, val + 700, f"{val:,}",
                ha="center", va="bottom", fontsize=7.0)
    for rect, val in zip(b2, cl_prop):
        ax.text(rect.get_x() + rect.get_width()/2, val + 700, f"{val:,}",
                ha="center", va="bottom", fontsize=7.0,
                fontweight=("bold" if val == 1360 else "normal"),
                color=("#B22222" if val == 1360 else "#111111"))

    ax.annotate("All FUs preserved;\nRF mux kept unified at top",
                xy=(0.24, 40800), xytext=(1.60, 42800),
                arrowprops=dict(arrowstyle="->", color="#1F4E79", lw=1.0),
                fontsize=7.3, color="#1F4E79", fontweight="bold")
    ax.annotate("Exact Security:\n212 Hyp + 1,148 DMR\n(1.68% of Base)",
                xy=(5.02, 4200), xytext=(3.60, 19500),
                arrowprops=dict(arrowstyle="->", color="#B22222", lw=1.0),
                fontsize=7.3, color="#B22222", fontweight="bold")

    ax.set_ylim(0, 49500)
    ax.set_xticks(x)
    ax.set_xticklabels(cats, fontsize=7.8)
    ax.set_ylabel("Post-Route CLB LUTs (xcku5p)")
    ax.grid(True, axis="y", linestyle=":", alpha=0.5)

    ax.legend(loc="lower center", bbox_to_anchor=(0.5, 1.02), ncol=1, fontsize=6.9, **LEGEND_KW)
    fig.tight_layout()
    save_fig(fig, "fig5_cl_hier_audit")

# ==============================================================================
# FIGURE 6: Overhead Amortization & Timing/Power
# ==============================================================================
def make_fig6():
    fig, (ax1, ax2) = plt.subplots(1, 2, figsize=(9.8, 3.85),
                                   gridspec_kw={"wspace": 0.28})

    # Panel (a)
    metrics = ["Hypervisor\nLUTs (%)", "Total Security\nLUTs (%)",
               "DOM Kernel\nLUT Mult. (x)", "DOM Kernel\nFF Mult. (x)"]
    f1_vals = [6.07, 23.80, 4.65, 2.47]
    cl_vals = [0.26,  1.68, 2.29, 2.20]

    x1 = np.arange(len(metrics))
    w = 0.35
    b1 = ax1.bar(x1 - w/2, f1_vals, w, label="Scalar F1", color="#E65100", edgecolor="#111111", lw=0.6)
    b2 = ax1.bar(x1 + w/2, cl_vals, w, label="4-Lane SIMD CraterLake", color="#1F4E79", edgecolor="#111111", lw=0.6)

    ax1.axvline(1.5, color="#888888", linestyle=":", linewidth=1.0)

    for idx, (r1, v1, r2, v2) in enumerate(zip(b1, f1_vals, b2, cl_vals)):
        suf = "%" if idx < 2 else "x"
        ax1.text(r1.get_x() + r1.get_width()/2, v1 + 0.5, f"{v1:.2f}{suf}",
                 ha="center", va="bottom", fontsize=7.0)
        ax1.text(r2.get_x() + r2.get_width()/2, v2 + 0.5, f"{v2:.2f}{suf}",
                 ha="center", va="bottom", fontsize=7.0, fontweight="bold")

    ax1.set_ylim(0, 27.5)
    ax1.set_xticks(x1)
    ax1.set_xticklabels(metrics, fontsize=7.6)
    ax1.set_ylabel("Relative Overhead (% or Multiplier)")
    ax1.grid(True, axis="y", linestyle=":", alpha=0.5)
    ax1.legend(loc="lower center", bbox_to_anchor=(0.5, 1.02), ncol=2, fontsize=6.9, **LEGEND_KW)
    ax1.text(0.5, -0.22, "(a)",
             transform=ax1.transAxes, ha="center", va="top", fontsize=8.4, fontweight="bold")

    # Panel (b)
    configs = ["F1\nBase", "F1+\nTrust", "CL\nBase", "CL+\nTrust",
               "F1\nArith", "F1\nDOM", "CL\nArith", "CL\nDOM"]
    fmax = [81.53, 54.76, 56.34, 61.34, 83.09, 72.44, 88.80, 68.70]
    dyn  = [15.0,  20.0,  110.0, 156.0, 5.0,   30.0,  20.0,  80.0]

    x2 = np.arange(len(configs))
    bars = ax2.bar(x2, fmax, 0.55, color="#90CAF9", edgecolor="#1565C0", lw=0.75,
                   label="Fmax (MHz)")
    ax2.axhline(37.5, color="#C62828", linestyle="--", linewidth=1.15,
                label="Target (37.5 MHz)")
    ax2.set_ylim(0, 102)
    ax2.set_xticks(x2)
    ax2.set_xticklabels(configs, fontsize=7.3)
    ax2.set_ylabel("Post-Route Fmax (MHz)", color="#1565C0")
    ax2.tick_params(axis="y", labelcolor="#1565C0")
    ax2.grid(True, axis="y", linestyle=":", alpha=0.5)

    for rect, val in zip(bars, fmax):
        ax2.text(rect.get_x() + rect.get_width()/2, val + 1.6, f"{val:.1f}",
                 ha="center", va="bottom", fontsize=6.8, color="#0D47A1", fontweight="bold")

    ax2_r = ax2.twinx()
    ax2_r.spines["top"].set_visible(False)
    ax2_r.plot(x2, dyn, color="#6A1B9A", marker="s", markersize=4.5, linewidth=1.5,
               label="Dyn. Power (mW)")
    # Scaled so power curve stays cleanly below all Fmax bar labels (max 156/300 = 52% vs 61.3/102 = 60%)
    ax2_r.set_ylim(0, 300)
    ax2_r.set_ylabel("SAIF Dynamic Power (mW)", color="#6A1B9A")
    ax2_r.tick_params(axis="y", labelcolor="#6A1B9A")

    h1, l1 = ax2.get_legend_handles_labels()
    h2, l2 = ax2_r.get_legend_handles_labels()
    ax2.legend(h1 + h2, l1 + l2, loc="lower center", bbox_to_anchor=(0.5, 1.02),
               ncol=3, fontsize=6.5, **LEGEND_KW)
    ax2.text(0.5, -0.22, "(b)",
             transform=ax2.transAxes, ha="center", va="top", fontsize=8.4, fontweight="bold")

    fig.subplots_adjust(bottom=0.22, top=0.88)
    save_fig(fig, "fig6_ppa_scaling")

if __name__ == "__main__":
    make_fig1()
    make_fig2()
    make_fig3()
    make_fig4()
    make_fig5()
    make_fig6()
    print("All 6 publication figures regenerated cleanly in PNG and PDF.")
