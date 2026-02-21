// axi_if.sv (32-bit addr/data default)
interface axi_if #(
  parameter int ID_WIDTH   = 4,
  parameter int ADDR_WIDTH = 32,
  parameter int DATA_WIDTH = 32,
  parameter int STRB_WIDTH = DATA_WIDTH/8
)(
  input  logic aclk,
  input  logic aresetn
);
  // Write address channel
  logic [ID_WIDTH-1:0]    awid;
  logic [ADDR_WIDTH-1:0]  awaddr;
  logic [7:0]             awlen;    // beats-1
  logic [2:0]             awsize;   // bytes = 2^awsize
  logic [1:0]             awburst;  // 01=INCR
  logic                   awlock;
  logic [3:0]             awcache;
  logic [2:0]             awprot;
  logic                   awvalid;
  logic                   awready;

  // Write data channel
  logic [DATA_WIDTH-1:0]  wdata;
  logic [STRB_WIDTH-1:0]  wstrb;
  logic                   wlast;
  logic                   wvalid;
  logic                   wready;

  // Write response channel
  logic [ID_WIDTH-1:0]    bid;
  logic [1:0]             bresp;    // 00=OKAY, 10=SLVERR, 11=DECERR
  logic                   bvalid;
  logic                   bready;

  // Read address channel
  logic [ID_WIDTH-1:0]    arid;
  logic [ADDR_WIDTH-1:0]  araddr;
  logic [7:0]             arlen;    // beats-1
  logic [2:0]             arsize;   // bytes = 2^arsize
  logic [1:0]             arburst;  // 01=INCR
  logic                   arlock;
  logic [3:0]             arcache;
  logic [2:0]             arprot;
  logic                   arvalid;
  logic                   arready;

  // Read data channel
  logic [ID_WIDTH-1:0]    rid;
  logic [DATA_WIDTH-1:0]  rdata;
  logic [1:0]             rresp;    // 00=OKAY, 10=SLVERR, 11=DECERR
  logic                   rlast;
  logic                   rvalid;
  logic                   rready;

  modport master (
    input  aclk, aresetn,
    output awid, awaddr, awlen, awsize, awburst, awlock, awcache, awprot, awvalid,
    input  awready,
    output wdata, wstrb, wlast, wvalid,
    input  wready,
    input  bid, bresp, bvalid,
    output bready,
    output arid, araddr, arlen, arsize, arburst, arlock, arcache, arprot, arvalid,
    input  arready,
    input  rid, rdata, rresp, rlast, rvalid,
    output rready
  );

  modport slave (
    input  aclk, aresetn,
    input  awid, awaddr, awlen, awsize, awburst, awlock, awcache, awprot, awvalid,
    output awready,
    input  wdata, wstrb, wlast, wvalid,
    output wready,
    output bid, bresp, bvalid,
    input  bready,
    input  arid, araddr, arlen, arsize, arburst, arlock, arcache, arprot, arvalid,
    output arready,
    output rid, rdata, rresp, rlast, rvalid,
    input  rready
  );
endinterface
