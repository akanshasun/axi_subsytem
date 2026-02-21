// tb_top.sv - Simple non-UVM testbench driving AXI manager transactions
`timescale 1ns/1ps
module tb_top;
  logic aclk, aresetn;
  initial begin aclk = 0; forever #5 aclk = ~aclk; end // 100 MHz
  initial begin aresetn = 0; repeat (10) @(posedge aclk); aresetn = 1; end

  // Manager interface
  axi_if #(.ID_WIDTH(4), .ADDR_WIDTH(32), .DATA_WIDTH(32)) axi_m (.aclk(aclk), .aresetn(aresetn));

  // DUT
  axi_subsystem_top #(.ID_WIDTH(4), .ADDR_WIDTH(32), .DATA_WIDTH(32)) dut (
    .aclk(aclk), .aresetn(aresetn), .m(axi_m.slave)
  );

  // Bind assertions (enable with -DASSERT_ON)
  `ifdef ASSERT_ON
  axi_sva_bind #(.ID_WIDTH(4), .ADDR_WIDTH(32), .DATA_WIDTH(32)) u_bind (
    .clk(aclk), .rstn(aresetn), .m(axi_m)
  );
  `endif

  // ------------------- Simple AXI manager tasks -------------------
  localparam [2:0] SIZE_4B = 3'd2; // 2^2 = 4 bytes
  localparam [1:0] BURST_INCR = 2'b01;

  task automatic axi_write_single(input [31:0] addr, input [31:0] data);
    begin
      // AW
      axi_m.awid    <= 4'h1; axi_m.awaddr <= addr; axi_m.awlen <= 8'd0; axi_m.awsize <= SIZE_4B; axi_m.awburst <= BURST_INCR;
      axi_m.awlock  <= 1'b0; axi_m.awcache<= 4'h0; axi_m.awprot <= 3'h0; axi_m.awvalid<= 1'b1;
      @(posedge aclk); while (!axi_m.awready) @(posedge aclk); axi_m.awvalid <= 1'b0;
      // W
      axi_m.wdata <= data; axi_m.wstrb <= 4'hF; axi_m.wlast <= 1'b1; axi_m.wvalid <= 1'b1;
      @(posedge aclk); while (!axi_m.wready) @(posedge aclk); axi_m.wvalid <= 1'b0; axi_m.wlast <= 1'b0;
      // B
      axi_m.bready <= 1'b1; @(posedge aclk); while (!axi_m.bvalid) @(posedge aclk); $display("[B] addr=0x%08x bresp=%0d", addr, axi_m.bresp); axi_m.bready <= 1'b0;
    end
  endtask

  task automatic axi_read_single(input [31:0] addr, output [31:0] data);
    begin
      // AR
      axi_m.arid    <= 4'h2; axi_m.araddr <= addr; axi_m.arlen <= 8'd0; axi_m.arsize <= SIZE_4B; axi_m.arburst <= BURST_INCR;
      axi_m.arlock  <= 1'b0; axi_m.arcache<= 4'h0; axi_m.arprot <= 3'h0; axi_m.arvalid<= 1'b1;
      @(posedge aclk); while (!axi_m.arready) @(posedge aclk); axi_m.arvalid <= 1'b0;
      // R
      axi_m.rready <= 1'b1; @(posedge aclk); while (!axi_m.rvalid) @(posedge aclk);
      data = axi_m.rdata; $display("[R] addr=0x%08x data=0x%08x rresp=%0d", addr, data, axi_m.rresp);
      @(posedge aclk); axi_m.rready <= 1'b0; // single beat; rlast should be 1
    end
  endtask

  task automatic axi_write_incr_burst(input [31:0] addr, input int beats, input [31:0] start_data);
    begin
      // AW
      axi_m.awid<=4'h1; axi_m.awaddr<=addr; axi_m.awlen<=beats-1; axi_m.awsize<=SIZE_4B; axi_m.awburst<=BURST_INCR;
      axi_m.awlock<=0; axi_m.awcache<=0; axi_m.awprot<=0; axi_m.awvalid<=1'b1;
      @(posedge aclk); while(!axi_m.awready) @(posedge aclk); axi_m.awvalid<=1'b0;
      // W beats
      for (int i=0;i<beats;i++) begin
        axi_m.wdata <= start_data + i; axi_m.wstrb <= 4'hF; axi_m.wlast <= (i==beats-1); axi_m.wvalid <= 1'b1;
        @(posedge aclk); while(!axi_m.wready) @(posedge aclk);
        axi_m.wvalid <= 1'b0; axi_m.wlast <= 1'b0;
      end
      // B
      axi_m.bready<=1'b1; @(posedge aclk); while(!axi_m.bvalid) @(posedge aclk);
      $display("[B] burst addr=0x%08x bresp=%0d", addr, axi_m.bresp); axi_m.bready<=1'b0;
    end
  endtask

  task automatic axi_read_incr_burst(input [31:0] addr, input int beats, output int unsigned sum);
    int got=0; sum=0; begin
      // AR
      axi_m.arid<=4'h2; axi_m.araddr<=addr; axi_m.arlen<=beats-1; axi_m.arsize<=SIZE_4B; axi_m.arburst<=BURST_INCR;
      axi_m.arlock<=0; axi_m.arcache<=0; axi_m.arprot<=0; axi_m.arvalid<=1'b1;
      @(posedge aclk); while(!axi_m.arready) @(posedge aclk); axi_m.arvalid<=1'b0;
      // R beats
      axi_m.rready<=1'b1;
      while (got < beats) begin @(posedge aclk); if (axi_m.rvalid) begin sum += axi_m.rdata; got++; if (axi_m.rlast) ; end end
      axi_m.rready<=1'b0;
      $display("[R] burst addr=0x%08x beats=%0d complete", addr, beats);
    end
  endtask

  // init defaults
  initial begin
    axi_m.awvalid=0; axi_m.wvalid=0; axi_m.bready=0; axi_m.arvalid=0; axi_m.rready=0;
    axi_m.awid='0; axi_m.awaddr='0; axi_m.awlen='0; axi_m.awsize='0; axi_m.awburst='0; axi_m.awlock='0; axi_m.awcache='0; axi_m.awprot='0;
    axi_m.wdata='0; axi_m.wstrb='0; axi_m.wlast='0; axi_m.arid='0; axi_m.araddr='0; axi_m.arlen='0; axi_m.arsize='0; axi_m.arburst='0; axi_m.arlock='0; axi_m.arcache='0; axi_m.arprot='0;
  end

  // Test sequence
  initial begin
    @(posedge aresetn);
    // Program control regs: disable stalls
    axi_write_single(32'h4000_0000, 32'h0000_0000); // W stall
    axi_write_single(32'h4000_0008, 32'h0000_0000); // R stall
    axi_write_single(32'h4000_0010, 32'h0000_0000); // BUGS off

    // Write a 4-beat burst to RAM and read back
    axi_write_incr_burst(32'h0000_0000, 4, 32'h1000_0000);
    int unsigned sum; axi_read_incr_burst(32'h0000_0000, 4, sum);

    // Unmapped region -> DECERR
    axi_write_single(32'h2000_0000, 32'hDEAD_BEEF);
    int unsigned d; axi_read_single(32'h2000_0000, d);

    // Illegal: burst to CTRL (should SLVERR)
    axi_write_incr_burst(32'h4000_0000, 2, 32'hAAAA_0000);

    $display("TB done.");
    #50 $finish;
  end
endmodule
