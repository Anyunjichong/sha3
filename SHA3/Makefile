#==============================================================================
# Makefile: SHA3 Project
#==============================================================================

# Directories
RTL_DIR = rtl
TB_DIR = tb
SIM_DIR = sim
SCRIPTS_DIR = scripts

# RTL files
RTL_FILES = \
    $(RTL_DIR)/keccak_round.v \
    $(RTL_DIR)/keccak_f1600.v \
    $(RTL_DIR)/sha3_pad.v \
    $(RTL_DIR)/sha3_ctrl.v \
    $(RTL_DIR)/axi4s_slave.v \
    $(RTL_DIR)/axi4s_master.v \
    $(RTL_DIR)/apb_slave.v \
    $(RTL_DIR)/sha3_sponge.v \
    $(RTL_DIR)/sha3_top.v

TB_FILES = $(TB_DIR)/sha3_tb.v

# Simulation
SIMULATOR = iverilog
SIM_FLAGS = -o $(SIM_DIR)/sha3_sim -g2005

.PHONY: all sim clean

all: sim

sim: $(SIM_DIR)/sha3_sim
	$(SIM_DIR)/sha3_sim

$(SIM_DIR)/sha3_sim): $(RTL_FILES) $(TB_FILES)
	$(SIMULATOR) $(SIM_FLAGS) $(RTL_FILES) $(TB_FILES)

clean:
	rm -rf $(SIM_DIR)/*.vcd $(SIM_DIR)/*.sim
