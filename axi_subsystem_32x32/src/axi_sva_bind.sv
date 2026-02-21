// axi_sva_bind.sv - Minimal SVA examples (guarded by ASSERT_ON)
`ifdef ASSERT_ON
module axi_sva_bind #(
  parameter int ID_WIDTH   = 4,
  parameter int ADDR_WIDTH = 32,
  parameter int DATA_WIDTH = 32,
  parameter int STRB_WIDTH = DATA_WIDTH/8
)(
  input  logic clk,
  input  logic rstn,
  axi_if m
);
  // VALID must hold stable until handshake
  property p_aw_valid_stable; @(posedge clk) disable iff (!rstn) m.awvalid && !m.awready |=> m.awvalid; endproperty
  assert property (p_aw_valid_stable);

  // Control stable while waiting
  property p_aw_ctrl_stable; @(posedge clk) disable iff (!rstn) m.awvalid && !m.awready |=> $stable({m.awaddr,m.awlen,m.awsize,m.awburst,m.awprot,m.awcache,m.awid}); endproperty
  assert property (p_aw_ctrl_stable);

  // Alignment checks
  localparam int ADDR_LSBS = $clog2(STRB_WIDTH);
  property p_write_alignment; @(posedge clk) disable iff (!rstn) m.awvalid && m.awready |-> (m.awaddr[ADDR_LSBS-1:0] == '0) && (m.awsize >= ADDR_LSBS); endproperty
  assert property (p_write_alignment);

  property p_read_alignment; @(posedge clk) disable iff (!rstn) m.arvalid && m.arready |-> (m.araddr[ADDR_LSBS-1:0] == '0) && (m.arsize >= ADDR_LSBS); endproperty
  assert property (p_read_alignment);

  // WLAST at final beat
  property p_wlast_count; int beats; @(posedge clk) disable iff (!rstn)
    (m.awvalid && m.awready, beats = m.awlen + 1)
    |-> ##[1:$] (m.wvalid && m.wready, beats = beats - 1) [*1:$]
        ##0 (m.wvalid && m.wready && m.wlast && (beats == 1));
  endproperty
  assert property (p_wlast_count);

  // RLAST at final beat
  property p_rlast_count; int beats; @(posedge clk) disable iff (!rstn)
    (m.arvalid && m.arready, beats = m.arlen + 1)
    |-> ##[1:$] (m.rvalid && m.rready, beats = beats - 1) [*1:$]
        ##0 (m.rvalid && m.rready && m.rlast && (beats == 1));
  endproperty
  assert property (p_rlast_count);
endmodule
`endif
