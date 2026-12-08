# AegisFHE: Artifact Repository

This repository contains the RTL implementations, testbenches, Vivado 2024.1 synthesis/implementation scripts, cycle-accurate throughput benchmarks, post-route netlist audit logs, and figures for **AegisFHE**, evaluated on a Xilinx Kintex UltraScale+ (`xcku5p-ffvb676-2-e`, KCU116) FPGA at 37.5 MHz ($q = 12289$, $N = 16$).

## Repository Structure

    ├── rtl/        # F1 & CraterLake baselines, trust hypervisor, DOM+DMR, secure tops
    ├── tb/         # Fault-injection campaigns, trust console, TVLA, SAIF & cycle benchmarks
    ├── scripts/    # Vivado 2024.1 Tcl, xsim bash runners, throughput & plotting scripts
    ├── results/    # Post-route PPA summaries, cycle counts, DONT_TOUCH & gate-level SAIF logs
    └── figures/    # Architecture diagrams and evaluation plots (PDF/PNG)

## Key Verified Results (`xcku5p`)

| Metric | Result |
| :--- | :--- |
| **Fault Coverage (1,000 trials, 5 classes)** | 100% FDR (`1000/1000`), 0.0% Benign FIR (`0/500`) |
| **Hypervisor Footprint** | $O(1)$ (`211–212` LUTs, `122` FFs, `0` DSPs; `6.07%` on F1 to `0.26%` on CraterLake) |
| **CraterLake Full-ISA Overhead & Throughput** | `1.68%` isolated security LUTs (`1,360` LUTs), `0` added cycles (`145` cycles), `+8.9%` throughput (`423.03` vs. `388.55` Kops/s) |
| **First-Order TVLA ($N = 10{,}000$)** | `116x` reduction on F1 (`|t|=1.90` clean / `2.72` noisy); `336x` on CraterLake (`|t|=0.36` clean / `2.17` noisy) |
| **Post-Route Netlist Audit (`f1_masked_secure_top`)** | `2` DOM instances intact, `148` `DONT_TOUCH` cells, `1,645` shadow DMR primitives, `0/16` Barrett mismatches |
| **Gate-Level SAIF Power (`f1_masked_secure_top`)** | `25.0 mW` dynamic / `451.0 mW` static (`476.0 mW` total, `90%` net match, High confidence) |

## Quick Reproduction (Vivado 2024.1)

1. **End-to-End Cycle & Throughput Benchmark (`xsim`):**
   Run `scripts/run_throughput_bench.sh` with `rtl/` and `tb/` in path.
2. **Post-Route `DONT_TOUCH` Audit & Gate-Level SAIF Power:**
   Run `scripts/run_postroute_check_and_saif.sh` using Vivado 2024.1 batch mode.
3. **Full-ISA & Masked Post-Route Builds:**
   Run `vivado -mode batch -source scripts/run_vivado_eval.tcl` and `scripts/run_masked_vivado.tcl`.
