#!/usr/bin/env bash
set -euo pipefail

OUT_CSV="final_results/throughput_results.csv"
echo "Config,Type,ADD_cyc,MUL_cyc,NTT_cyc,INTT_cyc,AUTO_cyc,E2E_cyc" > "$OUT_CSV"

run_one() {
    local NAME=$1
    local DEFS=$2
    shift 2
    echo ">>> Running cycle benchmark: ${NAME} <<<"
    rm -rf xsim.dir
    xvlog -d CRATERLAKE_PORTABLE_SIM ${DEFS} "$@" final_results/tb_bench_cycles.v > /dev/null
    xelab tb_bench_cycles -s "bench_${NAME}" > /dev/null
    local LINE
    LINE=$(xsim "bench_${NAME}" -R | grep "BENCH_RESULT" | tail -n 1)
    echo "    ${LINE}"
    echo "${NAME},${LINE#BENCH_RESULT,}" >> "$OUT_CSV"
}

run_one "f1_baseline"   "-d BENCH_F1_BASE -d IS_FULL_ISA" F1_TOP_MODULEs.v
run_one "f1_secure_top" "-d BENCH_F1_PROP -d IS_FULL_ISA" fhe_trust_hypervisor.v F1_TOP_MODULEs.v f1_secure_top.v
run_one "cl_baseline"   "-d BENCH_CL_BASE -d IS_FULL_ISA" CL_TOP_MODULE.v
run_one "cl_secure_top" "-d BENCH_CL_PROP -d IS_FULL_ISA" fhe_trust_hypervisor.v CL_TOP_MODULE.v cl_secure_top.v
run_one "f1_arith_base" "-d BENCH_F1_ARITH"               F1_TOP_MODULEs.v zq_dom_mul.v f1_arith_base.v
run_one "f1_dom_secure" "-d BENCH_F1_MASKED"              fhe_trust_hypervisor.v F1_TOP_MODULEs.v zq_dom_mul.v f1_masked_secure_top.v
run_one "cl_arith_base" "-d BENCH_CL_ARITH"               zq_dom_mul.v cl_arith_base.v
run_one "cl_dom_secure" "-d BENCH_CL_MASKED"              fhe_trust_hypervisor.v zq_dom_mul.v cl_masked_secure_top.v

echo ""
echo "=== RAW CYCLE COUNTS (${OUT_CSV}) ==="
cat "$OUT_CSV"

echo ""
echo "=== END-TO-END LATENCY & EFFECTIVE THROUGHPUT ==="
python3 - << 'PY'
import csv

fmax_map = {
    "f1_baseline":   (81.53, None),
    "f1_secure_top": (54.76, "f1_baseline"),
    "cl_baseline":   (56.34, None),
    "cl_secure_top": (61.34, "cl_baseline"),
    "f1_arith_base": (83.09, None),
    "f1_dom_secure": (72.44, "f1_arith_base"),
    "cl_arith_base": (88.80, None),
    "cl_dom_secure": (68.70, "cl_arith_base"),
}

rows = {}
with open("final_results/throughput_results.csv") as f:
    for r in csv.DictReader(f):
        rows[r["Config"]] = r

print(f"{'Config':<16} | {'ADD':>4} | {'MUL':>4} | {'NTT':>4} | {'INTT':>4} | {'E2E':>4} | {'Fmax':>6} | {'Lat(ns)':>8} | {'Kops/s':>8} | {'vs. Base':>12}")
print("-" * 96)
thru = {}
for cfg in ["f1_baseline","f1_secure_top","cl_baseline","cl_secure_top",
            "f1_arith_base","f1_dom_secure","cl_arith_base","cl_dom_secure"]:
    r = rows[cfg]
    fmax, base = fmax_map[cfg]
    e2e = int(r["E2E_cyc"])
    lat_ns = (e2e / fmax) * 1000.0
    kops = (fmax * 1000.0) / e2e
    thru[cfg] = kops
    if base is None:
        rel = "1.00x"
    else:
        ratio = kops / thru[base]
        rel = f"{ratio:.2f}x ({(ratio-1)*100:+.1f}%)"
    print(f"{cfg:<16} | {int(r['ADD_cyc']):>4d} | {int(r['MUL_cyc']):>4d} | {int(r['NTT_cyc']):>4d} | {int(r['INTT_cyc']):>4d} | {e2e:>4d} | {fmax:>6.2f} | {lat_ns:>8.1f} | {kops:>8.2f} | {rel:>12}")
PY
