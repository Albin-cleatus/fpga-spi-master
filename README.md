# SPI mode-0 master

[![SPI verification](https://github.com/Albin-cleatus/fpga-spi-master/actions/workflows/verify.yml/badge.svg)](https://github.com/Albin-cleatus/fpga-spi-master/actions/workflows/verify.yml)

A synthesizable, single-clock SystemVerilog SPI controller with configurable word width, clock division and multiple active-low chip selects. A ready/valid command interface accepts an entire transmit word. A buffered response remains available under downstream backpressure. The core is suitable for learning and evaluating digital peripheral controller design, independent simulation and FPGA synthesis.

## Quick start

Use Linux or WSL with Python 3, Icarus Verilog and Yosys.

```sh
sudo apt-get update
sudo apt-get install -y python3 make iverilog yosys
git clone https://github.com/Albin-cleatus/fpga-spi-master.git
cd fpga-spi-master
make check
make wave
```

The first target checks five simulation and generic synthesis configurations, a bounded formal transaction model, and the Basys 3 loopback wrapper simulation and Artix-7 technology mapping. The second generates a waveform at `build/spi_master.vcd` for inspection with GTKWave or another VCD viewer. Simulation, formal and synthesis logs are retained under `build/` and uploaded by CI.

## Architecture

```mermaid
flowchart LR
    C[Command ready/valid] --> L[Latch TX and chip select]
    L --> T[Clock divider and transaction FSM]
    L --> S[TX shift register]
    S --> MOSI[MOSI]
    T --> CLK[SCK and CS]
    MISO[MISO] --> R[RX shift register]
    T --> R
    R --> B[Response register]
    B --> H[Response ready/valid]
    H -. backpressure .-> L
```

All state advances on the rising edge of the system clock. SCK is an output signal, so there are no fabric registers clocked by SCK.

| Parameter | Supported configuration |
| --- | --- |
| `WORD_BITS` | 1 to 32 bits; default 8; MSB first |
| `CLK_DIV` | Positive integer; default 4 system clocks per SCK half-period |
| `CS_COUNT` | 1 to 16 active-low chip selects; default 2 |
| `CS_BITS` | Derived minimum selector width, at least 1 bit |

The mode is fixed to CPOL=0 and CPHA=0. SCK idles low. MOSI and the selected CS are established before the first SCK rising edge. MISO is sampled on each rising SCK edge. MOSI advances at the following falling edge. CS stays low for an additional half-period after the last falling edge, then the received word is committed to the response register.

## Integration contract

| Port | Direction | Contract |
| --- | --- | --- |
| clk | In | System clock |
| rst | In | Active-high synchronous reset, masks both interface handshakes while high |
| cmd_valid, cmd_ready | In, out | Command transfer on a rising clk edge when both are asserted |
| cmd_tx, cmd_cs | In | Word and zero-based chip index, stable with valid until transfer |
| rsp_valid, rsp_ready | Out, in | Response transfer on a rising clk edge when both are asserted |
| rsp_rx, rsp_error | Out | Received word or invalid-selector error; stable while response is valid and stalled |
| sck, mosi, cs_n | Out | Mode-0 serial bus |
| miso | In | Return bit from the selected peripheral |

A transaction begins only after a command transfer and no additional commands are accepted until the response is consumed. A selector outside the configured range yields an error response with `rsp_rx=0`, leaving SCK low and every CS high. A valid selector activates exactly one CS. The source is expected to drive known control values and hold its command fields during backpressure.

Reset clears the transaction, deasserts every CS, drives SCK and MOSI low, and discards any pending response at the next rising clk edge. A reset during a command can abort a partial external peripheral transaction; the caller must account for any side effects at the slave.

For `D=CLK_DIV` and `W=WORD_BITS`, SCK frequency is `f_clk/(2D)` during a transfer. If a command is accepted at system edge zero, first SCK rise is edge `D`, final SCK fall is edge `2WD`, and response posting is edge `(2W+1)D`. With an always-ready response sink, the minimum interval to the next command acceptance is `(2W+1)D+2` system clocks. The resulting CS-high interval is at least two clocks, subject to the caller holding off its next command if the slave needs a longer interval.

Example: a 50 MHz system clock and `CLK_DIV=5` produce a nominal 5 MHz SCK. With an 8-bit word, CS is low for 85 system clocks (1.70 us), and the ideal minimum command spacing is 87 clocks (1.74 us). These are calculated logic-level intervals; board timing remains device dependent.

## Verification and evidence

| Configuration (bits / divider / CS) | Checked complete words | Checked SPI edges | Generic mapped cells |
| --- | ---: | ---: | ---: |
| 1 / 1 / 1 | 136 | 272 | 66 |
| 8 / 2 / 3 | 142 | 2,272 | 185 |
| 7 / 3 / 5 | 148 | 2,072 | 192 |
| 16 / 5 / 4 | 145 | 4,640 | 265 |
| 32 / 13 / 16 | 181 | 11,584 | 468 |

Local execution checked **752 complete serial words and 20,840 SPI edges** across the five configurations. It exercised rails, alternating patterns, seeded random payloads, each legal chip-select, five invalid-chip transactions, response backpressure and 25 reset scenarios. All five configurations passed Yosys synthesis and structural checks. A 16-step bounded formal check on a two-bit configuration also compares exact transaction timing, chip selection, MSB-first transmit bits, rising-edge receive bits, and response contents with an independent clock-age model. All seven invalid parameter sets are rejected. [Reproduction and measurement details](docs/verification.md).

## Design boundaries and next steps

The controller supports a single word per assertion of CS. SPI modes 1 to 3, runtime divider changes, variable-width commands, DMA, multiword CS frames and clock-domain crossing clients are outside the current interface. Devices requiring CS-minimum inactive time, MOSI setup/hold or MISO propagation constraints must be checked against their datasheet and the selected FPGA clock/board. The [Basys 3 lab target](docs/basys3-bringup.md) is a dedicated pin-loopback qualification using a single JA1-to-JA2 jumper, with a 100 MHz clock, 1 MHz nominal SCK, three select outputs, seven self-test commands, sticky LEDs and a watchdog. It does not alter the core. Real slave integration needs device-specific timing constraints, voltage compatibility and verification. No physical hardware test, vendor fit, Fmax, power or compliance claim is made.

## Repository guide

- [RTL controller](rtl/spi_master.sv)
- [Self-checking simulation](tb/spi_master_tb.sv)
- [Bounded formal property](formal/spi_protocol.sv)
- [Verification runner](scripts/verify.py)
- [Verification record](docs/verification.md)
- [Basys 3 wiring, implementation and lab acceptance](docs/basys3-bringup.md)

Project direction and ownership belong to Albin Cleatus. The implementation, tests and documentation were developed with Codex assistance. Distributed under the [MIT License](LICENSE).
