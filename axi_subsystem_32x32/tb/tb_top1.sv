`timescale 1ns/1ps

module tb_top;

  // --------------------------------------------------------------------------
  // Clock / Reset
  // --------------------------------------------------------------------------
  logic aclk, aresetn;

  initial begin
    aclk = 0;
    forever #5 aclk = ~aclk; // 100 MHz
  end

  initial begin
    aresetn = 0;
    repeat (10) @(posedge aclk);
    aresetn = 1;
  end

  // --------------------------------------------------------------------------
  // AXI Interface (Master)
  // --------------------------------------------------------------------------
  axi_if #(
    .ID_WIDTH(4),
    .ADDR_WIDTH(32),
    .DATA_WIDTH(32)
  ) axi_m (
    .aclk(aclk),
    .aresetn(aresetn)
  );

  // --------------------------------------------------------------------------
  // DUT
  // --------------------------------------------------------------------------
  axi_subsystem_top #(
    .ID_WIDTH(4),
    .ADDR_WIDTH(32),
    .DATA_WIDTH(32)
  ) dut (
    .aclk(aclk),
    .aresetn(aresetn),
    .m(axi_m.slave)
  );

  // --------------------------------------------------------------------------
  // AXI constants
  // --------------------------------------------------------------------------
  localparam [2:0] SIZE_4B      = 3'd2;
  localparam [1:0] BURST_INCR   = 2'b01;

  // --------------------------------------------------------------------------
  // Handshake helpers (AXI-safe)
  // --------------------------------------------------------------------------
  task automatic wait_aw_hs();
    while (!(axi_m.awvalid && axi_m.awready))
      @(posedge aclk);
  endtask

  task automatic wait_w_hs();
    while (!(axi_m.wvalid && axi_m.wready))
      @(posedge aclk);
  endtask

  task automatic wait_b_hs();
    while (!(axi_m.bvalid && axi_m.bready))
      @(posedge aclk);
  endtask

  task automatic wait_ar_hs();
    while (!(axi_m.arvalid && axi_m.arready))
      @(posedge aclk);
  endtask

  task automatic wait_r_hs();
    while (!(axi_m.rvalid && axi_m.rready))
      @(posedge aclk);
  endtask

  // --------------------------------------------------------------------------
  // AXI WRITE (single beat)
  // --------------------------------------------------------------------------
  task automatic axi_write_single(input [31:0] addr, input [31:0] data);
    begin
      // AW
      axi_m.awid     <= 4'h1;
      axi_m.awaddr  <= addr;
      axi_m.awlen   <= 8'd0;
      axi_m.awsize  <= SIZE_4B;
      axi_m.awburst <= BURST_INCR;
      axi_m.awlock  <= 1'b0;
      axi_m.awcache <= 4'h0;
      axi_m.awprot  <= 3'h0;
      axi_m.awvalid <= 1'b1;
      $display("DEBUG1");
      wait_aw_hs();
      axi_m.awvalid <= 1'b0;
      $display("DEBUG2");
      // W
      axi_m.wdata  <= data;
      axi_m.wstrb  <= 4'hF;
      axi_m.wlast  <= 1'b1;
      axi_m.wvalid <= 1'b1;
      $display("DEBUG3");
      wait_w_hs();
      axi_m.wvalid <= 1'b0;
      axi_m.wlast  <= 1'b0;
      $display("DEBUG4");
      // B
      axi_m.bready <= 1'b1;
      wait_b_hs();
      $display("[WRITE] addr=0x%08x bresp=%0d", addr, axi_m.bresp);
      axi_m.bready <= 1'b0;
    end
  endtask

  // --------------------------------------------------------------------------
  // AXI READ (single beat)
  // --------------------------------------------------------------------------
  task automatic axi_read_single(input [31:0] addr, output [31:0] data);
    begin
      // AR
      axi_m.arid     <= 4'h2;
      axi_m.araddr  <= addr;
      axi_m.arlen   <= 8'd0;
      axi_m.arsize  <= SIZE_4B;
      axi_m.arburst <= BURST_INCR;
      axi_m.arlock  <= 1'b0;
      axi_m.arcache <= 4'h0;
      axi_m.arprot  <= 3'h0;
      axi_m.arvalid <= 1'b1;

      wait_ar_hs();
      axi_m.arvalid <= 1'b0;

      // R
      axi_m.rready <= 1'b1;
      wait_r_hs();
      data = axi_m.rdata;
      $display("[READ ] addr=0x%08x data=0x%08x rresp=%0d",
               addr, data, axi_m.rresp);
      axi_m.rready <= 1'b0;
    end
  endtask

  // --------------------------------------------------------------------------
  // AXI BURST WRITE (INCR)
  // --------------------------------------------------------------------------
  task automatic axi_write_incr_burst(
    input [31:0] addr,
    input int beats,
    input [31:0] start_data
  );
    begin
      // AW
      axi_m.awid     <= 4'h1;
      axi_m.awaddr  <= addr;
      axi_m.awlen   <= beats-1;
      axi_m.awsize  <= SIZE_4B;
      axi_m.awburst <= BURST_INCR;
      axi_m.awvalid <= 1'b1;

      wait_aw_hs();
      axi_m.awvalid <= 1'b0;

      // W beats
      for (int i=0; i<beats; i++) begin
        axi_m.wdata  <= start_data + i;
        axi_m.wstrb  <= 4'hF;
        axi_m.wlast  <= (i == beats-1);
        axi_m.wvalid <= 1'b1;

        wait_w_hs();
        axi_m.wvalid <= 1'b0;
        axi_m.wlast  <= 1'b0;
      end

      // B
      axi_m.bready <= 1'b1;
      wait_b_hs();
      $display("[WRITE BURST] addr=0x%08x beats=%0d bresp=%0d",
               addr, beats, axi_m.bresp);
      axi_m.bready <= 1'b0;
    end
  endtask

  // --------------------------------------------------------------------------
  // AXI BURST READ (INCR)
  // --------------------------------------------------------------------------
  task automatic axi_read_incr_burst(
    input [31:0] addr,
    input int beats,
    output int unsigned sum
  );
    int got;
    begin
      sum = 0;
      got = 0;

      // AR
      axi_m.arid     <= 4'h2;
      axi_m.araddr  <= addr;
      axi_m.arlen   <= beats-1;
      axi_m.arsize  <= SIZE_4B;
      axi_m.arburst <= BURST_INCR;
      axi_m.arvalid <= 1'b1;

      wait_ar_hs();
      axi_m.arvalid <= 1'b0;

      // R beats
      axi_m.rready <= 1'b1;
      while (got < beats) begin
        wait_r_hs();
        sum += axi_m.rdata;
        got++;
      end
      axi_m.rready <= 1'b0;

      $display("[READ BURST ] addr=0x%08x beats=%0d sum=0x%08x",
               addr, beats, sum);
    end
  endtask

  // --------------------------------------------------------------------------
  // Init defaults
  // --------------------------------------------------------------------------
  initial begin
    axi_m.awvalid = 0;
    axi_m.wvalid  = 0;
    axi_m.bready  = 0;
    axi_m.arvalid = 0;
    axi_m.rready  = 0;
  end

  // --------------------------------------------------------------------------
  // Watchdog (prevents infinite hangs)
  // --------------------------------------------------------------------------

  // --------------------------------------------------------------------------
  // Test sequence
  // --------------------------------------------------------------------------
  int unsigned sum;
  int unsigned d;

  initial begin
  $dumpfile("waves.vcd");
  $dumpvars(1);

  end
  
  initial begin
    @(posedge aresetn);

    // Disable stalls
    axi_write_single(32'h4000_0000, 32'h0); // W stall OFF
    //axi_write_single(32'h4000_0008, 32'h0); // R stall OFF

    // RAM test
    //axi_write_incr_burst(32'h0000_0000, 4, 32'h1000_0000);
    //axi_read_incr_burst (32'h0000_0000, 4, sum);

    // DECERR test
    //axi_write_single(32'h2000_0000, 32'hDEAD_BEEF);
    //axi_read_single (32'h2000_0000, d);

    $display("TB DONE");
    #50 $finish;
  end

endmodule
