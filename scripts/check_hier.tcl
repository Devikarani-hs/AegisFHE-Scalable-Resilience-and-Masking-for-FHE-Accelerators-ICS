foreach tag {cl_baseline cl_proposed} {
    set dcp "vivado_reports/${tag}_routed.dcp"
    if {[file exists $dcp]} {
        open_checkpoint $dcp
        report_utilization -hierarchical -hierarchical_depth 2 -file "vivado_reports/${tag}_hier_util.rpt"
        close_project
    } else {
        puts "MISSING CHECKPOINT: $dcp"
    }
}
