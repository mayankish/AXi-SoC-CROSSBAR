// ============================================================
// Module      : soc_crossbar
// Project     : soc_crossbar - Tesla AI Hardware Portfolio
// Author      : Mayank
// Description : 2-master, 4-slave AXI4-Lite interconnect for the Tesla SoC
//               integration. Extends the pattern proven in
//               tesla_dv_portfolio/P2_chip_top_inference_tb/rtl/
//               axi_crossbar.v (same fixed-priority arbitration + address-
//               range decode style, already exercised 6/6 passing in that
//               project's own regression) rather than inventing a new
//               architecture - the existing 2-master/3-slave version is
//               reused almost verbatim, just re-targeted at this SoC's
//               actual masters/slaves and extended to a 4th slave.
//
//               NOT modifying P2's own axi_crossbar.v - that file is a
//               separate, already-complete deliverable in a different
//               project. This is a new module built the same way, for a
//               different set of masters/slaves.
//
// Masters:
//   M0 = riscv_ooo_core (via core_axi_adapter) - fixed PRIORITY master,
//        matches P2's own M0/M1 priority order. The core's loads/stores
//        block its pipeline (see riscv_ooo_core/README.md), so it gets
//        first claim on the bus every idle arbitration cycle.
//   M1 = axi4_stream_dma - gets the bus only on a cycle M0 isn't
//        requesting (same "leftover cycles" behavior as P2's M1, which
//        real regression traffic never actually exercised - this SoC's
//        own testbench specifically DOES exercise M1, unlike P2's).
//
// Slaves (addr[15:12] decode, 4KB windows, matching P2's exact scheme):
//   S0 0x0000-0x0FFF : power_gated_tensor_coprocessor (CSR + data window)
//   S1 0x1000-0x1FFF : secure_boot (status/control regs)
//   S2 0x2000-0x2FFF : interrupt_aggregator (status/config regs)
//   S3 0x3000-0x3FFF : power_manager (status/config regs)
//   addr[15:12] >= 4 : unmapped -> SLVERR on both read and write
//
// Arbitration: fixed priority (M0 > M1), independent for write/read
// channels, grant holds for the full transaction (no preemption) - all
// identical semantics to P2's proven arbiter, just written generically
// enough to read as "the same idea," not copy-pasted line for line.
// ============================================================

module soc_crossbar (
    input  wire         clk,
    input  wire         rst_n,

    // ---- Master 0: riscv_ooo_core (via core_axi_adapter) ----
    input  wire [15:0]  m0_awaddr,
    input  wire         m0_awvalid,
    output wire         m0_awready,
    input  wire [31:0]  m0_wdata,
    input  wire [3:0]   m0_wstrb,
    input  wire         m0_wvalid,
    output wire         m0_wready,
    output wire [1:0]   m0_bresp,
    output wire         m0_bvalid,
    input  wire         m0_bready,
    input  wire [15:0]  m0_araddr,
    input  wire         m0_arvalid,
    output wire         m0_arready,
    output wire [31:0]  m0_rdata,
    output wire [1:0]   m0_rresp,
    output wire         m0_rvalid,
    input  wire         m0_rready,

    // ---- Master 1: axi4_stream_dma ----
    input  wire [15:0]  m1_awaddr,
    input  wire         m1_awvalid,
    output wire         m1_awready,
    input  wire [31:0]  m1_wdata,
    input  wire [3:0]   m1_wstrb,
    input  wire         m1_wvalid,
    output wire         m1_wready,
    output wire [1:0]   m1_bresp,
    output wire         m1_bvalid,
    input  wire         m1_bready,
    input  wire [15:0]  m1_araddr,
    input  wire         m1_arvalid,
    output wire         m1_arready,
    output wire [31:0]  m1_rdata,
    output wire [1:0]   m1_rresp,
    output wire         m1_rvalid,
    input  wire         m1_rready,

    // ---- Slave 0: power_gated_tensor_coprocessor ----
    output wire [7:0]   s0_awaddr,
    output wire         s0_awvalid,
    input  wire         s0_awready,
    output wire [31:0]  s0_wdata,
    output wire [3:0]   s0_wstrb,
    output wire         s0_wvalid,
    input  wire         s0_wready,
    input  wire [1:0]   s0_bresp,
    input  wire         s0_bvalid,
    output wire         s0_bready,
    output wire [7:0]   s0_araddr,
    output wire         s0_arvalid,
    input  wire         s0_arready,
    input  wire [31:0]  s0_rdata,
    input  wire [1:0]   s0_rresp,
    input  wire         s0_rvalid,
    output wire         s0_rready,

    // ---- Slave 1: secure_boot ----
    output wire [7:0]   s1_awaddr,
    output wire         s1_awvalid,
    input  wire         s1_awready,
    output wire [31:0]  s1_wdata,
    output wire [3:0]   s1_wstrb,
    output wire         s1_wvalid,
    input  wire         s1_wready,
    input  wire [1:0]   s1_bresp,
    input  wire         s1_bvalid,
    output wire         s1_bready,
    output wire [7:0]   s1_araddr,
    output wire         s1_arvalid,
    input  wire         s1_arready,
    input  wire [31:0]  s1_rdata,
    input  wire [1:0]   s1_rresp,
    input  wire         s1_rvalid,
    output wire         s1_rready,

    // ---- Slave 2: interrupt_aggregator ----
    output wire [7:0]   s2_awaddr,
    output wire         s2_awvalid,
    input  wire         s2_awready,
    output wire [31:0]  s2_wdata,
    output wire [3:0]   s2_wstrb,
    output wire         s2_wvalid,
    input  wire         s2_wready,
    input  wire [1:0]   s2_bresp,
    input  wire         s2_bvalid,
    output wire         s2_bready,
    output wire [7:0]   s2_araddr,
    output wire         s2_arvalid,
    input  wire         s2_arready,
    input  wire [31:0]  s2_rdata,
    input  wire [1:0]   s2_rresp,
    input  wire         s2_rvalid,
    output wire         s2_rready,

    // ---- Slave 3: power_manager ----
    output wire [7:0]   s3_awaddr,
    output wire         s3_awvalid,
    input  wire         s3_awready,
    output wire [31:0]  s3_wdata,
    output wire [3:0]   s3_wstrb,
    output wire         s3_wvalid,
    input  wire         s3_wready,
    input  wire [1:0]   s3_bresp,
    input  wire         s3_bvalid,
    output wire         s3_bready,
    output wire [7:0]   s3_araddr,
    output wire         s3_arvalid,
    input  wire         s3_arready,
    input  wire [31:0]  s3_rdata,
    input  wire [1:0]   s3_rresp,
    input  wire         s3_rvalid,
    output wire         s3_rready
);

localparam [1:0] SEL_S0 = 2'd0, SEL_S1 = 2'd1, SEL_S2 = 2'd2, SEL_S3 = 2'd3;
localparam [1:0] RESP_OKAY = 2'b00, RESP_SLVERR = 2'b10;

function [1:0] decode_sel(input [15:0] addr);
    begin
        case (addr[15:12])
            4'h0: decode_sel = SEL_S0;
            4'h1: decode_sel = SEL_S1;
            4'h2: decode_sel = SEL_S2;
            4'h3: decode_sel = SEL_S3;
            default: decode_sel = 2'b11; // unmapped - handled as SLVERR, no slave selected
        endcase
    end
endfunction

// ============================================================
// Write channel arbitration (fixed priority: M0 > M1)
// ============================================================
reg        wr_busy;
reg        wr_grant_m1;     // 0 = M0 granted, 1 = M1 granted (only meaningful while wr_busy)
reg [1:0]  wr_sel;
reg        wr_unmapped;     // granted master's address didn't decode to any slave

wire wr_want_m0 = m0_awvalid && m0_wvalid;
wire wr_want_m1 = m1_awvalid && m1_wvalid;

wire [1:0] wr_sel_m0 = decode_sel(m0_awaddr);
wire [1:0] wr_sel_m1 = decode_sel(m1_awaddr);

// A write transaction is "done" when B has been returned to the granted master.
wire wr_txn_done = wr_busy &&
                    ( (!wr_grant_m1 && m0_bvalid && m0_bready) ||
                      ( wr_grant_m1 && m1_bvalid && m1_bready) );

always @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
        wr_busy     <= 1'b0;
        wr_grant_m1 <= 1'b0;
        wr_sel      <= SEL_S0;
        wr_unmapped <= 1'b0;
    end else begin
        if (!wr_busy) begin
            if (wr_want_m0) begin
                wr_busy     <= 1'b1;
                wr_grant_m1 <= 1'b0;
                wr_sel      <= wr_sel_m0;
                wr_unmapped <= (m0_awaddr[15:12] > 4'h3);
            end else if (wr_want_m1) begin
                wr_busy     <= 1'b1;
                wr_grant_m1 <= 1'b1;
                wr_sel      <= wr_sel_m1;
                wr_unmapped <= (m1_awaddr[15:12] > 4'h3);
            end
        end else if (wr_txn_done) begin
            wr_busy <= 1'b0;
        end
    end
end

// ============================================================
// Read channel arbitration (fixed priority: M0 > M1) - independent of write
// ============================================================
reg        rd_busy;
reg        rd_grant_m1;
reg [1:0]  rd_sel;
reg        rd_unmapped;

wire rd_want_m0 = m0_arvalid;
wire rd_want_m1 = m1_arvalid;

wire [1:0] rd_sel_m0 = decode_sel(m0_araddr);
wire [1:0] rd_sel_m1 = decode_sel(m1_araddr);

wire rd_txn_done = rd_busy &&
                    ( (!rd_grant_m1 && m0_rvalid && m0_rready) ||
                      ( rd_grant_m1 && m1_rvalid && m1_rready) );

always @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
        rd_busy     <= 1'b0;
        rd_grant_m1 <= 1'b0;
        rd_sel      <= SEL_S0;
        rd_unmapped <= 1'b0;
    end else begin
        if (!rd_busy) begin
            if (rd_want_m0) begin
                rd_busy     <= 1'b1;
                rd_grant_m1 <= 1'b0;
                rd_sel      <= rd_sel_m0;
                rd_unmapped <= (m0_araddr[15:12] > 4'h3);
            end else if (rd_want_m1) begin
                rd_busy     <= 1'b1;
                rd_grant_m1 <= 1'b1;
                rd_sel      <= rd_sel_m1;
                rd_unmapped <= (m1_araddr[15:12] > 4'h3);
            end
        end else if (rd_txn_done) begin
            rd_busy <= 1'b0;
        end
    end
end

// ============================================================
// Write address/data fan-out: granted master -> selected slave
// (only asserted valid while wr_busy and not unmapped; an unmapped write
//  is acknowledged locally below with a synthesized SLVERR, never
//  forwarded to any slave)
// ============================================================
wire granted_m0_wr = wr_busy && !wr_grant_m1;
wire granted_m1_wr = wr_busy &&  wr_grant_m1;
wire wr_fwd        = wr_busy && !wr_unmapped;

wire [15:0] gr_awaddr = granted_m1_wr ? m1_awaddr : m0_awaddr;
wire [31:0] gr_wdata  = granted_m1_wr ? m1_wdata  : m0_wdata;
wire [3:0]  gr_wstrb  = granted_m1_wr ? m1_wstrb  : m0_wstrb;
wire        gr_awvalid= granted_m1_wr ? m1_awvalid: m0_awvalid;
wire        gr_wvalid = granted_m1_wr ? m1_wvalid : m0_wvalid;
wire        gr_bready = granted_m1_wr ? m1_bready : m0_bready;

assign s0_awaddr = gr_awaddr[7:0]; assign s0_wdata = gr_wdata; assign s0_wstrb = gr_wstrb;
assign s1_awaddr = gr_awaddr[7:0]; assign s1_wdata = gr_wdata; assign s1_wstrb = gr_wstrb;
assign s2_awaddr = gr_awaddr[7:0]; assign s2_wdata = gr_wdata; assign s2_wstrb = gr_wstrb;
assign s3_awaddr = gr_awaddr[7:0]; assign s3_wdata = gr_wdata; assign s3_wstrb = gr_wstrb;

assign s0_awvalid = wr_fwd && (wr_sel == SEL_S0) && gr_awvalid;
assign s1_awvalid = wr_fwd && (wr_sel == SEL_S1) && gr_awvalid;
assign s2_awvalid = wr_fwd && (wr_sel == SEL_S2) && gr_awvalid;
assign s3_awvalid = wr_fwd && (wr_sel == SEL_S3) && gr_awvalid;

assign s0_wvalid = wr_fwd && (wr_sel == SEL_S0) && gr_wvalid;
assign s1_wvalid = wr_fwd && (wr_sel == SEL_S1) && gr_wvalid;
assign s2_wvalid = wr_fwd && (wr_sel == SEL_S2) && gr_wvalid;
assign s3_wvalid = wr_fwd && (wr_sel == SEL_S3) && gr_wvalid;

assign s0_bready = wr_fwd && (wr_sel == SEL_S0) && gr_bready;
assign s1_bready = wr_fwd && (wr_sel == SEL_S1) && gr_bready;
assign s2_bready = wr_fwd && (wr_sel == SEL_S2) && gr_bready;
assign s3_bready = wr_fwd && (wr_sel == SEL_S3) && gr_bready;

wire sel_s0_wr_resp = (wr_sel == SEL_S0);
wire sel_s1_wr_resp = (wr_sel == SEL_S1);
wire sel_s2_wr_resp = (wr_sel == SEL_S2);
wire sel_s3_wr_resp = (wr_sel == SEL_S3);

wire [1:0] muxed_bresp = wr_unmapped ? RESP_SLVERR
                        : sel_s0_wr_resp ? s0_bresp
                        : sel_s1_wr_resp ? s1_bresp
                        : sel_s2_wr_resp ? s2_bresp
                        : sel_s3_wr_resp ? s3_bresp
                        : RESP_SLVERR;

wire muxed_bvalid = wr_unmapped ? wr_busy
                   : sel_s0_wr_resp ? s0_bvalid
                   : sel_s1_wr_resp ? s1_bvalid
                   : sel_s2_wr_resp ? s2_bvalid
                   : sel_s3_wr_resp ? s3_bvalid
                   : 1'b0;

// AW/W accepted (per-master, only meaningful while that master holds grant)
assign m0_awready = granted_m0_wr && (wr_unmapped || (sel_s0_wr_resp ? s0_awready : sel_s1_wr_resp ? s1_awready : sel_s2_wr_resp ? s2_awready : sel_s3_wr_resp ? s3_awready : 1'b1));
assign m0_wready  = granted_m0_wr && (wr_unmapped || (sel_s0_wr_resp ? s0_wready  : sel_s1_wr_resp ? s1_wready  : sel_s2_wr_resp ? s2_wready  : sel_s3_wr_resp ? s3_wready  : 1'b1));
assign m1_awready = granted_m1_wr && (wr_unmapped || (sel_s0_wr_resp ? s0_awready : sel_s1_wr_resp ? s1_awready : sel_s2_wr_resp ? s2_awready : sel_s3_wr_resp ? s3_awready : 1'b1));
assign m1_wready  = granted_m1_wr && (wr_unmapped || (sel_s0_wr_resp ? s0_wready  : sel_s1_wr_resp ? s1_wready  : sel_s2_wr_resp ? s2_wready  : sel_s3_wr_resp ? s3_wready  : 1'b1));

assign m0_bresp  = muxed_bresp;
assign m0_bvalid = granted_m0_wr && muxed_bvalid;
assign m1_bresp  = muxed_bresp;
assign m1_bvalid = granted_m1_wr && muxed_bvalid;

// ============================================================
// Read address fan-out + response mux (mirrors the write side)
// ============================================================
wire granted_m0_rd = rd_busy && !rd_grant_m1;
wire granted_m1_rd = rd_busy &&  rd_grant_m1;
wire rd_fwd        = rd_busy && !rd_unmapped;

wire [15:0] gr_araddr = granted_m1_rd ? m1_araddr : m0_araddr;
wire        gr_arvalid= granted_m1_rd ? m1_arvalid: m0_arvalid;
wire        gr_rready = granted_m1_rd ? m1_rready : m0_rready;

assign s0_araddr = gr_araddr[7:0];
assign s1_araddr = gr_araddr[7:0];
assign s2_araddr = gr_araddr[7:0];
assign s3_araddr = gr_araddr[7:0];

assign s0_arvalid = rd_fwd && (rd_sel == SEL_S0) && gr_arvalid;
assign s1_arvalid = rd_fwd && (rd_sel == SEL_S1) && gr_arvalid;
assign s2_arvalid = rd_fwd && (rd_sel == SEL_S2) && gr_arvalid;
assign s3_arvalid = rd_fwd && (rd_sel == SEL_S3) && gr_arvalid;

assign s0_rready = rd_fwd && (rd_sel == SEL_S0) && gr_rready;
assign s1_rready = rd_fwd && (rd_sel == SEL_S1) && gr_rready;
assign s2_rready = rd_fwd && (rd_sel == SEL_S2) && gr_rready;
assign s3_rready = rd_fwd && (rd_sel == SEL_S3) && gr_rready;

wire sel_s0_rd = (rd_sel == SEL_S0);
wire sel_s1_rd = (rd_sel == SEL_S1);
wire sel_s2_rd = (rd_sel == SEL_S2);
wire sel_s3_rd = (rd_sel == SEL_S3);

wire [31:0] muxed_rdata = sel_s0_rd ? s0_rdata : sel_s1_rd ? s1_rdata : sel_s2_rd ? s2_rdata : sel_s3_rd ? s3_rdata : 32'b0;

wire [1:0] muxed_rresp = rd_unmapped ? RESP_SLVERR
                        : sel_s0_rd ? s0_rresp
                        : sel_s1_rd ? s1_rresp
                        : sel_s2_rd ? s2_rresp
                        : sel_s3_rd ? s3_rresp
                        : RESP_SLVERR;

wire muxed_rvalid = rd_unmapped ? rd_busy
                    : sel_s0_rd ? s0_rvalid
                    : sel_s1_rd ? s1_rvalid
                    : sel_s2_rd ? s2_rvalid
                    : sel_s3_rd ? s3_rvalid
                    : 1'b0;

assign m0_arready = granted_m0_rd && (rd_unmapped || (sel_s0_rd ? s0_arready : sel_s1_rd ? s1_arready : sel_s2_rd ? s2_arready : sel_s3_rd ? s3_arready : 1'b1));
assign m1_arready = granted_m1_rd && (rd_unmapped || (sel_s0_rd ? s0_arready : sel_s1_rd ? s1_arready : sel_s2_rd ? s2_arready : sel_s3_rd ? s3_arready : 1'b1));

assign m0_rdata  = muxed_rdata;
assign m0_rresp  = muxed_rresp;
assign m0_rvalid = granted_m0_rd && muxed_rvalid;
assign m1_rdata  = muxed_rdata;
assign m1_rresp  = muxed_rresp;
assign m1_rvalid = granted_m1_rd && muxed_rvalid;

endmodule
