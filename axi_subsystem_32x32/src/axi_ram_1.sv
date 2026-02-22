// axi_ram.sv - Simple AXI4 RAM (INCR only), single outstanding, optional stalls

module axi_ram #(
  parameter int ID_WIDTH    = 4,
  parameter int ADDR_WIDTH  = 32,
  parameter int DATA_WIDTH  = 32,
  parameter int STRB_WIDTH  = DATA_WIDTH/8,
  parameter int DEPTH_BYTES = 65536
)(
  input  logic aclk,
  input  logic aresetn,

  axi_if.slave s,

  input  logic        stall_w_enable,
  input  logic [7:0]  stall_w_period,
  input  logic        stall_r_enable,
  input  logic [7:0]  stall_r_period
);

  localparam int WORD_BYTES = STRB_WIDTH;
  localparam int ADDR_LSBS  = $clog2(WORD_BYTES);
  localparam int STRB_LOG2  = $clog2(STRB_WIDTH);

  // --------------------------------------------------------------------------
  // Memory
  // --------------------------------------------------------------------------
  logic [7:0] mem [0:DEPTH_BYTES-1];

  // --------------------------------------------------------------------------
  // WRITE ADDRESS CHANNEL
  // --------------------------------------------------------------------------
  logic has_aw;
  logic [ID_WIDTH-1:0]   awid_q;
  logic [ADDR_WIDTH-1:0] awaddr_q;
  logic [7:0]            awlen_q;
  logic [2:0]            awsize_q;
  logic [1:0]            awburst_q;

  wire aw_hs = s.awvalid & s.awready;
  assign s.awready = !has_aw;  // single outstanding write

  always_ff @(posedge aclk) begin
    if (!aresetn) begin
      has_aw <= 1'b0;
    end
    else if (aw_hs) begin
      has_aw    <= 1'b1;
      awid_q    <= s.awid;
      awaddr_q  <= s.awaddr;
      awlen_q   <= s.awlen;
      awsize_q  <= s.awsize;
      awburst_q <= s.awburst;
    end
    else if (s.bvalid && s.bready) begin
      has_aw <= 1'b0;
    end
  end

  // --------------------------------------------------------------------------
  // WRITE DATA CHANNEL + STALL
  // --------------------------------------------------------------------------
  logic [7:0] wstall_cnt;
  always_ff @(posedge aclk) begin
    if (!aresetn || !stall_w_enable)
      wstall_cnt <= '0;
    else if (s.wvalid && !s.wready)
      wstall_cnt <= wstall_cnt + 8'd1;
  end

  assign s.wready = !stall_w_enable ? 1'b1 :
                    (wstall_cnt == stall_w_period);

  logic write_active;
  logic [ADDR_WIDTH-1:0] waddr;
  logic [7:0] beats_rem;

  always_ff @(posedge aclk) begin
    if (!aresetn) begin
      write_active <= 1'b0;
      waddr        <= '0;
      beats_rem    <= '0;
    end
    else begin
      if (aw_hs) begin
        write_active <= 1'b1;
        waddr        <= s.awaddr;
        beats_rem    <= s.awlen;
      end
      else if (s.wvalid && s.wready) begin
        for (int b=0; b<STRB_WIDTH; b++)
          if (s.wstrb[b])
            mem[waddr + b] <= s.wdata[8*b +: 8];

        if (s.wlast)
          write_active <= 1'b0;
        else begin
          waddr     <= waddr + (1 << awsize_q);
          if (beats_rem != 0)
            beats_rem <= beats_rem - 8'd1;
        end
      end
    end
  end

  wire misaligned_w =
       (awburst_q != 2'b01) ||
       (awsize_q  < STRB_LOG2) ||
       (awaddr_q[ADDR_LSBS-1:0] != '0);

  assign s.bvalid = !write_active && has_aw;
  assign s.bid    = awid_q;
  assign s.bresp  = misaligned_w ? 2'b10 : 2'b00;

  // --------------------------------------------------------------------------
  // READ ADDRESS + DATA CHANNEL (MERGED FSM)
  // --------------------------------------------------------------------------
  logic has_ar;
  logic read_active;

  logic [ID_WIDTH-1:0]   arid_q;
  logic [ADDR_WIDTH-1:0] raddr;
  logic [7:0]            r_beats_rem;
  logic [2:0]            arsize_q;
  logic [1:0]            arburst_q;

  wire ar_hs = s.arvalid & s.arready;
  assign s.arready = !has_ar;

  logic [7:0] rstall_cnt;
  always_ff @(posedge aclk) begin
    if (!aresetn || !stall_r_enable)
      rstall_cnt <= '0;
    else if (s.rvalid && !s.rready)
      rstall_cnt <= rstall_cnt + 8'd1;
  end

  wire r_can_send =
       !stall_r_enable ? 1'b1 :
       (rstall_cnt == stall_r_period);

  wire misaligned_r =
       (arburst_q != 2'b01) ||
       (arsize_q  < STRB_LOG2) ||
       (raddr[ADDR_LSBS-1:0] != '0);

  always_ff @(posedge aclk) begin
    if (!aresetn) begin
      has_ar      <= 1'b0;
      read_active <= 1'b0;

      raddr       <= '0;
      r_beats_rem <= '0;
      arid_q      <= '0;
      arsize_q    <= '0;
      arburst_q   <= '0;

      s.rvalid    <= 1'b0;
      s.rlast     <= 1'b0;
    end
    else begin
      // Capture AR
      if (ar_hs) begin
        has_ar      <= 1'b1;
        read_active <= 1'b1;

        arid_q      <= s.arid;
        raddr       <= s.araddr;
        r_beats_rem <= s.arlen;
        arsize_q    <= s.arsize;
        arburst_q   <= s.arburst;

        s.rvalid    <= 1'b0;
      end

      // Send R
      else if (read_active && r_can_send && !s.rvalid) begin
        s.rvalid <= 1'b1;
        s.rid    <= arid_q;
        s.rresp  <= misaligned_r ? 2'b10 : 2'b00;

        for (int b=0; b<STRB_WIDTH; b++)
          s.rdata[8*b +: 8] <= mem[raddr + b];

        s.rlast <= (r_beats_rem == 0);
      end

      // R handshake
      else if (s.rvalid && s.rready) begin
        s.rvalid <= 1'b0;

        if (!s.rlast) begin
          raddr       <= raddr + (1 << arsize_q);
          r_beats_rem <= r_beats_rem - 8'd1;
        end
        else begin
          read_active <= 1'b0;
          has_ar      <= 1'b0;
        end
      end
    end
  end

endmodule
