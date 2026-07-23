#==============================================================================
# Script: run_sim.do
# Description: ModelSim/QuestaSim simulation script for SHA3
#==============================================================================

# Create library
vlib work

# Compile RTL
vlog -work work ../rtl/keccak_round.v
vlog -work work ../rtl/keccak_f1600.v
vlog -work work ../rtl/sha3_pad.v
vlog -work work ../rtl/sha3_ctrl.v
vlog -work work ../rtl/axi4s_slave.v
vlog -work work ../rtl/axi4s_master.v
vlog -work work ../rtl/apb_slave.v
vlog -work work ../rtl/sha3_sponge.v
vlog -work work ../rtl/sha3_top.v

# Compile TB
vlog -work work ../tb/sha3_tb.v

# Simulate
vsim -voptargs="+acc" work.sha3_tb

# Add waves
add wave -position insertpoint sim:/sha3_tb/u_sha3_top/*

# Run
run -all
