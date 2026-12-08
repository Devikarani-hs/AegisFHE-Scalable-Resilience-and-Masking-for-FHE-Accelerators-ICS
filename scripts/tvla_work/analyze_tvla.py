import numpy as np
import pandas as pd
import matplotlib.pyplot as plt
from scipy.stats import ttest_ind

df = pd.read_csv("tvla_work/tvla_traces.csv")
cols = ["f1_base", "f1_prop", "f1_hctrl", "cl_base", "cl_prop", "cl_hctrl"]
labels = {
    "f1_base":  "F1 Baseline Datapath (Unmasked)",
    "f1_prop":  "F1 Proposed (Datapath + DMR + Hypervisor)",
    "f1_hctrl": "F1 Hypervisor Control + DICE Digest",
    "cl_base":  "CraterLake Baseline 4-Lane SIMD (Unmasked)",
    "cl_prop":  "CraterLake Proposed (4-Lane + DMR + Hyp.)",
    "cl_hctrl": "CraterLake Hypervisor Control + DICE Digest",
}

rng = np.random.default_rng(2026)
SIGMA_NOISE = 2.0  # Simulated Gaussian measurement noise (HD units)

cycles = sorted(df["cycle"].unique())
t_noisy = {c: np.zeros(len(cycles)) for c in cols}
t_clean = {c: np.zeros(len(cycles)) for c in cols}

for idx, cyc in enumerate(cycles):
    sub = df[df["cycle"] == cyc]
    fix = sub[sub["is_fixed"] == 1]
    rnd = sub[sub["is_fixed"] == 0]
    for c in cols:
        x0 = fix[c].to_numpy(dtype=float)
        x1 = rnd[c].to_numpy(dtype=float)

        # Noiseless reference
        if np.var(x0, ddof=1) + np.var(x1, ddof=1) > 1e-12:
            t_clean[c][idx] = ttest_ind(x0, x1, equal_var=False).statistic
        else:
            t_clean[c][idx] = 0.0

        # Realistic noise-injected TVLA
        n0 = x0 + rng.normal(0.0, SIGMA_NOISE, size=len(x0))
        n1 = x1 + rng.normal(0.0, SIGMA_NOISE, size=len(x1))
        t_noisy[c][idx] = ttest_ind(n0, n1, equal_var=False).statistic

print(f"\n=== FIRST-ORDER WELCH'S T-TEST (N=10,000 TRACES, sigma_noise={SIGMA_NOISE}, |t|<4.5) ===")
print(f"{'Channel':<45} | {'Noisy |t|':>9} | {'Noiseless |t|':>13} | {'Status'}")
print("-" * 92)
for c in cols:
    mt_n = np.max(np.abs(t_noisy[c]))
    mt_c = np.max(np.abs(t_clean[c]))
    status = "PASS (< 4.5)" if mt_n < 4.5 else "LEAKAGE (Unmasked)"
    print(f"{labels[c]:<45} | {mt_n:>9.2f} | {mt_c:>13.2f} | {status}")

fig, axes = plt.subplots(2, 1, figsize=(11, 6.8), sharex=True)
axes[0].plot(cycles, t_noisy["f1_base"],  label="F1 Baseline", color="#1565c0", linewidth=1.2)
axes[0].plot(cycles, t_noisy["f1_prop"],  label="F1 Proposed (+DMR/Hyp)", color="#ef6c00", linestyle="--", linewidth=1.2)
axes[0].plot(cycles, t_noisy["f1_hctrl"], label="F1 Hypervisor + DICE Digest", color="#2e7d32", linewidth=1.4)
axes[0].axhline(4.5, color="red", linestyle=":", linewidth=1.0)
axes[0].axhline(-4.5, color="red", linestyle=":", linewidth=1.0, label="±4.5 TVLA Threshold")
axes[0].set_title(f"F1 Architecture: Fixed-vs.-Random TVLA (N=10,000, σ_noise={SIGMA_NOISE})")
axes[0].set_ylabel("Welch's t-statistic")
axes[0].legend(loc="upper right", fontsize=9)
axes[0].grid(True, linestyle="--", alpha=0.5)

axes[1].plot(cycles, t_noisy["cl_base"],  label="CraterLake Baseline (4-Lane SIMD)", color="#c62828", linewidth=1.2)
axes[1].plot(cycles, t_noisy["cl_prop"],  label="CraterLake Proposed (+DMR/Hyp)", color="#6a1b9a", linestyle="--", linewidth=1.2)
axes[1].plot(cycles, t_noisy["cl_hctrl"], label="CraterLake Hypervisor + DICE Digest", color="#2e7d32", linewidth=1.4)
axes[1].axhline(4.5, color="red", linestyle=":", linewidth=1.0)
axes[1].axhline(-4.5, color="red", linestyle=":", linewidth=1.0, label="±4.5 TVLA Threshold")
axes[1].set_title(f"CraterLake Architecture: Fixed-vs.-Random TVLA (N=10,000, σ_noise={SIGMA_NOISE})")
axes[1].set_xlabel("Execution Cycle (VMUL)")
axes[1].set_ylabel("Welch's t-statistic")
axes[1].legend(loc="upper right", fontsize=9)
axes[1].grid(True, linestyle="--", alpha=0.5)

plt.tight_layout()
plt.savefig("tvla_f1_vs_cl.png", dpi=300)
print("Saved: tvla_f1_vs_cl.png")
