#!/usr/bin/env bash
set -euo pipefail

run_saif() {
    local TAG=$1; local DEF=$2; shift 2
    echo ">>> Generating SAIF for ${TAG} <<<"
    rm -rf xsim.dir
    xvlog -d CRATERLAKE_PORTABLE_SIM ${DEF} "$@" saif_work/tb_saif.v
    xelab -debug typical tb_saif -s "sim_${TAG}"
    cat << TCL > "saif_work/dump_${TAG}.tcl"
open_saif "vivado_reports/${TAG}.saif"
log_saif [get_objects -r /tb_saif/dut/*]
run all
close_saif
quit
TCL
    xsim "sim_${TAG}" -tclbatch "saif_work/dump_${TAG}.tcl"
}

run_saif f1_baseline "-d TARGET_F1_BASE"                  F1_TOP_MODULEs.v
run_saif f1_proposed "-d TARGET_F1_PROP"                  fhe_trust_hypervisor.v F1_TOP_MODULEs.v f1_secure_top.v
run_saif cl_baseline "-d TARGET_CL_BASE -d IS_CRATERLAKE" CL_TOP_MODULE.v
run_saif cl_proposed "-d TARGET_CL_PROP -d IS_CRATERLAKE" fhe_trust_hypervisor.v CL_TOP_MODULE.v cl_secure_top.v

echo "=== VERIFYING GENERATED SAIF FILES ==="
ls -lh vivado_reports/*.saif
