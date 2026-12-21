# Digilent Basys 3 Rev B master XDC pin labels. Artix-7 XC7A35T-1CPG236C.
# Reference: https://github.com/Digilent/Basys3/blob/master/Resources/XDC/Basys3_Master.xdc
set_property -dict {PACKAGE_PIN W5 IOSTANDARD LVCMOS33} [get_ports clk]
create_clock -name sys_clk -period 10.000 [get_ports clk]
set_property -dict {PACKAGE_PIN U18 IOSTANDARD LVCMOS33} [get_ports btnC]
# JA1 output MOSI -> JA2 input MISO (single jumper)
set_property -dict {PACKAGE_PIN J1 IOSTANDARD LVCMOS33 DRIVE 4 SLEW SLOW} [get_ports spi_mosi]
set_property -dict {PACKAGE_PIN L2 IOSTANDARD LVCMOS33 PULLDOWN TRUE} [get_ports spi_miso]
set_property -dict {PACKAGE_PIN J2 IOSTANDARD LVCMOS33 DRIVE 4 SLEW SLOW} [get_ports spi_sck]
set_property -dict {PACKAGE_PIN G2 IOSTANDARD LVCMOS33 DRIVE 4 SLEW SLOW} [get_ports {spi_cs_n[0]}]
set_property -dict {PACKAGE_PIN H1 IOSTANDARD LVCMOS33 DRIVE 4 SLEW SLOW} [get_ports {spi_cs_n[1]}]
set_property -dict {PACKAGE_PIN K2 IOSTANDARD LVCMOS33 DRIVE 4 SLEW SLOW} [get_ports {spi_cs_n[2]}]
set_property -dict {PACKAGE_PIN U16 IOSTANDARD LVCMOS33} [get_ports {led[0]}]
set_property -dict {PACKAGE_PIN E19 IOSTANDARD LVCMOS33} [get_ports {led[1]}]
set_property -dict {PACKAGE_PIN U19 IOSTANDARD LVCMOS33} [get_ports {led[2]}]
set_property -dict {PACKAGE_PIN V19 IOSTANDARD LVCMOS33} [get_ports {led[3]}]
set_property -dict {PACKAGE_PIN W18 IOSTANDARD LVCMOS33} [get_ports {led[4]}]
set_property -dict {PACKAGE_PIN U15 IOSTANDARD LVCMOS33} [get_ports {led[5]}]
set_property -dict {PACKAGE_PIN U14 IOSTANDARD LVCMOS33} [get_ports {led[6]}]
set_property -dict {PACKAGE_PIN V14 IOSTANDARD LVCMOS33} [get_ports {led[7]}]
set_property -dict {PACKAGE_PIN V13 IOSTANDARD LVCMOS33} [get_ports {led[8]}]
set_property -dict {PACKAGE_PIN V3 IOSTANDARD LVCMOS33} [get_ports {led[9]}]
set_property -dict {PACKAGE_PIN W3 IOSTANDARD LVCMOS33} [get_ports {led[10]}]
set_property -dict {PACKAGE_PIN U3 IOSTANDARD LVCMOS33} [get_ports {led[11]}]
set_property -dict {PACKAGE_PIN P3 IOSTANDARD LVCMOS33} [get_ports {led[12]}]
set_property -dict {PACKAGE_PIN N3 IOSTANDARD LVCMOS33} [get_ports {led[13]}]
set_property -dict {PACKAGE_PIN P1 IOSTANDARD LVCMOS33} [get_ports {led[14]}]
set_property -dict {PACKAGE_PIN L1 IOSTANDARD LVCMOS33} [get_ports {led[15]}]

# Button and MISO enter dedicated synchronizer/reset stages.
set_false_path -from [get_ports {btnC spi_miso}]
# The remaining outputs are observable lab test points (no external clocked receiver).
# These exceptions do NOT establish timing closure with a real SPI peripheral.
set_false_path -to [get_ports {led[*] spi_sck spi_mosi spi_cs_n[*]}]
