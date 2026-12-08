set part "xcku5p-ffvb676-2-e"
set targets [list \
    [list "f1_baseline" "f1_kintex_top"         [list "F1_TOP_MODULEs.v"]] \
    [list "f1_proposed" "f1_secure_top"         [list "fhe_trust_hypervisor.v" "F1_TOP_MODULEs.v" "f1_secure_top.v"]] \
    [list "cl_baseline" "craterlake_kintex_top" [list "CL_TOP_MODULE.v"]] \
    [list "cl_proposed" "cl_secure_top"         [list "fhe_trust_hypervisor.v" "CL_TOP_MODULE.v" "cl_secure_top.v"]] \
]

foreach item $targets {
    set tag   [lindex $item 0]
    set top   [lindex $item 1]
    set files [lindex $item 2]
    set dcp   "vivado_reports/${tag}_routed.dcp"

    puts "\n>>> Post-Route + SAIF Power: $tag ($top) <<<"
    if {[file exists $dcp]} {
        puts "Reusing existing routed checkpoint: $dcp"
        open_checkpoint $dcp
    } else {
        create_project -in_memory -part $part
        foreach f $files { read_verilog $f }
        synth_design -top $top -part $part -mode out_of_context
        create_clock -name clk -period 26.667 [get_ports clk]
        opt_design
        place_design
        phys_opt_design
        route_design
        write_checkpoint -force $dcp
        report_utilization    -file "vivado_reports/${tag}_util.rpt"
        report_timing_summary -file "vivado_reports/${tag}_timing.rpt"
    }

    read_saif -strip_path tb_saif/dut "vivado_reports/${tag}.saif"
    report_power -file "vivado_reports/${tag}_saif_power.rpt"
    close_project
}
puts "\nALL 4 SAIF-ANNOTATED POST-ROUTE BUILDS COMPLETED."
