// File: rtl/ptw.v
// Description: FSM-based 1-level Page-Table Walker (PTW)

`timescale 1ns/1ps

module ptw #(
    parameter VAW = 32,
    parameter PAW = 32
)(
    input wire clk,
    input wire rst_n,
    input wire en,                   // Clock-enable for low power

    // Trigger on TLB miss
    input wire miss_req,
    input wire [VAW-13:0] miss_vpn,  // Virtual Page Number that missed
    input wire [7:0] miss_asid,      // ASID of the missing page
    input wire [PAW-13:0] satp_base_ppn, // CSR register: physical base address of Page Table (in PPN format)

    // Main Memory Read Interface
    output reg mem_req,
    output reg [PAW-1:0] mem_addr,
    input wire mem_rdy,
    input wire [31:0] mem_rdata,     // PTE retrieved from memory
    input wire mem_err,              // Bus/Memory fault error

    // Refill Interface to TLB
    output reg rf_valid,
    output reg [VAW-13:0] rf_vpn,
    output reg [7:0] rf_asid,
    output reg [PAW-13:0] rf_ppn,
    output reg rf_r,
    output reg rf_w,
    output reg rf_x,
    output reg rf_u,
    output reg rf_v,

    // Fault Output
    output reg bus_fault
);

    // State definitions
    localparam STATE_IDLE = 2'b00;
    localparam STATE_READ = 2'b01;
    localparam STATE_OUT  = 2'b10;

    reg [1:0] st;

    // Calculate Page Table Entry Address: satp_base_ppn << 12 + miss_vpn * 4
    // since each entry is a 32-bit (4-byte) word.
    wire [PAW-1:0] pte_addr = {satp_base_ppn, 12'b0} + {miss_vpn, 2'b00};

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            st <= STATE_IDLE;
            mem_req <= 1'b0;
            mem_addr <= {PAW{1'b0}};
            rf_valid <= 1'b0;
            rf_vpn <= {VAW-12{1'b0}};
            rf_asid <= 8'b0;
            rf_ppn <= {PAW-12{1'b0}};
            rf_r <= 1'b0;
            rf_w <= 1'b0;
            rf_x <= 1'b0;
            rf_u <= 1'b0;
            rf_v <= 1'b0;
            bus_fault <= 1'b0;
        end else if (en) begin
            rf_valid <= 1'b0; // Default pulse
            bus_fault <= 1'b0;

            case (st)
                STATE_IDLE: begin
                    if (miss_req) begin
                        mem_req <= 1'b1;
                        mem_addr <= pte_addr;
                        st <= STATE_READ;
                    end
                end

                STATE_READ: begin
                    if (mem_rdy) begin
                        mem_req <= 1'b0;
                        if (mem_err) begin
                            bus_fault <= 1'b1;
                            st <= STATE_IDLE;
                        end else begin
                            // Decode 32-bit PTE:
                            // PTE[31:12] = PPN
                            // PTE[11]    = Valid (V)
                            // PTE[10]    = Read (R)
                            // PTE[9]     = Write (W)
                            // PTE[8]     = Execute (X)
                            // PTE[7]     = User (U)
                            rf_vpn   <= miss_vpn;
                            rf_asid  <= miss_asid;
                            rf_ppn   <= mem_rdata[31:12];
                            rf_v     <= mem_rdata[11];
                            rf_r     <= mem_rdata[10];
                            rf_w     <= mem_rdata[9];
                            rf_x     <= mem_rdata[8];
                            rf_u     <= mem_rdata[7];
                            rf_valid <= 1'b1;
                            st       <= STATE_OUT;
                        end
                    end
                end

                STATE_OUT: begin
                    st <= STATE_IDLE;
                end

                default: begin
                    st <= STATE_IDLE;
                end
            endcase
        end
    end

endmodule
