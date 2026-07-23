#==============================================================================
# Script: syn.tcl
# Description: Synthesis script for Design Compiler
#==============================================================================

# Set libraries
set TARGET_LIBRARY "your_tech_lib.db"
set LINK_LIBRARY "* $TARGET_LIBRARY"

# Read RTL
analyze -format verilog {
    ../rtl/keccak_round.v
    ../rtl/keccak_f1600.v
    ../rtl/sha3_pad.v
    ../rtl/sha3_ctrl.v
    ../rtl/axi4s_slave.v
    ../rtl/axi4s_master.v
    ../rtl/apb_slave.v
    ../rtl/sha3_sponge.v
    ../rtl/sha3_top.v
}

elaborate sha3_top

# Constraints
create_clock -period 5 -name clk [get_ports aclk]
set_input_delay -clock clk 2 [all_inputs]
set_output_delay -clock clk 2 [all_outputs]

# Compile
compile_ultra

# Reports
report_timing > reports/timing.rpt
report_area > reports/area.rpt
report_power > reports/power.rpt

# Netlist
write -format verilog -hierarchy -output netlists/sha3_top.v
write_sdf sdf/sha3_top.sdf
write_sdc sdc/sha3_top.sdc
