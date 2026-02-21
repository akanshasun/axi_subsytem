// axi_subsystem_top.sv - 1x manager port, 2x subordinate (RAM + CTRL)
module axi_subsystem_top #(
  parameter int ID_WIDTH   = 4,
  parameter int ADDR_WIDTH = 32,
  parameter int DATA_WIDTH = 32,
  parameter int STRB_WIDTH = DATA_WIDTH/8
)(
  input  logic aclk,
  input  logic aresetn,
  axi_if.slave m
);
  axi_if s0(aclk, aresetn); // RAM
  axi_if s1(aclk, aresetn); // CTRL

  axi_simple_xbar #(
    .ID_WIDTH(ID_WIDTH), .ADDR_WIDTH(ADDR_WIDTH), .DATA_WIDTH(DATA_WIDTH), .STRB_WIDTH(STRB_WIDTH),
    .S0_BASE(32'h0000_0000), .S0_MASK(32'hFFFF_0000),
    .S1_BASE(32'h4000_0000), .S1_MASK(32'hFFFF_F000)
  ) u_xbar (
    .aclk, .aresetn, .m(m), .s0(s0.master), .s1(s1.master)
  );

  logic        stall_w_enable, stall_r_enable;
  logic [7:0]  stall_w_period, stall_r_period;
  logic        bug_bresp_ooo, bug_rlast_early;

  axi_ctrl_regs #(
    .ID_WIDTH(ID_WIDTH), .ADDR_WIDTH(ADDR_WIDTH), .DATA_WIDTH(DATA_WIDTH), .STRB_WIDTH(STRB_WIDTH)
  ) u_ctrl (
    .aclk, .aresetn, .s(s1.slave),
    .stall_w_enable, .stall_w_period,
    .stall_r_enable, .stall_r_period,
    .bug_write_bresp_out_of_order(bug_bresp_ooo),
    .bug_read_rlast_early(bug_rlast_early)
  );

  axi_ram #(
    .ID_WIDTH(ID_WIDTH), .ADDR_WIDTH(ADDR_WIDTH), .DATA_WIDTH(DATA_WIDTH), .STRB_WIDTH(STRB_WIDTH), .DEPTH_BYTES(65536)
  ) u_ram (
    .aclk, .aresetn, .s(s0.slave),
    .stall_w_enable, .stall_w_period, .stall_r_enable, .stall_r_period
  );

  // TODO: Use bug toggles for intentional violations in future experiments.
endmodule
