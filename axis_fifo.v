module axis_fifo #(
    parameter DATA_WIDTH = 8,
    parameter DEPTH = 16
)(
    input  logic                   clk,
    input  logic                   rst_n,

    // AXI Stream Slave (Write Interface)
    input  logic                   s_axis_tvalid,
    output logic                   s_axis_tready,
    input  logic [DATA_WIDTH-1:0]  s_axis_tdata,

    // AXI Stream Master (Read Interface)
    output logic                   m_axis_tvalid,
    input  logic                   m_axis_tready,
    output logic [DATA_WIDTH-1:0]  m_axis_tdata
);

    // Internal Signals
    logic                   fifo_wr_en;
    logic                   fifo_rd_en;
    logic                   fifo_full;
    logic                   fifo_empty;
    logic [DATA_WIDTH-1:0]  fifo_rdata;
    
    // Instantiate the FIFO
    fifo #(
        .DATA_WIDTH(DATA_WIDTH),
        .DEPTH(DEPTH)
    ) u_fifo (
        .clk    (clk),
        .rst_n  (rst_n),
        .wr_en  (fifo_wr_en),
        .wdata  (s_axis_tdata),
        .rd_en  (fifo_rd_en),
        .rdata  (fifo_rdata),
        .full   (fifo_full),
        .empty  (fifo_empty)
    );

    // -------------------------------------------------------------------------
    // Write Logic (Slave)
    // -------------------------------------------------------------------------
    // We are ready to accept data if the FIFO is not full.
    assign s_axis_tready = !fifo_full;
    
    // Write to FIFO only if Valid (Master has data) and Ready (We have space)
    assign fifo_wr_en = s_axis_tvalid && s_axis_tready;


    // -------------------------------------------------------------------------
    // Read Logic (Master) - First Word Fall Through (FWFT)
    // -------------------------------------------------------------------------
    // Logic to convert standard 1-cycle latency FIFO to AXI Valid/Ready
    
    // We can accept a new read if:
    // 1. The output is currently NOT valid (buffer empty)
    // 2. OR the output IS valid, but the downstream slave is accepting it (tready=1)
    logic internal_ready;
    assign internal_ready = !m_axis_tvalid || m_axis_tready;
    
    // If we are ready for new data, and the FIFO has data, read it.
    assign fifo_rd_en = internal_ready && !fifo_empty;
    
    // Output Valid Control
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            m_axis_tvalid <= 1'b0;
        end else begin
            // If we are ready to change state (either empty or moving content)
            if (internal_ready) begin
                // The new valid state depends on if we successfully issued a read
                m_axis_tvalid <= !fifo_empty;
            end
            // Else: We are stalled (Valid=1, Ready=0), so Valid stays 1.
        end
    end

    // Data Output
    // Since fifo_rdata updates 1 cycle after rd_en, and m_axis_tvalid updates 1 cycle after rd_en (logic above),
    // they are perfectly aligned.
    assign m_axis_tdata = fifo_rdata;

endmodule
