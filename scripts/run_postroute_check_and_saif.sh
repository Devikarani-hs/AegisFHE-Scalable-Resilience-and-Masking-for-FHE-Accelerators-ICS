#!/usr/bin/env bash
set -euo pipefail

VIVADO_BIN=$(command -v vivado)
VIVADO_ROOT=$(dirname "$(dirname "$VIVADO_BIN")")
GLBL_V="${VIVADO_ROOT}/data/verilog/src/glbl.v"
OUT_DIR="final_results/postroute_audit"
mkdir -p "$OUT_DIR"

echo "Using Vivado root: $VIVADO_ROOT"

# Auto-detect existing routed DCP for f1_masked_secure_top (if any)
EXISTING_DCP=$(find . -maxdepth 3 -type f -name "*f1_masked*route*.dcp" -o -name "*f1_masked*.dcp" 2>/dev/null | head -n 1 || true)
echo "Detected existing F1 masked DCP: ${EXISTING_DCP:-NONE (will run post-route build)}"

# ------------------------------------------------------------------
# 1. Vivado Tcl: Load or Build Routed DCP, Audit DONT_TOUCH, Export Funcsim
# ------------------------------------------------------------------
cat << 'TCL' > "${OUT_DIR}/step1_audit_and_export.tcl"
set existing_dcp [lindex $argv 0]
set out_dir      [lindex $argv 1]
set dcp_path     "${out_dir}/f1_masked_routed.dcp"

if {$existing_dcp ne "" && [file exists $existing_dcp]} {
    puts ">>> Opening existing checkpoint: $existing_dcp"
    open_checkpoint $existing_dcp
    set dcp_path $existing_dcp
} else {
    puts ">>> No existing DCP found; synthesizing and routing f1_masked_secure_top on xcku5p..."
    read_verilog [list fhe_trust_hypervisor.v F1_TOP_MODULEs.v zq_dom_mul.v f1_masked_secure_top.v]
    synth_design -top f1_masked_secure_top -part xcku5p-ffvb676-2-e
    create_clock -name clk -period 26.667 [get_ports clk]
    opt_design
    place_design
    route_design
    write_checkpoint -force $dcp_path
}

# --- Post-Route DONT_TOUCH & Shadow DMR Preservation Audit ---
set rpt [open "${out_dir}/dont_touch_audit.txt" "w"]
puts $rpt "=== POST-ROUTE NETLIST PRESERVATION AUDIT: f1_masked_secure_top ==="

set barrier_cells [get_cells -quiet -hier -filter {IS_PRIMITIVE == 1 && (NAME =~ "*r_p00*" || NAME =~ "*r_p01*" || NAME =~ "*r_p10*" || NAME =~ "*r_p11*")}]
set dt_cells      [get_cells -quiet -hier -filter {DONT_TOUCH == true || DONT_TOUCH == 1}]
set shadow_cells  [get_cells -quiet -hier -filter {IS_PRIMITIVE == 1 && (NAME =~ "*shadow*" || NAME =~ "*sh_*" || NAME =~ "*dmr*")}]
set dom_insts     [get_cells -quiet -hier -filter {REF_NAME =~ "*zq_dom_mul*" || ORIG_REF_NAME =~ "*zq_dom_mul*"}]

puts $rpt "DOM multiplier instances found : [llength $dom_insts]"
foreach c $dom_insts { puts $rpt "  - $c" }

puts $rpt "Barrier FF primitives (r_p00..r_p11) : [llength $barrier_cells]"
puts $rpt "Cells with DONT_TOUCH preserved      : [llength $dt_cells]"
puts $rpt "Shadow/DMR primitive cells preserved : [llength $shadow_cells]"

# Breakdown per barrier register
foreach regname {r_p00 r_p01 r_p10 r_p11} {
    set cnt [llength [get_cells -quiet -hier -filter "IS_PRIMITIVE == 1 && NAME =~ \"*${regname}*\""]]
    puts $rpt "  *${regname}* FFs preserved: $cnt"
}
close $rpt

# --- Export Post-Route Functional Netlist for Gate-Level SAIF ---
write_verilog -force -mode funcsim "${out_dir}/f1_masked_postroute_funcsim.v"
puts ">>> Exported post-route functional netlist."
exit
TCL

vivado -mode batch -nojournal -nolog -source "${OUT_DIR}/step1_audit_and_export.tcl" -tclargs "${EXISTING_DCP}" "${OUT_DIR}"

echo ""
cat "${OUT_DIR}/dont_touch_audit.txt"
echo ""

# ------------------------------------------------------------------
# 2. Simulate Post-Route Functional Netlist in xsim & Dump Gate-Level SAIF
# ------------------------------------------------------------------
echo ">>> Compiling and simulating post-route functional netlist in xsim..."
rm -rf xsim.dir
xvlog -d TARGET_F1_MASKED "${OUT_DIR}/f1_masked_postroute_funcsim.v" "$GLBL_V" saif_work/tb_saif_masked.v > "${OUT_DIR}/xvlog.log"
xelab -debug typical -L unisims_ver -L unimacro_ver -L secureip tb_saif_masked glbl -s sim_f1_masked_postroute > "${OUT_DIR}/xelab.log"

cat << TCL > "${OUT_DIR}/dump_postroute_saif.tcl"
open_saif "${OUT_DIR}/f1_masked_postroute.saif"
log_saif [get_objects -r /tb_saif_masked/dut/*]
run all
close_saif
quit
TCL

xsim sim_f1_masked_postroute -tclbatch "${OUT_DIR}/dump_postroute_saif.tcl" | tee "${OUT_DIR}/xsim_postroute.log" | grep -E "BARRETT|Error|ERROR" || true
ls -lh "${OUT_DIR}/f1_masked_postroute.saif"

# ------------------------------------------------------------------
# 3. Re-run Vivado report_power with Post-Route Gate-Level SAIF
# ------------------------------------------------------------------
DCP_TO_OPEN="${EXISTING_DCP:-${OUT_DIR}/f1_masked_routed.dcp}"
cat << 'TCL' > "${OUT_DIR}/step3_gate_power.tcl"
set dcp_path [lindex $argv 0]
set out_dir  [lindex $argv 1]
open_checkpoint $dcp_path
read_saif -strip_path tb_saif_masked/dut "${out_dir}/f1_masked_postroute.saif"
report_power -file "${out_dir}/f1_masked_postroute_power.rpt"
exit
TCL

echo ">>> Running Vivado report_power with post-route gate-level SAIF..."
vivado -mode batch -nojournal -nolog -source "${OUT_DIR}/step3_gate_power.tcl" -tclargs "$DCP_TO_OPEN" "$OUT_DIR"

echo ""
echo "=== POST-ROUTE GATE-LEVEL SAIF POWER SUMMARY (f1_masked_secure_top) ==="
grep -E "Total On-Chip Power|Dynamic \(W\)|Device Static \(W\)|Confidence Level|Nets Matched" "${OUT_DIR}/f1_masked_postroute_power.rpt" || true
