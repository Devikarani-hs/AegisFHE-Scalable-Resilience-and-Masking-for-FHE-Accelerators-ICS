open_saif "vivado_reports/cl_masked.saif"
log_saif [get_objects -r /tb_saif_masked/dut/*]
run all
close_saif
quit
