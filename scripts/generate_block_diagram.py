import matplotlib.pyplot as plt
from matplotlib.patches import FancyBboxPatch, FancyArrowPatch

fig, ax = plt.subplots(figsize=(16.5, 9.8), dpi=300)
ax.set_xlim(0, 16.5)
ax.set_ylim(0, 10.0)
ax.axis("off")

# Color palette (IEEE print- and colorblind-friendly)
C_BG_CORE  = "#F4F6F9"
C_BD_CORE  = "#455A64"
C_NOV1_BG  = "#E3F2FD"  # Novelty 1: DOM Masking & Masked DMR (Blue)
C_NOV1_BD  = "#1565C0"
C_NOV2_BG  = "#FFF8E1"  # Novelty 2: Cycle-Bounded Trust Hypervisor (Amber)
C_NOV2_BD  = "#E65100"
C_NOV3_BG  = "#FFEBEE"  # Novelty 3: De Morgan Dual-Rail Gate (Red)
C_NOV3_BD  = "#C62828"
C_NOV4_BG  = "#E8F5E9"  # Novelty 4: 64-bit DICE Attestation (Green)
C_NOV4_BD  = "#2E7D32"
C_NEUT_BG  = "#FFFFFF"
C_NEUT_BD  = "#37474F"
C_STRIP_BG = "#263238"

def draw_box(x, y, w, h, title, body="", bg="#FFFFFF", bd="#37474F",
             lw=1.6, title_size=9.5, body_size=8.0, badge=None, badge_color=None,
             title_y_offset=0.22, dashed=False):
    ls = "--" if dashed else "-"
    box = FancyBboxPatch(
        (x, y), w, h,
        boxstyle="round,pad=0.04,rounding_size=0.12",
        facecolor=bg, edgecolor=bd, linewidth=lw, linestyle=ls, zorder=2
    )
    ax.add_patch(box)

    if badge:
        bw = len(badge) * 0.115 + 0.25
        badge_patch = FancyBboxPatch(
            (x + 0.08, y + h - 0.14), bw, 0.28,
            boxstyle="round,pad=0.02,rounding_size=0.08",
            facecolor=badge_color or bd, edgecolor="none", zorder=4
        )
        ax.add_patch(badge_patch)
        ax.text(x + 0.08 + bw / 2, y + h, badge, color="white",
                fontsize=7.3, fontweight="bold", ha="center", va="center", zorder=5)

    if body:
        ax.text(x + w / 2, y + h - title_y_offset, title,
                fontsize=title_size, fontweight="bold", color="#111111",
                ha="center", va="top", zorder=3)
        ax.text(x + w / 2, y + (h - title_y_offset) / 2 - 0.04, body,
                fontsize=body_size, color="#222222",
                ha="center", va="center", linespacing=1.32, zorder=3)
    else:
        ax.text(x + w / 2, y + h / 2, title,
                fontsize=title_size, fontweight="bold", color="#111111",
                ha="center", va="center", zorder=3)

def draw_arrow(p1, p2, color="#37474F", lw=1.5, rad=0.0, ls="-", label="",
               lx=None, ly=None, lcolor=None, lsize=7.6, ha="center"):
    conn = f"arc3,rad={rad}" if rad != 0 else "arc3,rad=0"
    arr = FancyArrowPatch(
        p1, p2, arrowstyle="-|>,head_length=6.5,head_width=3.8",
        color=color, linewidth=lw, linestyle=ls, connectionstyle=conn, zorder=6
    )
    ax.add_patch(arr)
    if label:
        tx = lx if lx is not None else (p1[0] + p2[0]) / 2
        ty = ly if ly is not None else (p1[1] + p2[1]) / 2 + 0.12
        ax.text(tx, ty, label, fontsize=lsize, fontweight="bold",
                color=lcolor or color, ha=ha, va="center",
                bbox=dict(boxstyle="round,pad=0.12", fc="white", ec="none", alpha=0.85),
                zorder=7)

# ==============================================================================
# TITLE BANNER
# ==============================================================================
ax.text(8.25, 9.68,
        "Cycle-Bounded Hardware Trust, DOM Masking & Attestation Architecture for FHE Accelerators",
        fontsize=14.2, fontweight="bold", ha="center", va="center", color="#0D1B2A")
ax.text(8.25, 9.35,
        "Unified Parameterized Security Architecture Verified on F1 (Scalar Banked) and CraterLake (4-Lane SIMD) — Xilinx Kintex UltraScale+ (XCKU5P)",
        fontsize=9.3, style="italic", ha="center", va="center", color="#455A64")

# ==============================================================================
# 1. LEFT COLUMN: HOST / DMA INGRESS & MASKING BOUNDARY
# ==============================================================================
draw_box(0.25, 7.35, 2.75, 1.35,
         "Host Command &\nDual-Channel DMA Ingress",
         "cmd [31:0]  (Op, Dst, Src0/1/2)\nch0 / ch1_in_data (mod q)\nq = 12289 (14-bit prime)",
         bg=C_NEUT_BG, bd=C_NEUT_BD, title_y_offset=0.14, body_size=7.7)

draw_box(0.25, 4.95, 2.75, 1.90,
         "Input Share Splitter &\nBarrett Mask PRNG",
         "zq_mask_prng (xorshift32)\n28-bit Barrett Red. (μ=21843)\n\nShare 0:  x₀ = r  ∈ Zq\nShare 1:  x₁ = (x − r) mod q",
         bg=C_NOV1_BG, bd=C_NOV1_BD, lw=1.9,
         badge="NOVELTY 1: MASKING", badge_color=C_NOV1_BD,
         title_y_offset=0.26, body_size=7.8)

# ==============================================================================
# 2. CENTER-TOP CONTAINER: PROTECTED FHE ACCELERATOR CORE
# ==============================================================================
core_container = FancyBboxPatch(
    (3.45, 4.80), 8.55, 4.25,
    boxstyle="round,pad=0.04,rounding_size=0.15",
    facecolor=C_BG_CORE, edgecolor=C_BD_CORE, linewidth=1.6, linestyle="--", zorder=1
)
ax.add_patch(core_container)
ax.text(7.72, 8.90,
        "Protected FHE Accelerator Core   [ F1: Scalar 16×16 Banked  |  CraterLake: 4-Lane SIMD + Chaining ]",
        fontsize=9.3, fontweight="bold", color="#263238", ha="center", va="center", zorder=3)

# Dual-Share Memory
draw_box(3.70, 5.05, 2.35, 3.45,
         "Dual-Share Memory\n(End-to-End Masked)",
         "F1: spad_s0 / spad_s1\nCL: rf_s0 / rf_s1\n\nStores (x₀, x₁) separately\nacross all FHE ops:\nADD, MUL, CHAIN,\nNTT, INTT, AUTO, CRB\n\nNo internal unmasking",
         bg=C_NOV1_BG, bd=C_NOV1_BD, lw=1.7, title_y_offset=0.22, body_size=7.6)

# Primary DOM Datapath
draw_box(6.55, 6.95, 5.20, 1.55,
         "Primary DOM-Indep Datapath  (zq_dom_mul  /  NTT0  /  AUTO)",
         "Stage 1:  p₀₀=a₀b₀,  p₀₁+z=a₀b₁+z,  p₁₀−z=a₁b₀−z,  p₁₁=a₁b₁\n"
         "Glitch Barrier:  (* DONT_TOUCH *) Pipeline Registers  (Fresh PRNG z)\n"
         "Stage 2:  c₀ = (reg(p₀₀)+reg(p₀₁+z)) mod q,   c₁ = (reg(p₁₁)+reg(p₁₀−z)) mod q",
         bg=C_NOV1_BG, bd=C_NOV1_BD, lw=1.9,
         badge="NOVELTY 1: GLITCH-SAFE DOM", badge_color=C_NOV1_BD,
         title_y_offset=0.25, body_size=7.6)

# Shadow DMR + Adaptive Dual-NTT + Algebraic Invariants
draw_box(6.55, 5.05, 5.20, 1.55,
         "Masked-Domain Shadow DMR  &  Trust-Adaptive Dual-NTT",
         "• Shadow DMR (u_sh_dom_mul / u_sh_chain, DONT_TOUCH): compares (c₀, c₁)\n"
         "  directly in masked domain → zero share recombination during fault check\n"
         "• Adaptive Dual-NTT (CL): locks u_ntt0 & u_ntt1 in tandem when Score < θ_high\n"
         "• Algebraic Invariants: Automorphism ℓ₂-norm & CRT residue checks",
         bg=C_NOV2_BG, bd=C_NOV2_BD, lw=1.9,
         badge="NOVELTY 2: ADAPTIVE DMR", badge_color=C_NOV2_BD,
         title_y_offset=0.25, body_size=7.45)

# ==============================================================================
# 3. RIGHT-TOP COLUMN: DUAL-RAIL FAULT GATE & SAFE EGRESS
# ==============================================================================
draw_box(12.45, 6.90, 3.80, 1.75,
         "Independent De Morgan\nDual-Rail Fault Gate",
         "(* DONT_TOUCH *) Complementary Cones:\n"
         "wr_en_p =  wr_en_raw ∧ ¬v_any ∧ ¬lock\n"
         "wr_en_n = ¬wr_en_raw ∨  v_any ∨  lock\n"
         "wr_en_dual = wr_en_p ∧ ¬wr_en_n\n"
         "0-cycle corrupt-write suppression (defeats SA-1)",
         bg=C_NOV3_BG, bd=C_NOV3_BD, lw=2.0,
         badge="NOVELTY 3: DUAL-RAIL GATE", badge_color=C_NOV3_BD,
         title_y_offset=0.24, body_size=7.45)

draw_box(12.45, 4.95, 3.80, 1.50,
         "Safe Output Unmasking &\nDMA Egress",
         "Reconstructs x = (s₀ + s₁) mod q\nONLY at STORE boundary\n\nGated by ¬safe_lockout\n→ ch0 / ch1_out_data",
         bg=C_NEUT_BG, bd=C_NEUT_BD, title_y_offset=0.18, body_size=7.7)

# ==============================================================================
# 4. BOTTOM-LEFT CONTAINER: UNIFIED FHE TRUST HYPERVISOR (NOVELTY 2)
# ==============================================================================
hyp_container = FancyBboxPatch(
    (0.25, 1.15), 11.75, 3.15,
    boxstyle="round,pad=0.04,rounding_size=0.15",
    facecolor=C_NOV2_BG, edgecolor=C_NOV2_BD, linewidth=2.0, zorder=1
)
ax.add_patch(hyp_container)
# Novelty 2 badge on container
b2 = FancyBboxPatch((0.38, 4.16), 4.65, 0.28,
                    boxstyle="round,pad=0.02,rounding_size=0.08",
                    facecolor=C_NOV2_BD, edgecolor="none", zorder=4)
ax.add_patch(b2)
ax.text(2.705, 4.30, "NOVELTY 2: UNIFIED CYCLE-BOUNDED TRUST HYPERVISOR",
        color="white", fontsize=7.8, fontweight="bold", ha="center", va="center", zorder=5)
ax.text(8.95, 4.10, "Constant Hardware Footprint: 211–212 LUTs, 122 FFs, 0 DSPs (0.26% of CraterLake)",
        fontsize=8.2, fontweight="bold", color="#BF360C", ha="center", va="center", zorder=3)

draw_box(0.50, 1.40, 4.05, 2.40,
         "4-Class Cycle-Exact Violation Monitors",
         "v[0]  FSM & Schedule Check (state ≤ MAX_STATE, idx_step)\n"
         "v[1]  Canonical Zq Bounds Check (wr_data < 12289)\n"
         "v[2]  Masked DMR & Algebraic Invariant Faults\n"
         "v[3]  Spurious Write-Enable Glitch (outside valid_wr_state)\n\n"
         "v_any = v[0] ∨ v[1] ∨ v[2] ∨ v[3]",
         bg="#FFFFFF", bd=C_NOV2_BD, lw=1.4, title_y_offset=0.20, body_size=7.45)

draw_box(4.85, 1.40, 3.55, 2.40,
         "Cycle-Bounded Trust Score Engine",
         "T_max = 63,  θ_high = 48,  d⁻ = 4,  d⁺ = 1\n\n"
         "Formal Isolation Bound:\n"
         "m* = 1 + ⌊(T_max − θ_high) / d⁻⌋ = 4 cycles\n\n"
         "Sustained Attack Counter (n_safe = 6)\n"
         "Freezes trust_score on lockout",
         bg="#FFFFFF", bd=C_NOV2_BD, lw=1.4, title_y_offset=0.20, body_size=7.55)

draw_box(8.70, 1.40, 3.05, 2.40,
         "Adaptive Escalation FSM",
         "Mode 0 (Score ≥ 48):\n  High-Trust Nominal\nMode 1 (Score < 48):\n  Arms Adaptive Dual-NTT DMR\nMode 2 (n_safe = 6):\n  safe_lockout = 1, cmd_ready = 0\n  (Sticky until hardware reset)",
         bg="#FFFFFF", bd=C_NOV2_BD, lw=1.4, title_y_offset=0.20, body_size=7.45)

# ==============================================================================
# 5. BOTTOM-RIGHT: 64-BIT DICE ATTESTATION ENGINE (NOVELTY 4)
# ==============================================================================
draw_box(12.45, 1.15, 3.80, 3.15,
         "64-Bit DICE-Style Chained\nExecution Attestation",
         "Hardware-Bound DEVICE_SECRET\nAsymmetric 19-bit ARX Diffusion\n\n"
         "Continuously hashes:\n"
         "• cmd_fire & instruction metadata\n"
         "• trust_flags [3:0] & trust_mode\n"
         "• Cycle-level fault telemetry\n\n"
         "Constant-Time & Operand-Independent\n"
         "→ attest_digest [63:0] (Tamper-Evident)",
         bg=C_NOV4_BG, bd=C_NOV4_BD, lw=2.0,
         badge="NOVELTY 4: DICE ATTESTATION", badge_color=C_NOV4_BD,
         title_y_offset=0.26, body_size=7.55)

# ==============================================================================
# 6. ROUTING ARROWS (CLEAN ORTHOGONAL / NON-OVERLAPPING)
# ==============================================================================
# Host -> Splitter
draw_arrow((1.62, 7.35), (1.62, 6.85), color=C_NEUT_BD, lw=1.7,
           label="x", lx=1.82, ly=7.10)

# Splitter -> Dual-Share Memory
draw_arrow((3.00, 5.90), (3.70, 5.90), color=C_NOV1_BD, lw=1.8,
           label="(x₀, x₁)", lx=3.35, ly=6.12)

# Dual-Share Memory -> Primary DOM Datapath
draw_arrow((6.05, 7.72), (6.55, 7.72), color=C_NOV1_BD, lw=1.8,
           label="a₀,a₁\nb₀,b₁", lx=6.30, ly=8.12, lsize=7.1)

# Dual-Share Memory -> Shadow DMR
draw_arrow((6.05, 5.82), (6.55, 5.82), color=C_NOV2_BD, lw=1.6, ls="--")

# Primary DOM -> Shadow DMR comparison
draw_arrow((9.15, 6.95), (9.15, 6.60), color=C_NOV2_BD, lw=1.6,
           label="(c₀, c₁)", lx=9.62, ly=6.78, lsize=7.3)

# Primary DOM -> Dual-Rail Fault Gate (wr_en_raw, wr_data)
draw_arrow((11.75, 7.72), (12.45, 7.72), color=C_NOV1_BD, lw=1.8,
           label="(c₀, c₁)\nwr_raw", lx=12.10, ly=8.12, lsize=7.1)

# Dual-Rail Fault Gate -> Dual-Share Memory write-back (routed cleanly at top of core)
ax.plot([14.35, 14.35, 4.88, 4.88], [8.65, 9.12, 9.12, 8.50],
        color=C_NOV3_BD, linewidth=1.7, zorder=6)
draw_arrow((4.88, 8.70), (4.88, 8.50), color=C_NOV3_BD, lw=1.7)
ax.text(9.60, 9.12, "Gated Write-Back: wr_en_dual & wr_data_safe (Zeroized on Any Violation)",
        fontsize=7.6, fontweight="bold", color=C_NOV3_BD, ha="center", va="center",
        bbox=dict(boxstyle="round,pad=0.14", fc="white", ec=C_NOV3_BD, lw=0.7), zorder=7)

# Dual-Share Memory -> Safe Output Unmasking (STORE path routed along bottom of core)
ax.plot([4.88, 4.88, 12.18, 12.18], [5.05, 4.62, 4.62, 5.70],
        color=C_NEUT_BD, linewidth=1.4, linestyle=":", zorder=5)
draw_arrow((12.18, 5.70), (12.45, 5.70), color=C_NEUT_BD, lw=1.5)
ax.text(8.55, 4.62, "STORE Readback (s₀, s₁) — Unmasked Only at Output Boundary",
        fontsize=7.3, fontweight="bold", color=C_NEUT_BD, ha="center", va="center",
        bbox=dict(boxstyle="round,pad=0.10", fc="white", ec="none", alpha=0.9), zorder=7)

# Core -> Hypervisor Monitors (state, idx, wr_en_raw, alg_fault)
draw_arrow((7.70, 5.05), (3.10, 3.80), color=C_NOV2_BD, lw=1.6, rad=-0.06,
           label="state, idx, alg_fault, wr_raw", lx=5.55, ly=4.42, lsize=7.4)

# Hypervisor internal flow: Monitors -> Trust Score -> Escalation FSM
draw_arrow((4.55, 2.60), (4.85, 2.60), color=C_NOV2_BD, lw=1.7)
draw_arrow((8.40, 2.60), (8.70, 2.60), color=C_NOV2_BD, lw=1.7)

# Escalation FSM -> Adaptive Dual-NTT (dmr_ntt_active)
draw_arrow((10.22, 3.80), (10.22, 5.05), color=C_NOV2_BD, lw=1.7, ls="--",
           label="Mode 1:\ndmr_ntt_active", lx=10.95, ly=4.42, lsize=7.2)

# Escalation FSM -> Dual-Rail Gate (v_any, safe_lockout)
ax.plot([11.75, 12.15, 12.15], [3.35, 3.35, 7.35], color=C_NOV3_BD, linewidth=1.6, zorder=6)
draw_arrow((12.15, 7.35), (12.45, 7.35), color=C_NOV3_BD, lw=1.6)
ax.text(12.15, 6.25, "wr_en_p/n\nlockout", fontsize=7.0, fontweight="bold",
        color=C_NOV3_BD, ha="center", va="center", rotation=90,
        bbox=dict(boxstyle="round,pad=0.08", fc="white", ec="none", alpha=0.85), zorder=7)

# Escalation FSM -> DICE Attestation
draw_arrow((11.75, 2.30), (12.45, 2.30), color=C_NOV4_BD, lw=1.8,
           label="flags,\nmode", lx=12.10, ly=2.62, lsize=7.2)

# Host cmd -> Hypervisor (cmd_fire)
ax.plot([0.25, 0.08, 0.08], [8.00, 8.00, 2.60], color=C_NEUT_BD, linewidth=1.3, linestyle="--", zorder=5)
draw_arrow((0.08, 2.60), (0.50, 2.60), color=C_NEUT_BD, lw=1.4)
ax.text(0.14, 4.45, "cmd_fire / cmd", fontsize=7.0, fontweight="bold",
        color=C_NEUT_BD, ha="center", va="center", rotation=90,
        bbox=dict(boxstyle="round,pad=0.08", fc="white", ec="none", alpha=0.85), zorder=7)

# ==============================================================================
# 7. BOTTOM SUMMARY STRIP (VERIFIED POST-ROUTE & SECURITY METRICS)
# ==============================================================================
strip = FancyBboxPatch(
    (0.25, 0.18), 16.00, 0.72,
    boxstyle="round,pad=0.03,rounding_size=0.10",
    facecolor=C_STRIP_BG, edgecolor="none", zorder=2
)
ax.add_patch(strip)
ax.text(8.25, 0.54,
        "VERIFIED XCKU5P RESULTS:    "
        "Fault Coverage: 1,000 / 1,000 (100%, 0/500 False Isolates)   |   "
        "First-Order TVLA (N=10,000): |t| = 1.90 (F1), 0.36 (CL) — PASS (<4.5)   |   "
        "Hypervisor: 212 LUTs, 122 FFs (0.26% CL)   |   "
        "Timing: 54.8–61.3 MHz (>37.5 MHz Target)",
        fontsize=8.3, fontweight="bold", color="#FFFFFF", ha="center", va="center", zorder=3)

plt.tight_layout(pad=0.25)
plt.savefig("architecture_block_diagram.png", dpi=300, bbox_inches="tight")
plt.savefig("architecture_block_diagram.pdf", bbox_inches="tight")
print("Saved: architecture_block_diagram.png (300 DPI) and architecture_block_diagram.pdf (vector)")
