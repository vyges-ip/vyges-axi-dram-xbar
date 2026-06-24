// Copyright 2026 Vyges. SPDX-License-Identifier: SHL-0.51 (uses pulp-platform/axi).
//
// tb_vyges_axi_dram_xbar — flat-bus cocotb harness for vyges_axi_dram_xbar.
//
// The DUT's wide_*/narrow_* slave ports are packed arrays ([N][...]); cocotbext-axi
// binds to FLAT, prefix-named buses. This harness instantiates the DUT at small
// params (NumWide=1, NumNarrow=1, 256b/64b → 128b) and flattens index [0] of each
// slave port + the m_axi master into direction-correct top-level signals that
// cocotbext-axi AxiMaster / AxiRam attach to:
//
//   wide_axi_*   (256b) — AxiMaster drives  → DUT wide slave  [0]
//   narrow_axi_* (64b)  — AxiMaster drives  → DUT narrow slave[0]
//   m_axi_*      (128b) — AxiRam responds   ← DUT DRAM master
//
// AXI sideband (lock/cache/prot/qos) is tied off on the DUT slave inputs and left
// open on the master outputs — cocotbext-axi treats those as optional.

module tb_vyges_axi_dram_xbar #(
  parameter int unsigned WIDE_DW   = 256,
  parameter int unsigned NARROW_DW = 64,
  parameter int unsigned XBAR_DW   = 128,
  parameter int unsigned AW        = 32,
  parameter int unsigned ID        = 4,
  // m_axi id grows by idx_width(NumSlv=2) = 1
  parameter int unsigned MST_ID    = ID + 1
) (
  input  logic clk_i,
  input  logic rst_ni,

  // ── wide_axi: AxiMaster (cocotb) → DUT wide slave[0] ───────────────────────
  input  logic [ID-1:0]        wide_axi_awid,
  input  logic [AW-1:0]        wide_axi_awaddr,
  input  logic [7:0]           wide_axi_awlen,
  input  logic [2:0]           wide_axi_awsize,
  input  logic [1:0]           wide_axi_awburst,
  input  logic                 wide_axi_awvalid,
  output logic                 wide_axi_awready,
  input  logic [WIDE_DW-1:0]   wide_axi_wdata,
  input  logic [WIDE_DW/8-1:0] wide_axi_wstrb,
  input  logic                 wide_axi_wlast,
  input  logic                 wide_axi_wvalid,
  output logic                 wide_axi_wready,
  output logic [ID-1:0]        wide_axi_bid,
  output logic [1:0]           wide_axi_bresp,
  output logic                 wide_axi_bvalid,
  input  logic                 wide_axi_bready,
  input  logic [ID-1:0]        wide_axi_arid,
  input  logic [AW-1:0]        wide_axi_araddr,
  input  logic [7:0]           wide_axi_arlen,
  input  logic [2:0]           wide_axi_arsize,
  input  logic [1:0]           wide_axi_arburst,
  input  logic                 wide_axi_arvalid,
  output logic                 wide_axi_arready,
  output logic [ID-1:0]        wide_axi_rid,
  output logic [WIDE_DW-1:0]   wide_axi_rdata,
  output logic [1:0]           wide_axi_rresp,
  output logic                 wide_axi_rlast,
  output logic                 wide_axi_rvalid,
  input  logic                 wide_axi_rready,

  // ── narrow_axi: AxiMaster (cocotb) → DUT narrow slave[0] ───────────────────
  input  logic [ID-1:0]          narrow_axi_awid,
  input  logic [AW-1:0]          narrow_axi_awaddr,
  input  logic [7:0]             narrow_axi_awlen,
  input  logic [2:0]             narrow_axi_awsize,
  input  logic [1:0]             narrow_axi_awburst,
  input  logic                   narrow_axi_awvalid,
  output logic                   narrow_axi_awready,
  input  logic [NARROW_DW-1:0]   narrow_axi_wdata,
  input  logic [NARROW_DW/8-1:0] narrow_axi_wstrb,
  input  logic                   narrow_axi_wlast,
  input  logic                   narrow_axi_wvalid,
  output logic                   narrow_axi_wready,
  output logic [ID-1:0]          narrow_axi_bid,
  output logic [1:0]             narrow_axi_bresp,
  output logic                   narrow_axi_bvalid,
  input  logic                   narrow_axi_bready,
  input  logic [ID-1:0]          narrow_axi_arid,
  input  logic [AW-1:0]          narrow_axi_araddr,
  input  logic [7:0]             narrow_axi_arlen,
  input  logic [2:0]             narrow_axi_arsize,
  input  logic [1:0]             narrow_axi_arburst,
  input  logic                   narrow_axi_arvalid,
  output logic                   narrow_axi_arready,
  output logic [ID-1:0]          narrow_axi_rid,
  output logic [NARROW_DW-1:0]   narrow_axi_rdata,
  output logic [1:0]             narrow_axi_rresp,
  output logic                   narrow_axi_rlast,
  output logic                   narrow_axi_rvalid,
  input  logic                   narrow_axi_rready,

  // ── m_axi: DUT DRAM master → AxiRam (cocotb) ───────────────────────────────
  output logic [MST_ID-1:0]    m_axi_awid,
  output logic [AW-1:0]        m_axi_awaddr,
  output logic [7:0]           m_axi_awlen,
  output logic [2:0]           m_axi_awsize,
  output logic [1:0]           m_axi_awburst,
  output logic                 m_axi_awvalid,
  input  logic                 m_axi_awready,
  output logic [XBAR_DW-1:0]   m_axi_wdata,
  output logic [XBAR_DW/8-1:0] m_axi_wstrb,
  output logic                 m_axi_wlast,
  output logic                 m_axi_wvalid,
  input  logic                 m_axi_wready,
  input  logic [MST_ID-1:0]    m_axi_bid,
  input  logic [1:0]           m_axi_bresp,
  input  logic                 m_axi_bvalid,
  output logic                 m_axi_bready,
  output logic [MST_ID-1:0]    m_axi_arid,
  output logic [AW-1:0]        m_axi_araddr,
  output logic [7:0]           m_axi_arlen,
  output logic [2:0]           m_axi_arsize,
  output logic [1:0]           m_axi_arburst,
  output logic                 m_axi_arvalid,
  input  logic                 m_axi_arready,
  input  logic [MST_ID-1:0]    m_axi_rid,
  input  logic [XBAR_DW-1:0]   m_axi_rdata,
  input  logic [1:0]           m_axi_rresp,
  input  logic                 m_axi_rlast,
  input  logic                 m_axi_rvalid,
  output logic                 m_axi_rready
);

  vyges_axi_dram_xbar #(
    .NumWide(1), .WideDataWidth(WIDE_DW),
    .NumNarrow(1), .NarrowDataWidth(NARROW_DW),
    .XbarDataWidth(XBAR_DW), .AddrWidth(AW), .IdWidth(ID),
    .MaxTxns(8), .MaxReads(4)
  ) dut (
    .clk_i (clk_i),
    .rst_ni(rst_ni),
    // wide slave[0] — sidebands tied off
    .wide_awid(wide_axi_awid), .wide_awaddr(wide_axi_awaddr), .wide_awlen(wide_axi_awlen),
    .wide_awsize(wide_axi_awsize), .wide_awburst(wide_axi_awburst),
    .wide_awlock('0), .wide_awcache('0), .wide_awprot('0), .wide_awqos('0),
    .wide_awvalid(wide_axi_awvalid), .wide_awready(wide_axi_awready),
    .wide_wdata(wide_axi_wdata), .wide_wstrb(wide_axi_wstrb), .wide_wlast(wide_axi_wlast),
    .wide_wvalid(wide_axi_wvalid), .wide_wready(wide_axi_wready),
    .wide_bid(wide_axi_bid), .wide_bresp(wide_axi_bresp), .wide_bvalid(wide_axi_bvalid),
    .wide_bready(wide_axi_bready),
    .wide_arid(wide_axi_arid), .wide_araddr(wide_axi_araddr), .wide_arlen(wide_axi_arlen),
    .wide_arsize(wide_axi_arsize), .wide_arburst(wide_axi_arburst),
    .wide_arlock('0), .wide_arcache('0), .wide_arprot('0), .wide_arqos('0),
    .wide_arvalid(wide_axi_arvalid), .wide_arready(wide_axi_arready),
    .wide_rid(wide_axi_rid), .wide_rdata(wide_axi_rdata), .wide_rresp(wide_axi_rresp),
    .wide_rlast(wide_axi_rlast), .wide_rvalid(wide_axi_rvalid), .wide_rready(wide_axi_rready),
    // narrow slave[0] — sidebands tied off
    .narrow_awid(narrow_axi_awid), .narrow_awaddr(narrow_axi_awaddr), .narrow_awlen(narrow_axi_awlen),
    .narrow_awsize(narrow_axi_awsize), .narrow_awburst(narrow_axi_awburst),
    .narrow_awlock('0), .narrow_awcache('0), .narrow_awprot('0), .narrow_awqos('0),
    .narrow_awvalid(narrow_axi_awvalid), .narrow_awready(narrow_axi_awready),
    .narrow_wdata(narrow_axi_wdata), .narrow_wstrb(narrow_axi_wstrb), .narrow_wlast(narrow_axi_wlast),
    .narrow_wvalid(narrow_axi_wvalid), .narrow_wready(narrow_axi_wready),
    .narrow_bid(narrow_axi_bid), .narrow_bresp(narrow_axi_bresp), .narrow_bvalid(narrow_axi_bvalid),
    .narrow_bready(narrow_axi_bready),
    .narrow_arid(narrow_axi_arid), .narrow_araddr(narrow_axi_araddr), .narrow_arlen(narrow_axi_arlen),
    .narrow_arsize(narrow_axi_arsize), .narrow_arburst(narrow_axi_arburst),
    .narrow_arlock('0), .narrow_arcache('0), .narrow_arprot('0), .narrow_arqos('0),
    .narrow_arvalid(narrow_axi_arvalid), .narrow_arready(narrow_axi_arready),
    .narrow_rid(narrow_axi_rid), .narrow_rdata(narrow_axi_rdata), .narrow_rresp(narrow_axi_rresp),
    .narrow_rlast(narrow_axi_rlast), .narrow_rvalid(narrow_axi_rvalid), .narrow_rready(narrow_axi_rready),
    // DRAM master — sideband outputs left open
    .m_axi_awid(m_axi_awid), .m_axi_awaddr(m_axi_awaddr), .m_axi_awlen(m_axi_awlen),
    .m_axi_awsize(m_axi_awsize), .m_axi_awburst(m_axi_awburst),
    .m_axi_awlock(), .m_axi_awcache(), .m_axi_awprot(), .m_axi_awqos(),
    .m_axi_awvalid(m_axi_awvalid), .m_axi_awready(m_axi_awready),
    .m_axi_wdata(m_axi_wdata), .m_axi_wstrb(m_axi_wstrb), .m_axi_wlast(m_axi_wlast),
    .m_axi_wvalid(m_axi_wvalid), .m_axi_wready(m_axi_wready),
    .m_axi_bid(m_axi_bid), .m_axi_bresp(m_axi_bresp), .m_axi_bvalid(m_axi_bvalid),
    .m_axi_bready(m_axi_bready),
    .m_axi_arid(m_axi_arid), .m_axi_araddr(m_axi_araddr), .m_axi_arlen(m_axi_arlen),
    .m_axi_arsize(m_axi_arsize), .m_axi_arburst(m_axi_arburst),
    .m_axi_arlock(), .m_axi_arcache(), .m_axi_arprot(), .m_axi_arqos(),
    .m_axi_arvalid(m_axi_arvalid), .m_axi_arready(m_axi_arready),
    .m_axi_rid(m_axi_rid), .m_axi_rdata(m_axi_rdata), .m_axi_rresp(m_axi_rresp),
    .m_axi_rlast(m_axi_rlast), .m_axi_rvalid(m_axi_rvalid), .m_axi_rready(m_axi_rready)
  );

  // Waves
  initial begin
    if ($test$plusargs("trace")) begin
      $dumpfile("dump.vcd");
      $dumpvars(0, tb_vyges_axi_dram_xbar);
    end
  end

endmodule
