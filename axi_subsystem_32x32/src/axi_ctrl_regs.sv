// axi_ctrl_regs.sv - Single-beat AXI4 control register block
module axi_ctrl_regs #(
  parameter int ID_WIDTH   = 4,
  parameter int ADDR_WIDTH = 32,
  parameter int DATA_WIDTH = 32,
  parameter int STRB_WIDTH = DATA_WIDTH/8
)(
  input  logic aclk,
  input  logic aresetn,
  axi_if.slave s,
  output logic        stall_w_enable,
  output logic [7:0]  stall_w_period,
  output logic        stall_r_enable,
  output logic [7:0]  stall_r_period,
  output logic        bug_write_bresp_out_of_order,
  output logic        bug_read_rlast_early
);
  // map: 0x00 W stall, 0x08 R stall, 0x10 BUG
  logic [DATA_WIDTH-1:0] reg_wstall, reg_rstall, reg_bug;

  function automatic logic addr_ok(input logic [ADDR_WIDTH-1:0] a);
    return (a[2:0] == 3'b000) && (a[7:0] <= 8'h18);
  endfunction

  assign stall_w_enable  = reg_wstall[0]; assign stall_w_period  = reg_wstall[15:8];
  assign stall_r_enable  = reg_rstall[0]; assign stall_r_period  = reg_rstall[15:8];
  assign bug_write_bresp_out_of_order = reg_bug[0];
  assign bug_read_rlast_early         = reg_bug[1];

  // Write side
  wire aw_hs = s.awvalid & s.awready; assign s.awready = s.awvalid;
  wire w_hs  = s.wvalid  & s.wready;  assign s.wready  = s.wvalid;
  logic [ID_WIDTH-1:0] awid_q; logic [ADDR_WIDTH-1:0] awaddr_q; logic illegal_wr;
  always_ff @(posedge aclk) begin
    if (!aresetn) begin awid_q <= '0; awaddr_q <= '0; illegal_wr <= 1'b0; end
    else if (aw_hs) begin awid_q <= s.awid; awaddr_q <= s.awaddr; illegal_wr <= (s.awlen != 8'd0); end
  end
  always_ff @(posedge aclk) begin
    if (!aresetn) begin reg_wstall <= '0; reg_rstall <= '0; reg_bug <= '0; end
    else if (w_hs) begin
      if (addr_ok(awaddr_q)) begin
        unique case (awaddr_q[7:0])
          8'h00: reg_wstall <= s.wdata;
          8'h08: reg_rstall <= s.wdata;
          8'h10: reg_bug    <= s.wdata;
          default: ;
        endcase
      end
    end
  end
  assign s.bvalid = w_hs; assign s.bid = awid_q; assign s.bresp = (illegal_wr || !addr_ok(awaddr_q)) ? 2'b10 : 2'b00;

  // Read side
  wire ar_hs = s.arvalid & s.arready; assign s.arready = s.arvalid;
  logic [ID_WIDTH-1:0]   arid_q; logic [ADDR_WIDTH-1:0] araddr_q; logic illegal_rd;
  always_ff @(posedge aclk) begin
    if (!aresetn) begin arid_q <= '0; araddr_q <= '0; illegal_rd <= 1'b0; end
    else if (ar_hs) begin arid_q <= s.arid; araddr_q <= s.araddr; illegal_rd <= (s.arlen != 8'd0); end
  end
  always_ff @(posedge aclk) begin
    if (!aresetn) begin s.rvalid <= 1'b0; end
    else begin
      s.rvalid <= ar_hs; s.rid <= arid_q; s.rresp <= (illegal_rd || !addr_ok(araddr_q)) ? 2'b10 : 2'b00; s.rlast <= 1'b1;
      unique case (araddr_q[7:0])
        8'h00: s.rdata <= reg_wstall;
        8'h08: s.rdata <= reg_rstall;
        8'h10: s.rdata <= reg_bug;
        default: s.rdata <= '0;
      endcase
    end
  end
endmodule
