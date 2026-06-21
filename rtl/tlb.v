// File: rtl/tlb.v
// Description: 4-way Set-Associative Translation Lookaside Buffer (TLB) with Tree-PLRU Eviction

`timescale 1ns/1ps

module tlb #(
    parameter VAW = 32,
    parameter PAW = 32,
    parameter ASIDW = 8,
    parameter SETS = 16,
    parameter WAYS = 4
)(
    input wire clk,
    input wire rst_n,
    input wire en, // Clock-enable for low-power gating

    // Lookup Port
    input wire [VAW-13:0] vpn,       // VA[31:12]
    input wire [ASIDW-1:0] asid,     // Current Address Space ID
    output reg hit,
    output reg [PAW-13:0] ppn,       // PA[31:12]
    output reg perm_r,
    output reg perm_w,
    output reg perm_x,
    output reg perm_u,
    output reg valid,                // Entry valid from PTE

    // Refill/Evict Port
    input wire refill,
    input wire [VAW-13:0] rf_vpn,
    input wire [ASIDW-1:0] rf_asid,
    input wire [PAW-13:0] rf_ppn,
    input wire rf_r,
    input wire rf_w,
    input wire rf_x,
    input wire rf_u,
    input wire rf_v
);

    localparam IDXW = $clog2(SETS);
    wire [IDXW-1:0] idx = vpn[IDXW-1:0];
    wire [IDXW-1:0] rf_idx = rf_vpn[IDXW-1:0];

    // TLB Storage Arrays
    reg [VAW-13:0] tag [0:SETS-1][0:WAYS-1];
    reg [ASIDW-1:0] tag_asid [0:SETS-1][0:WAYS-1];
    reg vbit [0:SETS-1][0:WAYS-1];
    reg [PAW-13:0] data_ppn [0:SETS-1][0:WAYS-1];
    reg pR [0:SETS-1][0:WAYS-1];
    reg pW [0:SETS-1][0:WAYS-1];
    reg pX [0:SETS-1][0:WAYS-1];
    reg pU [0:SETS-1][0:WAYS-1];

    // Tree-PLRU state representation: 3 bits per set for 4 ways.
    // plru[idx][2]: 0 = prefer ways 2,3 (right); 1 = prefer ways 0,1 (left)
    // plru[idx][1]: 0 = prefer way 1; 1 = prefer way 0 (for left subtree)
    // plru[idx][0]: 0 = prefer way 3; 1 = prefer way 2 (for right subtree)
    reg [2:0] plru [0:SETS-1];

    // Lookup logic: Combinational search across ways
    integer w;
    always @(*) begin
        hit = 1'b0;
        ppn = {PAW-12{1'b0}};
        perm_r = 1'b0;
        perm_w = 1'b0;
        perm_x = 1'b0;
        perm_u = 1'b0;
        valid = 1'b0;
        for (w = 0; w < WAYS; w = w + 1) begin
            if (vbit[idx][w] && (tag[idx][w] == vpn) && (tag_asid[idx][w] == asid)) begin
                hit = 1'b1;
                ppn = data_ppn[idx][w];
                perm_r = pR[idx][w];
                perm_w = pW[idx][w];
                perm_x = pX[idx][w];
                perm_u = pU[idx][w];
                valid = vbit[idx][w];
            end
        end
    end

    // Function to calculate new PLRU state on a hit
    function [2:0] plru_on_hit(input [2:0] current_state, input integer way_hit);
        begin
            plru_on_hit = current_state;
            if (way_hit < 2) begin
                plru_on_hit[2] = 1'b1; // MRU in left subtree, point next victim selection to right
                plru_on_hit[1] = (way_hit == 0) ? 1'b1 : 1'b0; // If way 0 hit, point to 1; if way 1 hit, point to 0
            end else begin
                plru_on_hit[2] = 1'b0; // MRU in right subtree, point next victim selection to left
                plru_on_hit[0] = (way_hit == 2) ? 1'b1 : 1'b0; // If way 2 hit, point to 3; if way 3 hit, point to 2
            end
        end
    endfunction

    // Function to pick the victim way index based on PLRU state
    function integer plru_pick(input [2:0] current_state);
        begin
            if (current_state[2]) begin
                // Select from right subtree (ways 2 and 3)
                plru_pick = current_state[0] ? 3 : 2;
            end else begin
                // Select from left subtree (ways 0 and 1)
                plru_pick = current_state[1] ? 1 : 0;
            end
        end
    endfunction

    // Sequential update of TLB storage and PLRU tracking
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            integer i, j;
            for (i = 0; i < SETS; i = i + 1) begin
                plru[i] <= 3'b000;
                for (j = 0; j < WAYS; j = j + 1) begin
                    vbit[i][j] <= 1'b0;
                    tag[i][j] <= {VAW-12{1'b0}};
                    tag_asid[i][j] <= {ASIDW{1'b0}};
                    data_ppn[i][j] <= {PAW-12{1'b0}};
                    pR[i][j] <= 1'b0;
                    pW[i][j] <= 1'b0;
                    pX[i][j] <= 1'b0;
                    pU[i][j] <= 1'b0;
                end
            end
        end else if (en) begin
            // Update PLRU state on a lookup hit
            if (hit) begin
                for (w = 0; w < WAYS; w = w + 1) begin
                    if (vbit[idx][w] && (tag[idx][w] == vpn) && (tag_asid[idx][w] == asid)) begin
                        plru[idx] <= plru_on_hit(plru[idx], w);
                    end
                end
            end

            // Refill on a miss
            if (refill) begin
                integer victim;
                victim = plru_pick(plru[rf_idx]);

                tag[rf_idx][victim] <= rf_vpn;
                tag_asid[rf_idx][victim] <= rf_asid;
                data_ppn[rf_idx][victim] <= rf_ppn;
                pR[rf_idx][victim] <= rf_r;
                pW[rf_idx][victim] <= rf_w;
                pX[rf_idx][victim] <= rf_x;
                pU[rf_idx][victim] <= rf_u;
                vbit[rf_idx][victim] <= rf_v;

                // Update PLRU state to mark the refilled way as MRU
                plru[rf_idx] <= plru_on_hit(plru[rf_idx], victim);
            end
        end
    end

endmodule
