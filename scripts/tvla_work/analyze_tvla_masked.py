import numpy as np
import pandas as pd
import matplotlib.pyplot as plt
from scipy.stats import ttest_ind

df = pd.read_csv("tvla_work/tvla_masked_traces.csv")
cols = ["f1_unmasked", "f1_masked", "cl_unmasked", "cl_masked"]
labels = {
    "f1_unmasked": "F1 Baseline (Unmasked)",
    "f1_masked":   "F1 DOM-Masked + Trust Hypervisor",
    "cl_unmasked": "CraterLake Baseline 4-Lane (Unmasked)",
    "cl_masked":   "CraterLake DOM-Masked + Trust Hypervisor",
}

rng = np.random.default_rng(2026)
SIGMA_NOISE = 2.0

cycles = sorted(df["cycle"].unique())
t_clean = {c: np.zeros(len(cycles)) for c in cols}
t_noisy = {c: np.zeros(len(cycles)) for c in cols}

for idx, cyc in enumerate(cycles):
    sub = df[df["cycle"] == cyc]
    fix = sub[sub["is_fixed"] == 1]
    rnd = sub[sub["is_fixed"] == 0]
    for c in cols:
        x0 = fix[c].to_numpy(dtype=float)
        x1 = rnd[c].to_numpy(dtype=float)
        if np.var(x0, ddof=1) + np.var(x1, ddof=1) > 1e-12:
            t_clean[c][idx] = ttest_ind(x0, x1, equal_var=False).statistic
        else:
            t_clean[c][idx] = 0.0
        n0 = x0 + rng.normal(0.0, SIGMA_NOISE, size=len(x0))
        n1 = x1 + rng.normal(0.0, SIGMA_NOISE, size=len(x1))
        t_noisy[c][idx] = ttest_ind(n0, n1, equal_var=False).statistic

print(f"\n=== FIRST-ORDER TVLA: UNMASKED vs. DOM-MASKED (N=10,000 TRACES, |t| < 4.5) ===")
print(f"{'Configuration':<44} | {'Noiseless |t|':>13} | {'Noisy |t|':>9} | {'Verdict'}")
print("-" * 88)
for c in cols:
    mc, mn = np.max(np.abs(t_clean[c])), np.max(np.abs(t_noisy[c]))
    verdict = "PASS (< 4.5)" if mc < 4.5 else "FAIL (Leaks)"
    print(f"{labels[c]:<44} | {mc:>13.2f} | {mn:>9.2f} | {verdict}")

fig, axes = plt.subplots(2, 1, figsize=(11, 6.8), sharex=True)
axes[0].plot(cycles, t_clean["f1_unmasked"], label="F1 Unmasked Baseline", color="#c62828", alpha=0.85, linewidth=1.2)
axes[0].plot(cycles, t_clean["f1_masked"],   label="F1 DOM-Masked + Trust Hypervisor", color="#1565c0", linewidth=1.4)
axes[0].axhline(4.5, color="black", linestyle="--", linewidth=1.0)
axes[0].axhline(-4.5, color="black", linestyle="--", linewidth=1.0, label="±4.5 TVLA Threshold")
axes[0].set_title("F1 Architecture: Noiseless Fixed-vs.-Random TVLA (N=10,000 Traces)")
axes[0].set_ylabel("Welch's t-statistic")
axes[0].legend(loc="upper right", fontsize=9)
axes[0].grid(True, linestyle="--", alpha=0.5)

axes[1].plot(cycles, t_clean["cl_unmasked"], label="CraterLake Unmasked Baseline (4-Lane)", color="#c62828", alpha=0.85, linewidth=1.2)
axes[1].plot(cycles, t_clean["cl_masked"],   label="CraterLake DOM-Masked + Trust Hypervisor", color="#2e7d32", linewidth=1.4)
axes[1].axhline(4.5, color="black", linestyle="--", linewidth=1.0)
axes[1].axhline(-4.5, color="black", linestyle="--", linewidth=1.0, label="±4.5 TVLA Threshold")
axes[1].set_title("CraterLake Architecture: Noiseless Fixed-vs.-Random TVLA (N=10,000 Traces)")
axes[1].set_xlabel("Execution Cycle (VMUL)")
axes[1].set_ylabel("Welch's t-statistic")
axes[1].legend(loc="upper right", fontsize=9)
axes[1].grid(True, linestyle="--", alpha=0.5)

plt.tight_layout()
plt.savefig("tvla_masked_vs_unmasked.png", dpi=300)
print("Saved: tvla_masked_vs_unmasked.png")
