# Basys 3 SPI pin-loopback qualification

Status: board wrapper simulation and open-source synthesis are exercised by CI. Vivado implementation, timing closure and a physical board trial remain pending. No real SPI peripheral has been qualified.

## Target and wiring

Digilent Basys 3, XC7A35T-1CPG236C, 100 MHz clock (W5), 3.3 V LVCMOS. The unchanged core uses an 8-bit word, divider 50 and three selects (SCK nominally 1 MHz). Pin numbers were cross-checked against the [Digilent master XDC](https://github.com/Digilent/Basys3/blob/master/Resources/XDC/Basys3_Master.xdc). Verify the label of the lab board and header orientation before making any connection.

| Board header pin | Package pin | Signal | Direction |
| --- | --- | --- | --- |
| JA1 | J1 | MOSI | Output |
| JA2 | L2 | MISO | Input (pull-down) |
| JA3 | J2 | SCK | Output |
| JA4 | G2 | CS0_N | Output |
| JA7 | H1 | CS1_N | Output |
| JA8 | K2 | CS2_N | Output |

With the board **powered off**, place one jumper from JA1 (MOSI) to JA2 (MISO). Leave all other JA pins disconnected for the basic test. Never short two outputs, a signal to power, or connect 5 V. No external power supply or slave is needed. For optional observation, attach only high-impedance 3.3 V-compatible analyzer inputs and common ground; do not drive the signals.

## Build / program

From a checked-out repository:

```sh
make check
vivado -mode batch -source fpga/basys3/build.tcl
```

Inspect `build/basys3/timing.rpt`, `drc.rpt` and `utilization.rpt`. Check setup/hold, unconstrained paths, part, and constraints against the hardware. The XDC exempts asynchronous button/MISO arrivals and observable lab outputs; it does not constrain timing to an actual slave. The 1 MHz loopback samples a synchronized input after ample settling time. A real peripheral needs its own timing/voltage qualification.

After a successful implementation, verify wiring, power the board via its normal USB port, select JTAG configuration per the board manual, then:

```sh
vivado -mode batch -source fpga/basys3/program.tcl
```

## Test sequence and acceptance

The wrapper starts at configuration; press and release the center pushbutton to repeat. It sends A5, 3C, 96, 00, FF, 69 (hex) over selects 0, 1, 2, 0, 1, 2 respectively, receiving identical words through the jumper. An additional invalid select (3) must return an error and zero data while the serial outputs remain idle. Each command has a 2048-system-clock watchdog. Final LEDs remain sticky until reset.

| LED | Interpretation |
| --- | --- |
| LD15 | PASS |
| LD14 | FAILED |
| LD13 | Timeout cause (when failed) |
| LD12 | Busy |
| LD11 | Heartbeat |
| LD2:0 | Passed-command count (binary 7 on success) |
| Others | Off |

Acceptance: LD15 and LD2:0 on, LD14:12 off, LD11 toggling. With power removed, disconnect JA1–JA2, repower and reprogram: LD14 on and LD15 off (negative control). Turn power off before restoring the jumper; repeat the positive run. A correct loopback is not proof of every SPI mode, peripheral compatibility, or pin-level timing.

Optional logic-analyzer checks: CS remains low for 8 full 1 MHz clock cycles and a final 0.5 µs hold, approximately 8.5 µs total assertion at 100 MHz system clock. Check SCK idles low, MOSI is MSB first, data is stable at leading edges, and the expected select alone activates. These intervals are predicted from the divider, not physical measurements.

## Hardware evidence (fill only after lab)

| Field | Result |
| --- | --- |
| Board serial/revision and date | Pending |
| Git commit and Vivado version | Pending |
| Design-rule and timing report paths; WNS/WHS | Pending |
| Fitted resource utilization | Pending |
| Positive loopback LED/count | Pending |
| Disconnected jumper rejection | Pending |
| Reset/recovery repeat | Pending |
| Optional analyzer captures of first/last bits, CS and SCK | Pending |
| Tester and notes | Pending |

Retain the reports, photos and measurements locally with the exact commit. Do not mark a test passed without observed evidence.
