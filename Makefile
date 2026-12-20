PYTHON ?= python3
.PHONY: check wave clean
check:
	$(PYTHON) scripts/verify.py
wave:
	mkdir -p build
	iverilog -g2012 -s spi_master_tb -o build/spi_master_tb rtl/spi_master.sv tb/spi_master_tb.sv
	vvp build/spi_master_tb +vcd
clean:
	rm -rf build
