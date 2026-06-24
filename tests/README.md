# Tests — `vyges_axi_dram_xbar`

## AXI-traffic functional test (`test_axi_traffic.py`)

Drives real AXI4 transactions through both width classes and verifies they reach a
single backing DRAM coherently:

```
AxiMaster(wide,   256b) ─┐
                         ├─► vyges_axi_dram_xbar ─► AxiRam (m_axi, 128b) = DRAM
AxiMaster(narrow,  64b) ─┘     (per-class dw converter + axi_xbar N→1)
```

Cases (all on a 1-wide + 1-narrow instance, 256b/64b → 128b):

| Test | Exercises |
|---|---|
| `test_wide_write_read` | 256→128 downsize, multi-beat write/read integrity |
| `test_narrow_write_read` | 64→128 upsize, multi-beat write/read integrity |
| `test_cross_path_coherence` | wide writes, narrow reads the **same address** → both paths hit the same DRAM through the xbar |
| `test_backing_ram_contents` | bytes actually land in the DRAM model |

`tb_vyges_axi_dram_xbar.sv` flattens the DUT's packed-array slave ports (index [0])
and the `m_axi` master into prefix-named buses so cocotbext-axi can bind
(`wide_axi_*`, `narrow_axi_*`, `m_axi_*`); AXI sidebands (lock/cache/prot/qos) are
tied off / left open.

## Running

Deps: `cocotb`, `cocotbext-axi` (`pip install --user cocotbext-axi`), Verilator ≥ 5.0.
The PULP deps resolve under `DATAPLANE_IP_ROOT` (clones of `vyges-ip/pulp-platform-axi`
+ `vyges-ip/pulp-platform-common_cells`, same dirs the generated `<soc>.dataplane.f`
points at):

```sh
# DATAPLANE_IP_ROOT/ contains pulp-platform-{axi,common_cells} and this repo
make DATAPLANE_IP_ROOT=/path/to/clones        # run the 4 tests
make DATAPLANE_IP_ROOT=/path/to/clones WAVES=1 # + dump.vcd
make clean
```

**Verified:** cocotb 1.9.2 + cocotbext-axi 0.1.28 + Verilator 5.040 — `TESTS=4 PASS=4 FAIL=0`.
