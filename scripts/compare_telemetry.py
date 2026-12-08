import pandas as pd
import matplotlib.pyplot as plt

f1 = pd.read_csv("f1_telemetry.csv")
cl = pd.read_csv("cl_telemetry.csv")

# Convert ps timestamps to relative microseconds starting at 0
f1["Time_us"] = (f1["Time_ns"] - f1["Time_ns"].iloc[0]) / 1e6
cl["Time_us"] = (cl["Time_ns"] - cl["Time_ns"].iloc[0]) / 1e6

for name, df in [("F1 (Scalar Banked)", f1), ("CraterLake (4-Lane Chained)", cl)]:
    active = df[df["Switching_Activity"] > 0]["Switching_Activity"]
    print(f"{name:30s} | Cycles={len(df):4d} | Active Writes={len(active):3d} "
          f"| Mean HD={active.mean():.2f} | Max HD={active.max():.0f} | Std={active.std():.2f}")

fig, axes = plt.subplots(2, 1, figsize=(11, 6.5), sharey=True)
axes[0].plot(f1["Time_us"], f1["Switching_Activity"], color="#1565c0", linewidth=1.1)
axes[0].set_title("F1 Secure Prototype: Datapath Switching Activity (100 MHz Sim)")
axes[0].set_ylabel("Hamming Distance")
axes[0].grid(True, linestyle="--", alpha=0.5)

axes[1].plot(cl["Time_us"], cl["Switching_Activity"], color="#c62828", linewidth=1.1)
axes[1].set_title("CraterLake Secure Prototype: Datapath Switching Activity (100 MHz Sim)")
axes[1].set_xlabel("Relative Execution Time (µs)")
axes[1].set_ylabel("Hamming Distance")
axes[1].grid(True, linestyle="--", alpha=0.5)

plt.tight_layout()
plt.savefig("f1_vs_cl_telemetry.png", dpi=300)
print("Saved: f1_vs_cl_telemetry.png")
