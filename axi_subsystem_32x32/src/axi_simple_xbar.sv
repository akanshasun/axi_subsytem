// axi_simple_xbar.sv - 1x2 minimal crossbar with DECERR on unmapped
module axi_simple_xbar #(
  parameter int ID_WIDTH   = 4,
  parameter int ADDR_WIDTH = 32,
  parameter int DATA_WIDTH = 32,
  parameter int STRB_WIDTH = DATA_WIDTH/8,
  parameter logic [ADDR_WIDTH-1:0] S0_BASE = 32'h0000_0000,
  parameter logic [ADDR_WIDTH-1:0] S0_MASK = 32'hFFFF_0000, // 64KB
  parameter logic [ADDR_WIDTH-1:0] S1_BASE = 32'h4000_0000,
  parameter logic [ADDR_WIDTH-1:0] S1_MASK = 32'hFFFF_F000  // 4KB
)(
  input  logic aclk,
  input  logic aresetn,
  axi_if.slave m,
  axi_if.master s0,
  axi_if.master s1
);
  function automatic logic sel_s0(input logic [ADDR_WIDTH-1:0] addr);
    return ((addr & S0_MASK) == (S0_BASE & S0_MASK));
  endfunction
  function automatic logic sel_s1(input logic [ADDR_WIDTH-1:0] addr);
    return ((addr & S1_MASK) == (S1_BASE & S1_MASK));
  endfunction

  typedef enum logic [1:0] {W_NONE, W_S0, W_S1, W_ERR} wdst_e;
  wdst_e wdst_q, wdst_d;

  wire aw_hs = m.awvalid & m.awready;

  always_comb begin
    m.awready    = 1'b0;
    s0.awvalid   = 1'b0; s1.awvalid = 1'b0;
    s0.awid      = m.awid;   s1.awid   = m.awid;
    s0.awaddr    = m.awaddr; s1.awaddr = m.awaddr;
    s0.awlen     = m.awlen;  s1.awlen  = m.awlen;
    s0.awsize    = m.awsize; s1.awsize = m.awsize;
    s0.awburst   = m.awburst;s1.awburst= m.awburst;
    s0.awlock    = m.awlock; s1.awlock = m.awlock;
    s0.awcache   = m.awcache;s1.awcache= m.awcache;
    s0.awprot    = m.awprot; s1.awprot = m.awprot;

    wdst_d = wdst_q;

    case (wdst_q)
      W_NONE: begin
        if (m.awvalid) begin
          if (sel_s0(m.awaddr)) begin
            s0.awvalid = 1'b1; m.awready = s0.awready; if (aw_hs) wdst_d = W_S0;
          end else if (sel_s1(m.awaddr)) begin
            s1.awvalid = 1'b1; m.awready = s1.awready; if (aw_hs) wdst_d = W_S1;
          end else begin
            m.awready = 1'b1; if (aw_hs) wdst_d = W_ERR;
          end
        end
      end
      default: ;
    endcase
  end

  // Write data + response mux
  always_comb begin
    s0.wvalid = 1'b0; s1.wvalid = 1'b0;
    s0.wdata  = m.wdata; s1.wdata = m.wdata;
    s0.wstrb  = m.wstrb; s1.wstrb = m.wstrb;
    s0.wlast  = m.wlast; s1.wlast = m.wlast;
    m.wready  = 1'b0;

    m.bvalid  = 1'b0; m.bid = '0; m.bresp = 2'b00;
    s0.bready = 1'b0; s1.bready = 1'b0;

    case (wdst_q)
      W_S0: begin s0.wvalid = m.wvalid; m.wready = s0.wready; m.bvalid = s0.bvalid; m.bid = s0.bid; m.bresp = s0.bresp; s0.bready = m.bready; end
      W_S1: begin s1.wvalid = m.wvalid; m.wready = s1.wready; m.bvalid = s1.bvalid; m.bid = s1.bid; m.bresp = s1.bresp; s1.bready = m.bready; end
      W_ERR: begin m.wready = 1'b1; m.bvalid = m.wvalid && m.wready && m.wlast; m.bid = m.awid; m.bresp = 2'b11; end
      default: ;
    endcase
  end

  wire write_done = (wdst_q == W_S0 && m.bvalid && m.bready) || (wdst_q == W_S1 && m.bvalid && m.bready) || (wdst_q == W_ERR && m.bvalid && m.bready);
  always_ff @(posedge aclk) begin
    if (!aresetn) wdst_q <= W_NONE; else if (write_done) wdst_q <= W_NONE; else wdst_q <= wdst_d; end

  // Read path
  typedef enum logic [1:0] {R_NONE, R_S0, R_S1, R_ERR} rdst_e; rdst_e rdst_q, rdst_d;
  wire ar_hs = m.arvalid & m.arready;

  always_comb begin
    m.arready = 1'b0; s0.arvalid = 1'b0; s1.arvalid = 1'b0;
    s0.arid   = m.arid;  s1.arid   = m.arid;
    s0.araddr = m.araddr;s1.araddr = m.araddr;
    s0.arlen  = m.arlen; s1.arlen  = m.arlen;
    s0.arsize = m.arsize;s1.arsize = m.arsize;
    s0.arburst= m.arburst;s1.arburst= m.arburst;
    s0.arlock = m.arlock; s1.arlock = m.arlock;
    s0.arcache= m.arcache;s1.arcache= m.arcache;
    s0.arprot = m.arprot; s1.arprot = m.arprot;

    rdst_d = rdst_q;
    case (rdst_q)
      R_NONE: begin
        if (m.arvalid) begin
          if (sel_s0(m.araddr)) begin s0.arvalid = 1'b1; m.arready = s0.arready; if (ar_hs) rdst_d = R_S0; end
          else if (sel_s1(m.araddr)) begin s1.arvalid = 1'b1; m.arready = s1.arready; if (ar_hs) rdst_d = R_S1; end
          else begin m.arready = 1'b1; if (ar_hs) rdst_d = R_ERR; end
        end
      end
      default: ;
    endcase
  end

  always_comb begin
    m.rvalid = 1'b0; m.rid = '0; m.rdata = '0; m.rresp = 2'b00; m.rlast = 1'b0; s0.rready = 1'b0; s1.rready = 1'b0;
    case (rdst_q)
      R_S0: begin m.rvalid = s0.rvalid; m.rid = s0.rid; m.rdata = s0.rdata; m.rresp = s0.rresp; m.rlast = s0.rlast; s0.rready = m.rready; end
      R_S1: begin m.rvalid = s1.rvalid; m.rid = s1.rid; m.rdata = s1.rdata; m.rresp = s1.rresp; m.rlast = s1.rlast; s1.rready = m.rready; end
      R_ERR: begin m.rvalid = 1'b1; m.rid = m.arid; m.rdata = '0; m.rresp = 2'b11; m.rlast = 1'b1; end
      default: ;
    endcase
  end

  wire read_done = (rdst_q == R_S0 && m.rvalid && m.rready && m.rlast) || (rdst_q == R_S1 && m.rvalid && m.rready && m.rlast) || (rdst_q == R_ERR && m.rvalid && m.rready);
  always_ff @(posedge aclk) begin if (!aresetn) rdst_q <= R_NONE; else if (read_done) rdst_q <= R_NONE; else rdst_q <= rdst_d; end
endmodule
