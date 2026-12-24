BASE_DIR=$(abspath ./)

CONFIG?=rvtsoc
FPGA_FREQ ?= 50
FPGA_DMA ?= xdma
FPGA_ILA ?= 0
FPGA_ILA_DEPTH ?= 4096
FPGA_DFX ?= 0
DFX_TRANSPORT ?= mcap
export FPGA_FREQ FPGA_DMA FPGA_ILA FPGA_ILA_DEPTH FPGA_DFX DFX_TRANSPORT

ifneq ($(filter $(FPGA_DMA),xdma qdma),$(FPGA_DMA))
$(error FPGA_DMA must be xdma or qdma)
endif

ifneq ($(filter $(FPGA_ILA),0 1),$(FPGA_ILA))
$(error FPGA_ILA must be 0 or 1)
endif

$(info FPGA_FREQ = $(FPGA_FREQ))
$(info FPGA_DMA = $(FPGA_DMA))
$(info FPGA_ILA = $(FPGA_ILA))
$(info FPGA_ILA_DEPTH = $(FPGA_ILA_DEPTH))

CONFIG_TCL=tcl/config.tcl
CONFIGS_DIR=$(BASE_DIR)/tcl/configs
TARGET_CONFIG_TCL=$(CONFIGS_DIR)/$(CONFIG).tcl

TCL_DIR=$(BASE_DIR)/tcl
PROJECT_NAME=npu-axvu13p$(if $(filter 1,$(FPGA_ILA)),-ila)$(if $(filter 1,$(FPGA_DFX)),-dfx$(if $(filter jtag,$(DFX_TRANSPORT)),-jtag))
PROJECT_DIR=$(BASE_DIR)/$(PROJECT_NAME)
SYN_DIR=$(PROJECT_DIR)/$(PROJECT_NAME).runs/synth_1

OUT_DIR=$(BASE_DIR)/out$(if $(filter 1,$(FPGA_ILA)),/ila)$(if $(filter 1,$(FPGA_DFX)),/dfx)
OUT_SYN_DIR=$(OUT_DIR)/syn
OUT_IMPL_DIR=$(OUT_DIR)/impl

FLASH_BIT ?= $(OUT_IMPL_DIR)/soc_wrapper.bit
FLASH_SIZE_MIB ?= 256
FLASH_OUT_DIR ?= $(basename $(FLASH_BIT))-flash

.PHONY: default gen-prj syn config

default: gen-prj

config:
	cp $(TARGET_CONFIG_TCL) $(CONFIG_TCL)

$(CONFIG_TCL):
	$(MAKE) config

gen-prj: | $(if $(filter 1,$(FPGA_DFX)),,$(CONFIG_TCL))
	cd $(TCL_DIR) && ./gen_prj.tcl

$(PROJECT_DIR):
	$(MAKE) gen-prj

syn: | $(PROJECT_DIR)
	rm -rf $(OUT_SYN_DIR)
	cd $(TCL_DIR) && ./syn.tcl
	mkdir -p $(OUT_SYN_DIR)
	rsync -av $(PROJECT_DIR)/$(PROJECT_NAME).runs/ $(OUT_SYN_DIR)/

$(SYN_DIR):
	$(MAKE) syn

impl: | $(SYN_DIR)
	rm -rf $(OUT_IMPL_DIR)
	cd $(TCL_DIR) && ./impl.tcl
	mkdir -p $(OUT_IMPL_DIR)
	rsync -av $(PROJECT_DIR)/$(PROJECT_NAME).runs/impl_1/ $(OUT_IMPL_DIR)/

DFX_FLOW_DIR ?= $(abspath $(BASE_DIR)/../dfx)
export DFX_FLOW_DIR
-include $(DFX_FLOW_DIR)/board.mk

.PHONY: flash
flash:
	vivado -mode batch -source "$(TCL_DIR)/write_flash.tcl" -tclargs "$(FLASH_BIT)" "$(FLASH_SIZE_MIB)" "$(FLASH_OUT_DIR)"
