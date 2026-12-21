"""Run parameterized SPI simulations and generic synthesis with retained logs."""
import shutil
import subprocess
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
BUILD = ROOT / "build"
CONFIGURATIONS = [(1, 1, 1), (8, 2, 3), (7, 3, 5), (16, 5, 4), (32, 13, 16)]
INVALID_PARAMETERS = [
    {"WORD_BITS": 0}, {"WORD_BITS": 33}, {"CLK_DIV": 0},
    {"CLK_DIV": -1}, {"CS_COUNT": 0}, {"CS_COUNT": 17},
    {"CS_COUNT": 3, "CS_BITS": 1},
]


def run(command, log):
    result = subprocess.run(command, cwd=ROOT, text=True, capture_output=True, timeout=120)
    log.write_text(result.stdout + result.stderr, encoding="utf-8")
    if result.returncode:
        raise RuntimeError(f"Command failed ({result.returncode}): {command}; see {log}")
    return result.stdout


def reject_invalid_parameters():
    for index, params in enumerate(INVALID_PARAMETERS):
        stem = f"invalid_{index}"
        image = BUILD / f"{stem}.vvp"
        command = (
            ["iverilog", "-g2012", "-s", "spi_master", "-o", str(image)]
            + [f"-Pspi_master.{key}={value}" for key, value in params.items()]
            + ["rtl/spi_master.sv"]
        )
        compiled = subprocess.run(command, cwd=ROOT, text=True, capture_output=True, timeout=30)
        log = compiled.stdout + compiled.stderr
        if compiled.returncode == 0:
            result = subprocess.run(["vvp", str(image)], cwd=ROOT, text=True,
                                    capture_output=True, timeout=30)
            log += result.stdout + result.stderr
            (BUILD / f"{stem}.log").write_text(log, encoding="utf-8")
            if result.returncode == 0 or "Unsupported SPI master parameters" not in log:
                raise RuntimeError(f"Invalid parameters unexpectedly accepted: {params}")
        else:
            # Some invalid port widths fail at elaboration before a DUT exists.
            (BUILD / f"{stem}.log").write_text(log, encoding="utf-8")
    print(f"PASS rejected {len(INVALID_PARAMETERS)} invalid parameter sets")


def main():
    for tool in ("iverilog", "vvp", "yosys"):
        if shutil.which(tool) is None:
            raise SystemExit(f"Missing required tool: {tool}")
    BUILD.mkdir(exist_ok=True)
    run(["iverilog", "-V"], BUILD / "iverilog-version.log")
    run(["yosys", "-V"], BUILD / "yosys-version.log")
    run(
        ["yosys", "-Q", "-p",
         "read_verilog -sv rtl/spi_master.sv formal/spi_protocol.sv; "
         "prep -top spi_protocol -flatten; "
         "sat -seq 16 -set-at 1 rst 1 -prove-skip 1 -prove ok 1 -verify -timeout 60"],
        BUILD / "protocol_bounded.log",
    )
    print("PASS bounded exact transaction timing/data and protocol safety (16 steps from reset, width=2, divider=1, CS=3)")
    for width, divider, selects in CONFIGURATIONS:
        label = f"w{width}_d{divider}_cs{selects}"
        parameters = {"WORD_BITS": width, "CLK_DIV": divider, "CS_COUNT": selects}
        image = BUILD / f"{label}.vvp"
        run(
            ["iverilog", "-g2012", "-Wall", "-s", "spi_master_tb", "-o", str(image)]
            + [f"-Pspi_master_tb.{key}={value}" for key, value in parameters.items()]
            + ["rtl/spi_master.sv", "tb/spi_master_tb.sv"],
            BUILD / f"{label}_compile.log",
        )
        output = run(["vvp", str(image)], BUILD / f"{label}_simulation.log")
        summary = [line for line in output.splitlines() if line.startswith("PASS ")]
        if len(summary) != 1:
            raise RuntimeError(f"Missing simulation acceptance summary: {label}")
        print(summary[0])
        yosys_parameters = " ".join(f"-set {key} {value}" for key, value in parameters.items())
        run(
            ["yosys", "-Q", "-p",
             f"read_verilog -sv rtl/spi_master.sv; chparam {yosys_parameters} spi_master; "
             "synth -top spi_master; check -assert; select -assert-none t:$_DLATCH_* t:$dlatch; stat"],
            BUILD / f"{label}_synthesis.log",
        )
        print(f"PASS generic synthesis and structural check {label}")
    reject_invalid_parameters()


if __name__ == "__main__":
    main()
