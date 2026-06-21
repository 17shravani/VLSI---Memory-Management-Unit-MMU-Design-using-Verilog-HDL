// File: tb/mem_bram.v
// Description: BRAM memory model holding Page Table Entries (PTEs) for verification

`timescale 1ns/1ps

module mem_bram #(
    parameter PAW = 32,
    parameter DEPTH = 4096
)(
    input wire clk,
    input wire req,
    input wire [PAW-1:0] addr,
    output reg rdy,
    output reg [31:0] rdata,
    output reg err
);

    reg [31:0] mem [0:DEPTH-1];

    // Initialize memory with zeros
    integer i;
    initial begin
        for (i = 0; i < DEPTH; i = i + 1) begin
            mem[i] = 32'h00000000;
        end
    end

    // Memory access process (1-cycle read latency)
    always @(posedge clk) begin
        rdy <= 1'b0;
        err <= 1'b0;
        rdata <= 32'h00000000;

        if (req) begin
            // Address is byte-addressed. Each word is 4 bytes.
            // Map lower address bits (13 down to 2) to our depth range.
            // VPN index maps to addr[13:2].
            // To simulate a bus fault, we reserve the last entry (index DEPTH-1) as an error address.
            if (addr[13:2] == (DEPTH - 1)) begin
                rdata <= 32'h00000000;
                err   <= 1'b1; // Trigger bus error
                rdy   <= 1'b1;
            end else begin
                rdata <= mem[addr[13:2]];
                err   <= 1'b0;
                rdy   <= 1'b1;
            end
        end
    end

endmodule
