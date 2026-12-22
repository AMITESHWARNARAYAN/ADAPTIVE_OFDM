# OpenSTA / OpenROAD Timing and Power Script for SKY130 at 25 MHz
read_lef /OpenROAD-flow-scripts/flow/platforms/sky130hd/lef/sky130_fd_sc_hd.tlef
read_lef /OpenROAD-flow-scripts/flow/platforms/sky130hd/lef/sky130_fd_sc_hd_merged.lef
read_liberty synthesis/pdk/sky130_fd_sc_hd__tt_025C_1v80.lib
read_verilog synthesis/adaptive_ofdm_top_netlist_sky130.v
link_design adaptive_ofdm_top

create_clock -name clk -period 40.0 [get_ports clk]

set_input_delay -clock clk 2.0 [all_inputs]
set_output_delay -clock clk 2.0 [all_outputs]

report_checks -path_delay max -digits 3
report_worst_slack -max
report_tns

report_power
