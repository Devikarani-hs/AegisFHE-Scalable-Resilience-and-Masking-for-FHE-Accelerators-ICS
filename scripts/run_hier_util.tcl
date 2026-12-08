set part "xcku5p-ffvb676-2-e"
set targets [list \
    [list "f1_proposed" "f1_secure_top" [list "fhe_trust_hypervisor.v" "F1_TOP_MODULEs.v" "f1_secure_top.v"]] \
    [list "cl_proposed" "cl_secure_top" [list "fhe_trust_hypervisor.v" "CL_TOP_MODULE.v" "cl_secure_top.v"]] \
]

foreach item $targets {
    set tag   [lindex $item 0]
    set top   [lindex $item 1]
    set files [lindex $item 2]

    create_project -in_memory -part $part
    foreach f $files { read_verilog $f }
    synth_design -top $top -part $part -mode out_of_context
    create_clock -name clk -period 26.667 [get_ports clk]
    opt_design
    place_design
    route_design

    report_utilization -hierarchical -hierarchical_depth 3 -file "vivado_reports/${tag}_hier_util.rpt"
    close_project
}
