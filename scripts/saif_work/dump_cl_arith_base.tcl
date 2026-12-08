open_saif "vivado_reports/cl_arith_base.saif"
log_saif [get_objects -r /tb_saif_arith_base/dut/*]
run all
close_saif
quit
