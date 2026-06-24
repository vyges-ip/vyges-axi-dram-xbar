// Copyright 2026 Vyges. SPDX-License-Identifier: SHL-0.51 (uses pulp-platform/axi).
//
// vyges_axi_dram_xbar — data-plane AXI consolidation for the Vyges Vision SoC.
//
// Consolidates heterogeneous-width AXI4 masters onto ONE AXI4 link to the DRAM
// controller (litedram), so the SoC presents a single DRAM channel instead of
// N exported master ports. Width adaptation is DONE INSIDE this wrapper (one
// verified IP) so the SoC generator just connects masters at their native width.
//
//   NumWide   masters @ WideDataWidth   (e.g. 256b CoralNPU island ddr) ─┐
//                                          each axi_dw_converter → Xbar    │
//   NumNarrow masters @ NarrowDataWidth (e.g. 64b CPU mem) ──────────────┤→ axi_xbar (N→1)
//                                          each axi_dw_converter → Xbar    │      → 1 AXI4 master
//                                                                          ┘        → litedram
//
// Built on the onboarded pulp-platform/axi (`axi_xbar`, `axi_dw_converter`) +
// common_cells. Two width CLASSES cover the common case (wide NPUs + narrow CPU);
// add classes if more native widths appear. ID widths are unified to IdWidth
// upstream; the xbar appends the slave index on the master side.
//
// Boundary is FLAT AXI (packed arrays) so the SoC generator wires it from
// vyges-metadata.json `interfaces[].signals[]`.
//
// VERIFICATION: Verilator --lint-only clean against pulp axi + common_cells
// (see vyges-metadata.json `test`).

`include "axi/typedef.svh"

module vyges_axi_dram_xbar import cf_math_pkg::idx_width; #(
  parameter int unsigned NumWide        = 10,   // wide masters (e.g. NPU islands)
  parameter int unsigned WideDataWidth  = 256,
  parameter int unsigned NumNarrow      = 1,    // narrow masters (e.g. CPU mem)
  parameter int unsigned NarrowDataWidth = 64,
  parameter int unsigned XbarDataWidth  = 128,  // internal + DRAM-side data width
  parameter int unsigned AddrWidth      = 32,
  parameter int unsigned IdWidth        = 4,    // unified master-side ID width
  parameter int unsigned UserWidth      = 1,
  parameter int unsigned MaxTxns        = 8,
  parameter int unsigned MaxReads       = 4,    // outstanding reads per dw converter
  parameter logic [AddrWidth-1:0] DramBase = '0,
  parameter logic [AddrWidth-1:0] DramEnd  = '1,
  // derived
  localparam int unsigned NumSlv      = NumWide + NumNarrow,
  localparam int unsigned WideStrb    = WideDataWidth/8,
  localparam int unsigned NarrowStrb  = NarrowDataWidth/8,
  localparam int unsigned XbarStrb    = XbarDataWidth/8,
  localparam int unsigned MstIdWidth  = IdWidth + idx_width(NumSlv)
) (
  input  logic clk_i,
  input  logic rst_ni,
  // ── Wide AXI4 slave ports [NumWide] (e.g. NPU island ddr) ──────────────────
  input  logic [NumWide-1:0][IdWidth-1:0]        wide_awid,
  input  logic [NumWide-1:0][AddrWidth-1:0]      wide_awaddr,
  input  logic [NumWide-1:0][7:0]                wide_awlen,
  input  logic [NumWide-1:0][2:0]                wide_awsize,
  input  logic [NumWide-1:0][1:0]                wide_awburst,
  input  logic [NumWide-1:0]                     wide_awlock,
  input  logic [NumWide-1:0][3:0]                wide_awcache,
  input  logic [NumWide-1:0][2:0]                wide_awprot,
  input  logic [NumWide-1:0][3:0]                wide_awqos,
  input  logic [NumWide-1:0]                     wide_awvalid,
  output logic [NumWide-1:0]                     wide_awready,
  input  logic [NumWide-1:0][WideDataWidth-1:0]  wide_wdata,
  input  logic [NumWide-1:0][WideStrb-1:0]       wide_wstrb,
  input  logic [NumWide-1:0]                     wide_wlast,
  input  logic [NumWide-1:0]                     wide_wvalid,
  output logic [NumWide-1:0]                     wide_wready,
  output logic [NumWide-1:0][IdWidth-1:0]        wide_bid,
  output logic [NumWide-1:0][1:0]                wide_bresp,
  output logic [NumWide-1:0]                     wide_bvalid,
  input  logic [NumWide-1:0]                     wide_bready,
  input  logic [NumWide-1:0][IdWidth-1:0]        wide_arid,
  input  logic [NumWide-1:0][AddrWidth-1:0]      wide_araddr,
  input  logic [NumWide-1:0][7:0]                wide_arlen,
  input  logic [NumWide-1:0][2:0]                wide_arsize,
  input  logic [NumWide-1:0][1:0]                wide_arburst,
  input  logic [NumWide-1:0]                     wide_arlock,
  input  logic [NumWide-1:0][3:0]                wide_arcache,
  input  logic [NumWide-1:0][2:0]                wide_arprot,
  input  logic [NumWide-1:0][3:0]                wide_arqos,
  input  logic [NumWide-1:0]                     wide_arvalid,
  output logic [NumWide-1:0]                     wide_arready,
  output logic [NumWide-1:0][IdWidth-1:0]        wide_rid,
  output logic [NumWide-1:0][WideDataWidth-1:0]  wide_rdata,
  output logic [NumWide-1:0][1:0]                wide_rresp,
  output logic [NumWide-1:0]                     wide_rlast,
  output logic [NumWide-1:0]                     wide_rvalid,
  input  logic [NumWide-1:0]                     wide_rready,
  // ── Narrow AXI4 slave ports [NumNarrow] (e.g. CPU mem) ─────────────────────
  input  logic [NumNarrow-1:0][IdWidth-1:0]        narrow_awid,
  input  logic [NumNarrow-1:0][AddrWidth-1:0]      narrow_awaddr,
  input  logic [NumNarrow-1:0][7:0]                narrow_awlen,
  input  logic [NumNarrow-1:0][2:0]                narrow_awsize,
  input  logic [NumNarrow-1:0][1:0]                narrow_awburst,
  input  logic [NumNarrow-1:0]                     narrow_awlock,
  input  logic [NumNarrow-1:0][3:0]                narrow_awcache,
  input  logic [NumNarrow-1:0][2:0]                narrow_awprot,
  input  logic [NumNarrow-1:0][3:0]                narrow_awqos,
  input  logic [NumNarrow-1:0]                     narrow_awvalid,
  output logic [NumNarrow-1:0]                     narrow_awready,
  input  logic [NumNarrow-1:0][NarrowDataWidth-1:0] narrow_wdata,
  input  logic [NumNarrow-1:0][NarrowStrb-1:0]      narrow_wstrb,
  input  logic [NumNarrow-1:0]                      narrow_wlast,
  input  logic [NumNarrow-1:0]                      narrow_wvalid,
  output logic [NumNarrow-1:0]                      narrow_wready,
  output logic [NumNarrow-1:0][IdWidth-1:0]        narrow_bid,
  output logic [NumNarrow-1:0][1:0]                narrow_bresp,
  output logic [NumNarrow-1:0]                     narrow_bvalid,
  input  logic [NumNarrow-1:0]                     narrow_bready,
  input  logic [NumNarrow-1:0][IdWidth-1:0]        narrow_arid,
  input  logic [NumNarrow-1:0][AddrWidth-1:0]      narrow_araddr,
  input  logic [NumNarrow-1:0][7:0]                narrow_arlen,
  input  logic [NumNarrow-1:0][2:0]                narrow_arsize,
  input  logic [NumNarrow-1:0][1:0]                narrow_arburst,
  input  logic [NumNarrow-1:0]                     narrow_arlock,
  input  logic [NumNarrow-1:0][3:0]                narrow_arcache,
  input  logic [NumNarrow-1:0][2:0]                narrow_arprot,
  input  logic [NumNarrow-1:0][3:0]                narrow_arqos,
  input  logic [NumNarrow-1:0]                     narrow_arvalid,
  output logic [NumNarrow-1:0]                     narrow_arready,
  output logic [NumNarrow-1:0][IdWidth-1:0]        narrow_rid,
  output logic [NumNarrow-1:0][NarrowDataWidth-1:0] narrow_rdata,
  output logic [NumNarrow-1:0][1:0]                narrow_rresp,
  output logic [NumNarrow-1:0]                     narrow_rlast,
  output logic [NumNarrow-1:0]                     narrow_rvalid,
  input  logic [NumNarrow-1:0]                     narrow_rready,
  // ── 1 AXI4 master port to the DRAM controller (litedram) ───────────────────
  output logic [MstIdWidth-1:0]    m_axi_awid,
  output logic [AddrWidth-1:0]     m_axi_awaddr,
  output logic [7:0]               m_axi_awlen,
  output logic [2:0]               m_axi_awsize,
  output logic [1:0]               m_axi_awburst,
  output logic                     m_axi_awlock,
  output logic [3:0]               m_axi_awcache,
  output logic [2:0]               m_axi_awprot,
  output logic [3:0]               m_axi_awqos,
  output logic                     m_axi_awvalid,
  input  logic                     m_axi_awready,
  output logic [XbarDataWidth-1:0] m_axi_wdata,
  output logic [XbarStrb-1:0]      m_axi_wstrb,
  output logic                     m_axi_wlast,
  output logic                     m_axi_wvalid,
  input  logic                     m_axi_wready,
  input  logic [MstIdWidth-1:0]    m_axi_bid,
  input  logic [1:0]               m_axi_bresp,
  input  logic                     m_axi_bvalid,
  output logic                     m_axi_bready,
  output logic [MstIdWidth-1:0]    m_axi_arid,
  output logic [AddrWidth-1:0]     m_axi_araddr,
  output logic [7:0]               m_axi_arlen,
  output logic [2:0]               m_axi_arsize,
  output logic [1:0]               m_axi_arburst,
  output logic                     m_axi_arlock,
  output logic [3:0]               m_axi_arcache,
  output logic [2:0]               m_axi_arprot,
  output logic [3:0]               m_axi_arqos,
  output logic                     m_axi_arvalid,
  input  logic                     m_axi_arready,
  input  logic [MstIdWidth-1:0]    m_axi_rid,
  input  logic [XbarDataWidth-1:0] m_axi_rdata,
  input  logic [1:0]               m_axi_rresp,
  input  logic                     m_axi_rlast,
  input  logic                     m_axi_rvalid,
  output logic                     m_axi_rready
);

  // ── AXI struct types ───────────────────────────────────────────────────────
  typedef logic [AddrWidth-1:0]      addr_t;
  typedef logic [IdWidth-1:0]        slv_id_t;
  typedef logic [MstIdWidth-1:0]     mst_id_t;
  typedef logic [UserWidth-1:0]      user_t;
  typedef logic [XbarDataWidth-1:0]  xb_data_t;   typedef logic [XbarStrb-1:0]   xb_strb_t;
  typedef logic [WideDataWidth-1:0]  wd_data_t;   typedef logic [WideStrb-1:0]   wd_strb_t;
  typedef logic [NarrowDataWidth-1:0] nr_data_t;  typedef logic [NarrowStrb-1:0] nr_strb_t;
  `AXI_TYPEDEF_ALL(xbs, addr_t, slv_id_t, xb_data_t, xb_strb_t, user_t)  // xbar slave-side (post-dw)
  `AXI_TYPEDEF_ALL(xbm, addr_t, mst_id_t, xb_data_t, xb_strb_t, user_t)  // xbar master-side (→ DRAM)
  `AXI_TYPEDEF_ALL(wd,  addr_t, slv_id_t, wd_data_t, wd_strb_t, user_t)  // wide native
  `AXI_TYPEDEF_ALL(nr,  addr_t, slv_id_t, nr_data_t, nr_strb_t, user_t)  // narrow native

  xbs_req_t  [NumSlv-1:0] slv_reqs;    // post-dw, into the xbar
  xbs_resp_t [NumSlv-1:0] slv_resps;
  xbm_req_t               mst_req;
  xbm_resp_t              mst_resp;

  // ── Wide group: flat → struct → dw_converter → xbar slave [0 .. NumWide-1] ──
  for (genvar i = 0; i < NumWide; i++) begin : g_wide
    wd_req_t  wreq;  wd_resp_t wresp;
    always_comb begin
      wreq = '0;
      wreq.aw = '{id: wide_awid[i], addr: wide_awaddr[i], len: wide_awlen[i], size: wide_awsize[i],
                  burst: wide_awburst[i], lock: wide_awlock[i], cache: wide_awcache[i],
                  prot: wide_awprot[i], qos: wide_awqos[i], region: '0, atop: '0, user: '0};
      wreq.aw_valid = wide_awvalid[i];
      wreq.w  = '{data: wide_wdata[i], strb: wide_wstrb[i], last: wide_wlast[i], user: '0};
      wreq.w_valid  = wide_wvalid[i];
      wreq.b_ready  = wide_bready[i];
      wreq.ar = '{id: wide_arid[i], addr: wide_araddr[i], len: wide_arlen[i], size: wide_arsize[i],
                  burst: wide_arburst[i], lock: wide_arlock[i], cache: wide_arcache[i],
                  prot: wide_arprot[i], qos: wide_arqos[i], region: '0, user: '0};
      wreq.ar_valid = wide_arvalid[i];
      wreq.r_ready  = wide_rready[i];
    end
    assign wide_awready[i] = wresp.aw_ready;  assign wide_wready[i] = wresp.w_ready;
    assign wide_bid[i] = wresp.b.id;   assign wide_bresp[i] = wresp.b.resp;  assign wide_bvalid[i] = wresp.b_valid;
    assign wide_arready[i] = wresp.ar_ready;
    assign wide_rid[i] = wresp.r.id;   assign wide_rdata[i] = wresp.r.data;  assign wide_rresp[i] = wresp.r.resp;
    assign wide_rlast[i] = wresp.r.last;  assign wide_rvalid[i] = wresp.r_valid;
    axi_dw_converter #(
      .AxiMaxReads(MaxReads), .AxiSlvPortDataWidth(WideDataWidth), .AxiMstPortDataWidth(XbarDataWidth),
      .AxiAddrWidth(AddrWidth), .AxiIdWidth(IdWidth),
      .aw_chan_t(xbs_aw_chan_t), .mst_w_chan_t(xbs_w_chan_t), .slv_w_chan_t(wd_w_chan_t),
      .b_chan_t(xbs_b_chan_t), .ar_chan_t(xbs_ar_chan_t),
      .mst_r_chan_t(xbs_r_chan_t), .slv_r_chan_t(wd_r_chan_t),
      .axi_mst_req_t(xbs_req_t), .axi_mst_resp_t(xbs_resp_t),
      .axi_slv_req_t(wd_req_t),  .axi_slv_resp_t(wd_resp_t)
    ) u_dw (.clk_i, .rst_ni, .slv_req_i(wreq), .slv_resp_o(wresp),
            .mst_req_o(slv_reqs[i]), .mst_resp_i(slv_resps[i]));
  end

  // ── Narrow group: flat → struct → dw → xbar slave [NumWide .. NumSlv-1] ─────
  for (genvar j = 0; j < NumNarrow; j++) begin : g_narrow
    nr_req_t  nreq;  nr_resp_t nresp;
    always_comb begin
      nreq = '0;
      nreq.aw = '{id: narrow_awid[j], addr: narrow_awaddr[j], len: narrow_awlen[j], size: narrow_awsize[j],
                  burst: narrow_awburst[j], lock: narrow_awlock[j], cache: narrow_awcache[j],
                  prot: narrow_awprot[j], qos: narrow_awqos[j], region: '0, atop: '0, user: '0};
      nreq.aw_valid = narrow_awvalid[j];
      nreq.w  = '{data: narrow_wdata[j], strb: narrow_wstrb[j], last: narrow_wlast[j], user: '0};
      nreq.w_valid  = narrow_wvalid[j];
      nreq.b_ready  = narrow_bready[j];
      nreq.ar = '{id: narrow_arid[j], addr: narrow_araddr[j], len: narrow_arlen[j], size: narrow_arsize[j],
                  burst: narrow_arburst[j], lock: narrow_arlock[j], cache: narrow_arcache[j],
                  prot: narrow_arprot[j], qos: narrow_arqos[j], region: '0, user: '0};
      nreq.ar_valid = narrow_arvalid[j];
      nreq.r_ready  = narrow_rready[j];
    end
    assign narrow_awready[j] = nresp.aw_ready;  assign narrow_wready[j] = nresp.w_ready;
    assign narrow_bid[j] = nresp.b.id;  assign narrow_bresp[j] = nresp.b.resp;  assign narrow_bvalid[j] = nresp.b_valid;
    assign narrow_arready[j] = nresp.ar_ready;
    assign narrow_rid[j] = nresp.r.id;  assign narrow_rdata[j] = nresp.r.data;  assign narrow_rresp[j] = nresp.r.resp;
    assign narrow_rlast[j] = nresp.r.last;  assign narrow_rvalid[j] = nresp.r_valid;
    axi_dw_converter #(
      .AxiMaxReads(MaxReads), .AxiSlvPortDataWidth(NarrowDataWidth), .AxiMstPortDataWidth(XbarDataWidth),
      .AxiAddrWidth(AddrWidth), .AxiIdWidth(IdWidth),
      .aw_chan_t(xbs_aw_chan_t), .mst_w_chan_t(xbs_w_chan_t), .slv_w_chan_t(nr_w_chan_t),
      .b_chan_t(xbs_b_chan_t), .ar_chan_t(xbs_ar_chan_t),
      .mst_r_chan_t(xbs_r_chan_t), .slv_r_chan_t(nr_r_chan_t),
      .axi_mst_req_t(xbs_req_t), .axi_mst_resp_t(xbs_resp_t),
      .axi_slv_req_t(nr_req_t),  .axi_slv_resp_t(nr_resp_t)
    ) u_dw (.clk_i, .rst_ni, .slv_req_i(nreq), .slv_resp_o(nresp),
            .mst_req_o(slv_reqs[NumWide+j]), .mst_resp_i(slv_resps[NumWide+j]));
  end

  // ── DRAM master struct → flat ───────────────────────────────────────────────
  assign m_axi_awid    = mst_req.aw.id;     assign m_axi_awaddr  = mst_req.aw.addr;
  assign m_axi_awlen   = mst_req.aw.len;    assign m_axi_awsize  = mst_req.aw.size;
  assign m_axi_awburst = mst_req.aw.burst;  assign m_axi_awlock  = mst_req.aw.lock;
  assign m_axi_awcache = mst_req.aw.cache;  assign m_axi_awprot  = mst_req.aw.prot;
  assign m_axi_awqos   = mst_req.aw.qos;    assign m_axi_awvalid = mst_req.aw_valid;
  assign m_axi_wdata   = mst_req.w.data;    assign m_axi_wstrb   = mst_req.w.strb;
  assign m_axi_wlast   = mst_req.w.last;    assign m_axi_wvalid  = mst_req.w_valid;
  assign m_axi_bready  = mst_req.b_ready;
  assign m_axi_arid    = mst_req.ar.id;     assign m_axi_araddr  = mst_req.ar.addr;
  assign m_axi_arlen   = mst_req.ar.len;    assign m_axi_arsize  = mst_req.ar.size;
  assign m_axi_arburst = mst_req.ar.burst;  assign m_axi_arlock  = mst_req.ar.lock;
  assign m_axi_arcache = mst_req.ar.cache;  assign m_axi_arprot  = mst_req.ar.prot;
  assign m_axi_arqos   = mst_req.ar.qos;    assign m_axi_arvalid = mst_req.ar_valid;
  assign m_axi_rready  = mst_req.r_ready;
  always_comb begin
    mst_resp = '0;
    mst_resp.aw_ready = m_axi_awready;  mst_resp.w_ready = m_axi_wready;
    mst_resp.b  = '{id: m_axi_bid, resp: m_axi_bresp, user: '0};   mst_resp.b_valid = m_axi_bvalid;
    mst_resp.ar_ready = m_axi_arready;
    mst_resp.r  = '{id: m_axi_rid, data: m_axi_rdata, resp: m_axi_rresp, last: m_axi_rlast, user: '0};
    mst_resp.r_valid = m_axi_rvalid;
  end

  // ── pulp axi_xbar: NumSlv slave ports → 1 master port (the DRAM channel) ────
  localparam axi_pkg::xbar_cfg_t Cfg = '{
    NoSlvPorts:         NumSlv,
    NoMstPorts:         32'd1,
    MaxMstTrans:        MaxTxns,
    MaxSlvTrans:        MaxTxns,
    FallThrough:        1'b0,
    LatencyMode:        axi_pkg::CUT_ALL_AX,
    PipelineStages:     32'd0,
    AxiIdWidthSlvPorts: IdWidth,
    AxiIdUsedSlvPorts:  IdWidth,
    UniqueIds:          1'b0,
    AxiAddrWidth:       AddrWidth,
    AxiDataWidth:       XbarDataWidth,
    NoAddrRules:        32'd1
  };
  axi_pkg::xbar_rule_32_t [0:0] addr_map;
  assign addr_map[0] = '{idx: 32'd0, start_addr: DramBase, end_addr: DramEnd};

  axi_xbar #(
    .Cfg(Cfg), .ATOPs(1'b0),
    .slv_aw_chan_t(xbs_aw_chan_t), .mst_aw_chan_t(xbm_aw_chan_t), .w_chan_t(xbs_w_chan_t),
    .slv_b_chan_t(xbs_b_chan_t),   .mst_b_chan_t(xbm_b_chan_t),
    .slv_ar_chan_t(xbs_ar_chan_t), .mst_ar_chan_t(xbm_ar_chan_t),
    .slv_r_chan_t(xbs_r_chan_t),   .mst_r_chan_t(xbm_r_chan_t),
    .slv_req_t(xbs_req_t), .slv_resp_t(xbs_resp_t),
    .mst_req_t(xbm_req_t), .mst_resp_t(xbm_resp_t),
    .rule_t(axi_pkg::xbar_rule_32_t)
  ) u_xbar (
    .clk_i, .rst_ni, .test_i(1'b0),
    .slv_ports_req_i(slv_reqs), .slv_ports_resp_o(slv_resps),
    .mst_ports_req_o(mst_req),  .mst_ports_resp_i(mst_resp),
    .addr_map_i(addr_map), .en_default_mst_port_i('1), .default_mst_port_i('0)
  );

endmodule
