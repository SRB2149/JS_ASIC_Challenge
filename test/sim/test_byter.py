import cocotb

from test_logic import run_program


@cocotb.test()
async def test_demo(dut):
    """add/sub and a DMEM store/load round trip."""
    await run_program(dut, "demo.s", {0x00: 12, 0x01: 2, 0x02: 14})


@cocotb.test()
async def test_add(dut):
    await run_program(dut, "add.s", {0x00: 7})


@cocotb.test()
async def test_sub(dut):
    await run_program(dut, "sub.s", {0x00: 7})


@cocotb.test()
async def test_logic(dut):
    await run_program(
        dut,
        "logic.s",
        {0x00: 0x03, 0x01: 0x3F, 0x02: 0x3C, 0x03: 0xF0},
    )


@cocotb.test()
async def test_mask(dut):
    await run_program(dut, "mask.s", {0x00: 0x0C})


@cocotb.test()
async def test_loop(dut):
    await run_program(dut, "loop.s", {0x00: 5})


@cocotb.test()
async def test_shifts(dut):
    await run_program(
        dut,
        "shifts.s",
        {0x00: 0x02, 0x01: 0x40, 0x02: 0xC0, 0x03: 0x03},
    )


@cocotb.test()
async def test_rev(dut):
    await run_program(dut, "rev.s", {0x00: 0x80, 0x01: 0xF0, 0x02: 0xA5})


@cocotb.test()
async def test_compare(dut):
    await run_program(
        dut,
        "compare.s",
        {
            0x00: 0x00,
            0x01: 0x00,
            0x02: 0xFF,
            0x03: 0xFF,
            0x04: 0x00,
            0x05: 0xFF,
        },
    )


@cocotb.test()
async def test_r0_zero(dut):
    await run_program(
        dut,
        "r0_zero.s",
        {0x00: 0x00, 0x01: 0x55, 0x02: 0x00, 0x03: 0xAB},
    )


@cocotb.test()
async def test_mask_imm(dut):
    await run_program(dut, "mask_imm.s", {0x00: 0x4E, 0x01: 0x5A, 0x02: 0x50})


@cocotb.test()
async def test_mem_high(dut):
    expected = {
        0x40: 0x5A,
        0x7F: 0x5A,
        0x80: 0x5A,
        0xBF: 0x5A,
        0xC0: 0x5A,
        0xFF: 0x5A,
        0x41: 0x5A,
        0x7E: 0x5A,
        0x81: 0x5A,
        0xBE: 0x5A,
        0xC1: 0x5A,
        0xFE: 0x5A,
    }
    await run_program(dut, "mem_high.s", expected)


@cocotb.test()
async def test_branch_conds(dut):
    await run_program(
        dut,
        "branch_conds.s",
        {0x00: 0x00, 0x01: 0xBB, 0x02: 0x00, 0x03: 0xDD},
    )


@cocotb.test()
async def test_alu_edge(dut):
    await run_program(
        dut,
        "alu_edge.s",
        {0x00: 0x00, 0x01: 0xFF, 0x02: 0x00, 0x03: 0x80},
    )


@cocotb.test()
async def test_mem_timing(dut):
    await run_program(
        dut,
        "mem_timing.s",
        {0x20: 0x77, 0x21: 0x77, 0x22: 0x00, 0x23: 0x00, 0x24: 0x77},
    )


@cocotb.test()
async def test_nop(dut):
    await run_program(dut, "nop.s", {0x00: 0x5A})


@cocotb.test()
async def test_branch_high(dut):
    await run_program(dut, "branch_high.s", {0x00: 0x55, 0x01: 0x00})
