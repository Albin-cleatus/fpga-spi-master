PYTHON ?= python3
.PHONY: check wave basys3-top basys3-synth clean
check:
	$(PYTHON) scripts/verify.py
	$(MAKE) basys3-top basys3-synth
wave:
	mkdir -p build
	iverilog -g2012 -s spi_master_tb -o build/spi_master_tb rtl/spi_master.sv tb/spi_master_tb.sv
	vvp build/spi_master_tb +vcd
clean:
	rm -rf build
basys3-top:
	mkdir -p build
	iverilog -g2012 -Wall -s basys3_spi_loopback_tb -o build/basys3_spi_loopback_tb rtl/spi_master.sv fpga/basys3/basys3_spi_loopback.sv tb/basys3_spi_loopback_tb.sv
	vvp build/basys3_spi_loopback_tb > build/basys3_simulation.log
	cat build/basys3_simulation.log
basys3-synth:
	mkdir -p build
	yosys -Q -l build/basys3_synthesis.log -p 'read_verilog -sv rtl/spi_master.sv fpga/basys3/basys3_spi_loopback.sv; synth_xilinx -family xc7 -top basys3_spi_loopback; check -assert; stat'
