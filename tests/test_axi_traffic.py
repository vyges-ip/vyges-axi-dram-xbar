# Copyright 2026 Vyges. SPDX-License-Identifier: SHL-0.51 (uses pulp-platform/axi).
#
# AXI-traffic functional test for vyges_axi_dram_xbar (the data-plane consolidation
# IP). Drives real AXI4 transactions through both width classes and verifies they
# reach a single backing DRAM coherently:
#
#   AxiMaster(wide,   256b) ─┐
#                            ├─► vyges_axi_dram_xbar ─► AxiRam (m_axi, 128b) = DRAM
#   AxiMaster(narrow,  64b) ─┘     (per-class dw converter + axi_xbar N→1)
#
# Exercises: 256→128 downsize, 64→128 upsize, xbar arbitration/routing, and
# write/read data integrity — including a cross-path check (wide writes, narrow
# reads the same address) that proves both masters hit the same DRAM through the
# fabric. Uses cocotbext-axi (`pip install --user cocotbext-axi`).

import os
import random

import cocotb
from cocotb.clock import Clock
from cocotb.triggers import ClockCycles
from cocotbext.axi import AxiBus, AxiMaster, AxiRam

WIDE_BYTES = 256 // 8    # 32 B/beat
NARROW_BYTES = 64 // 8   # 8 B/beat
RAM_SIZE = 2 ** 16


async def _setup(dut):
    """Clock, reset (active-low), and the three BFMs."""
    cocotb.start_soon(Clock(dut.clk_i, 10, units="ns").start())
    wide = AxiMaster(AxiBus.from_prefix(dut, "wide_axi"), dut.clk_i, dut.rst_ni,
                     reset_active_level=False)
    narrow = AxiMaster(AxiBus.from_prefix(dut, "narrow_axi"), dut.clk_i, dut.rst_ni,
                       reset_active_level=False)
    ram = AxiRam(AxiBus.from_prefix(dut, "m_axi"), dut.clk_i, dut.rst_ni,
                 reset_active_level=False, size=RAM_SIZE)

    dut.rst_ni.value = 0
    await ClockCycles(dut.clk_i, 10)
    dut.rst_ni.value = 1
    await ClockCycles(dut.clk_i, 5)
    return wide, narrow, ram


@cocotb.test()
async def test_wide_write_read(dut):
    """256b (wide / NPU-class) master: write a multi-beat burst, read it back."""
    wide, _narrow, _ram = await _setup(dut)
    addr = 0x1000
    data = bytes(random.randrange(256) for _ in range(WIDE_BYTES * 3))  # 3 beats
    await wide.write(addr, data)
    rd = await wide.read(addr, len(data))
    assert rd.data == data, f"wide read-back mismatch @0x{addr:x}"


@cocotb.test()
async def test_narrow_write_read(dut):
    """64b (narrow / CPU-class) master: write a multi-beat burst, read it back."""
    _wide, narrow, _ram = await _setup(dut)
    addr = 0x2000
    data = bytes(random.randrange(256) for _ in range(NARROW_BYTES * 5))  # 5 beats
    await narrow.write(addr, data)
    rd = await narrow.read(addr, len(data))
    assert rd.data == data, f"narrow read-back mismatch @0x{addr:x}"


@cocotb.test()
async def test_cross_path_coherence(dut):
    """Wide master writes; narrow master reads the SAME address — proves both
    width paths land in the same DRAM through the xbar (consolidation works)."""
    wide, narrow, _ram = await _setup(dut)
    addr = 0x3000
    data = bytes(random.randrange(256) for _ in range(64))
    await wide.write(addr, data)
    rd = await narrow.read(addr, len(data))
    assert rd.data == data, "cross-path (wide write → narrow read) mismatch"


@cocotb.test()
async def test_backing_ram_contents(dut):
    """Write via wide, verify the bytes actually landed in the DRAM model."""
    wide, _narrow, ram = await _setup(dut)
    addr = 0x4000
    data = bytes((i * 7) & 0xFF for i in range(WIDE_BYTES * 2))
    await wide.write(addr, data)
    await ClockCycles(dut.clk_i, 20)
    assert ram.read(addr, len(data)) == data, "DRAM backing-store contents mismatch"
