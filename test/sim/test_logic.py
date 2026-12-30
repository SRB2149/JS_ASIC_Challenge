import os
from pathlib import Path
import subprocess

from cocotb.triggers import ClockCycles, RisingEdge, Timer


ASM_DIR = Path(
    os.environ.get("BYTER_ASM_DIR", Path(__file__).resolve().parent / "asm")
)
ASM_BIN = Path(
    os.environ.get("BYTER_ASM_BIN", Path(__file__).resolve().parent / "byter-asm")
)


def assemble(program, program_dir=ASM_DIR):
    """Assemble one .s file and return its 16-bit instruction words."""
    asm_path = Path(program_dir) / program
    if not asm_path.is_file():
        raise FileNotFoundError(f"assembly program not found: {asm_path}")
    if not ASM_BIN.is_file():
        raise FileNotFoundError(f"assembler not found: {ASM_BIN}")

    result = subprocess.run(
        [str(ASM_BIN)],
        input=asm_path.read_text(),
        text=True,
        capture_output=True,
    )
    if result.returncode != 0 or result.stderr.strip():
        raise AssertionError(
            f"failed to assemble {asm_path}:\n{result.stderr.strip()}"
        )
    return [int(line, 16) for line in result.stdout.split()]


async def _clear_and_load(dut, words):
    dut.load_clear.value = 1
    await RisingEdge(dut.clk)
    dut.load_clear.value = 0

    for addr, word in enumerate(words):
        dut.load_imem_addr.value = addr
        dut.load_imem_data.value = word
        dut.load_imem_write.value = 1
        await RisingEdge(dut.clk)
    dut.load_imem_write.value = 0


async def read_dmem(dut, addr):
    dut.debug_addr.value = addr
    await Timer(1, unit="ns")
    return int(dut.debug_data.value)


async def run_program(dut, program, expected, program_dir=ASM_DIR):
    """Assemble, load and run the program"""
    words = assemble(program, program_dir)

    dut.reset.value = 1
    dut.hold.value = 0
    dut.debug_addr.value = 0
    dut.load_imem_write.value = 0
    dut.load_dmem_write.value = 0
    dut.load_clear.value = 0
    await ClockCycles(dut.clk, 3)

    await _clear_and_load(dut, words)
    await ClockCycles(dut.clk, 1)
    dut.reset.value = 0

    last_pc = -1
    same_pc_cycles = 0
    for cycle in range(4096):
        await RisingEdge(dut.clk)
        await Timer(1, unit="ns")
        pc = int(dut.line_addr.value)
        if pc == last_pc:
            same_pc_cycles += 1
        else:
            same_pc_cycles = 0
        last_pc = pc
        if same_pc_cycles >= 2:
            break
    else:
        raise AssertionError(f"{program}: did not halt, PC={last_pc}")

    dut._log.info(
        "%s halted at PC=%d after %d cycles", program, last_pc, cycle + 1
    )

    for addr, value in expected.items():
        got = await read_dmem(dut, addr)
        dut._log.info("dmem[0x%02x] = %d (expected %d)", addr, got, value)
        assert got == value, (
            f"{program}: dmem[0x{addr:02x}]: got {got}, expected {value}"
        )
