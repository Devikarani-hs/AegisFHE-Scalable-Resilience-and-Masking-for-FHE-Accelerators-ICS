set part "xcku5p-ffvb676-2-e"
set targets [list \
    [list "f1_baseline" "f1_kintex_top"         [list "F1_TOP_MODULEs.v"]] \
    [list "f1_proposed" "f1_secure_top"         [list "fhe_trust_hypervisor.v" "F1_TOP_MODULEs.v" "f1_secure_top.v"]] \
    [list "cl_baseline" "craterlake_kintex_top" [list "CL_TOP_MODULE.v"]] \
    [list "cl_proposed" "cl_secure_top"         [list "fhe_trust_hypervisor.v" "CL_TOP_MODULE.v" "cl_secure_top.v"]] \
]

file mkdir vivado_reports

foreach item $targets {
    set tag   [lindex $item 0]
    set top   [lindex $item 1]
    set files [lindex $item 2]

    puts "\n>>> Running post-route build: $tag ($top) <<<"
    create_project -in_memory -part $part
    foreach f $files {
        read_verilog $f
    }

    synth_design -top $top -part $part -mode out_of_context
    create_clock -name clk -period 26.667 [get_ports clk]

    opt_design
    place_design
    phys_opt_design
    route_design

    report_utilization    -file "vivado_reports/${tag}_util.rpt"
    report_timing_summary -file "vivado_reports/${tag}_timing.rpt"
    report_power          -file "vivado_reports/${tag}_power.rpt"

    close_project
}
puts "\nALL 4 POST-ROUTE BUILDS COMPLETED SUCCESSFULLY."
