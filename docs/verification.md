# SPI master verification record

## Acceptance matrix

| Requirement | Verification approach |
| --- | --- |
| SCK idle low, MSB-first mode 0 | Pin-level scoreboard checks CS, clock, transmitted data and every sample edge against command/response test vectors. The testbench deliberately changes MISO after the rising edge to expose a trailing-edge sampling defect. |
| Divider and framing | Check every system edge, including first half-period setup, trailing edge and post-word CS hold; sweep divider values 1, 2, 3, 5 and 13. |
| Width and chip selection | Widths 1, 7, 8, 16 and 32, every legal CS in each configuration, non-power-of-two selections and all their invalid encodings. |
| Command and response contract | Confirm latched inputs can change after acceptance, response holds while stalled, an offered command remains blocked until pending response retires, and a ready sink can consume exactly once. |
| Reset | Mask both handshakes during reset, abort before first serial edge, during SCK-high phase and during post-clock hold, clear a pending response, and complete a new transaction afterward. |
| Parameter validation | Seven illegal width/divider/CS/selector-width sets must fail elaboration or the explicit parameter guard. |
| Synthesizability | Yosys generic mapping, structural `check -assert`, no inferred latches in mapped design. |
| Bounded transaction model | Actual two-bit controller, divider 1, three CS, arbitrary binary inputs across 16 steps after initial reset. An independent model tracks clock age after command acceptance and captured input bits, checking exact timing, selected chip, MOSI order, rising-edge MISO, response contents, outstanding-command conservation, reset masking and stalled response stability. |

## Local execution record

Executed 21 December 2026 on WSL Ubuntu 24.04: Icarus Verilog 12.0 stable, Yosys 0.33 (git sha1 2584903a060). Both `make check` and `make wave` completed successfully. The simulation uses a fixed xorshift32 seed and reproducible directed words.

| Word bits | Divider | CS count | Completed words | Checked edges | Invalid-selector responses | Reset scenarios | Generic cells |
| ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| 1 | 1 | 1 | 136 | 272 | 1 | 5 | 66 |
| 8 | 2 | 3 | 142 | 2272 | 1 | 5 | 185 |
| 7 | 3 | 5 | 148 | 2072 | 3 | 5 | 192 |
| 16 | 5 | 4 | 145 | 4640 | 0 | 5 | 265 |
| 32 | 13 | 16 | 181 | 11584 | 0 | 5 | 468 |
| Total | | | 752 | 20840 | 5 | 25 | |

Completed words count full serial transfers checked by the scoreboard, including a response subsequently discarded by reset. Partial aborts are separately covered by reset checks. These counts are functional test counts, not statement or branch coverage. The generic cell counts are tool-dependent, not FPGA LUT counts, timing or area. The example waveform target also ran the 8-bit/divider-4/3-CS setup, producing 142 complete checked words.

The bounded SAT solver reported SUCCESS (no counterexample) for the reset-initialized 16-step proof. After the transaction scoreboard was added, `make check` passed again. The proof independently expects immediate error responses for illegal selections and a valid response exactly five clocks after acceptance for legal selections, unless reset aborts the command. It also verifies the selected chip, bit order and data independently of simulation. It does not establish unbounded control or data equivalence for every parameter combination.

A local negative-control experiment moved MISO sampling from the rising to the falling edge in a temporary RTL copy without modifying the repository source. The 8-bit testbench rejected the first affected response (`got 00 expected ff`). This demonstrates detection of an incorrect sample-edge implementation.

Two additional temporary RTL mutations inverted the sampled MISO bit and selected the least-significant transmit bit instead of the most-significant bit. The bounded SAT proof rejected both mutations. The source RTL remains unchanged.

## Reproduce

```sh
make check
make wave
```

On each run the script saves tool versions, compilation and simulation logs, synthesis reports and the bounded formal solver log in the build directory. The VCD records the complete example testbench. CI runs the same entry points and retains logs and waveforms as an artifact. Inspect the per-configuration synthesis logs for cell counts and the solver transcript for the explicit success message.

The separate [Basys 3 pin-loopback qualification](basys3-bringup.md) adds a synthesizable board self-test, a pin-level testbench covering all six frames plus invalid selector, stuck-low/stuck-high negative controls, timeout and reset recovery, and Artix-7 Yosys technology mapping (`make basys3-top basys3-synth`, also part of `make check`). Physical validation still requires Vivado implementation and observed LED results; real peripheral timing must be constrained using that slave's datasheet. No physical result is included here.
