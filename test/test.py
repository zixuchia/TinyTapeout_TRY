import cocotb
from cocotb.clock import Clock
from cocotb.triggers import ClockCycles


@cocotb.test()
async def test_hsync_toggles(dut):
    dut._log.info("Start")
    clock = Clock(dut.clk, 40, unit="ns")
    cocotb.start_soon(clock.start())

    dut.ena.value = 1
    dut.ui_in.value = 0
    dut.uio_in.value = 0
    dut.rst_n.value = 0
    await ClockCycles(dut.clk, 10)
    dut.rst_n.value = 1

    # Two full scanlines (800 clocks each): HSync (uo_out[7]) must go both low and high
    seen = set()
    for _ in range(1700):
        await ClockCycles(dut.clk, 1)
        seen.add((int(dut.uo_out.value) >> 7) & 1)

    assert seen == {0, 1}, f"HSync did not toggle, saw {seen}"
