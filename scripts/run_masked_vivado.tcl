set part "xcku5p-ffvb676-2-e"
set targets [list \
    [list "f1_masked" "f1_masked_secure_top" [list "zq_dom_mul.v" "fhe_trust_hypervisor.v" "F1_TOP_MODULEs.v" "f1_masked_secure_top.v"]] \
    [list "cl_masked" "cl_masked_secure_top" [list "zq_dom_mul.v" "fhe_trust_hypervisor.v" "CL_TOP_MODULE.v" "cl_masked_secure_top.v"]] \
]

foreach item $targets {
    set tag   [lindex $item 0]
    set top   [lindex $item 1]
    set files [lindex $item 2]

    puts "\n>>> Post-Route + SAIF Power: $tag ($top) <<<"
    create_project -in_memory -part $part
    foreach f $files { read_verilog $f }
    synth_design -top $top -part $part -mode out_of_context
    create_clock -name clk -period 26.667 [get_ports clk]
    opt_design
    place_design
    phys_opt_design
    route_design

    write_checkpoint -force "vivado_reports/${tag}_routed.dcp"
    report_utilization    -file "vivado_reports/${tag}_util.rpt"
    report_timing_summary -file "vivado_reports/${tag}_timing.rpt"
    read_saif -strip_path tb_saif_masked/dut "vivado_reports/${tag}.saif"
    report_power          -file "vivado_reports/${tag}_saif_power.rpt"
    close_project
}
puts "\nMASKED POST-ROUTE BUILDS COMPLETED."
