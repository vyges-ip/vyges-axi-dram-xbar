# vyges-axi-dram-xbar

Data-plane AXI consolidation for the Vyges Vision SoC: heterogeneous-width AXI4
masters → **one** AXI4 link to the DRAM controller (litedram). Width adaptation
happens **inside** this one verified IP, so the SoC generator connects masters at
their native width and the chip presents a single DRAM channel instead of N
exported master ports.

```
  NumWide   masters @ WideDataWidth   (e.g. 256b CoralNPU island ddr) ─┐
                                          each axi_dw_converter → Xbar   │
  NumNarrow masters @ NarrowDataWidth (e.g. 64b CPU mem) ──────────────┤→ axi_xbar (N→1)
                                          each axi_dw_converter → Xbar   │   → 1 AXI4 master
                                                                         ┘     → litedram AXI-MM
```

Two width **classes** cover the common case (wide NPUs + a narrow CPU); add
classes if more native widths appear.

## Role in the SoC

In `soc-generator`'s `data_plane.mode: interconnect`, the consolidated
`m_axi_dram` master from this wrapper drives the [`litedram`](https://github.com/vyges-ip/litedram)
AXI-MM user port. See the generated `filelists/<soc>.dataplane.f` for the
dependency-ordered compile list.

## Parameters

| Param | Default | Meaning |
|---|---|---|
| `NumWide` | 10 | wide masters (e.g. CoralNPU island ddr) |
| `WideDataWidth` | 256 | wide master data width |
| `NumNarrow` | 1 | narrow masters (e.g. CPU mem) |
| `NarrowDataWidth` | 64 | narrow master data width |
| `XbarDataWidth` | 128 | internal + DRAM-side data width |
| `AddrWidth` | 32 | |
| `IdWidth` | 4 | unified master-side ID width (xbar appends the slave index on the master port) |
| `MaxTxns` / `MaxReads` | 8 / 4 | outstanding transaction bounds |

## Interfaces

- `clk` / `rst` (active-low)
- `wide_*[NumWide]` — AXI4 slave ports @ `WideDataWidth`
- `narrow_*[NumNarrow]` — AXI4 slave ports @ `NarrowDataWidth`
- `m_axi_*` — single consolidated AXI4 master to the DRAM controller @ `XbarDataWidth`
  (ID width = `IdWidth + clog2(NumWide + NumNarrow)`)

Full signal-level mapping is in `vyges-metadata.json` (`interfaces[].signals[]`).

## Dependencies

Composes the onboarded PULP IP (both SHL-0.51), fetched separately — not
redistributed here:

- [`pulp-platform-axi`](https://github.com/vyges-ip/pulp-platform-axi) — `axi_xbar`, `axi_dw_converter`, `include/axi/*.svh`
- [`pulp-platform-common_cells`](https://github.com/vyges-ip/pulp-platform-common_cells) — `rr_arb_tree`, `spill_register`, `cf_math_pkg`, …

## Build / lint

Verified to elaborate with Verilator 5.040 (`--lint-only`, default params:
10×256b wide + 1×64b narrow → 128b). Clone the two PULP deps, then:

```sh
verilator --lint-only -sv --top-module vyges_axi_dram_xbar \
  -I<pulp-axi>/include -I<common_cells>/include \
  <common_cells>/rtl/cf_math_pkg.sv <pulp-axi>/rtl/axi_pkg.sv \
  <common_cells rtl, excl _intf/tb> <pulp-axi rtl, excl _intf/_test/sim_/rand_> \
  rtl/vyges_axi_dram_xbar.sv
```

## License

Solderpad Hardware License v0.51 (SHL-0.51), © 2026 Vyges. See [`LICENSE`](./LICENSE).
