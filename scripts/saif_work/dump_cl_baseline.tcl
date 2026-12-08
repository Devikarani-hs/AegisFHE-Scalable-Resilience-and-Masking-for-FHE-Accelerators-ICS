open_saif "vivado_reports/cl_baseline.saif"
log_saif [get_objects -r /tb_saif/dut/*]
run all
close_saif
quit
