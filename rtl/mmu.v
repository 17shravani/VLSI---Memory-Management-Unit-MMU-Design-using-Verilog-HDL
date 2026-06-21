// File: rtl/mmu.v
// Description: Top-level Memory Management Unit (MMU) integrating TLB, PTW, and Perm Checker

`timescale 1ns/1ps

module mmu #(
    parameter VAW = 32,
    parameter PAW = 32,
    parameter ASIDW = 8,
    parameter SETS = 16,
    parameter WAYS = 4
)(
    input wire clk,
    input wire rst_n,
    input wire en,                   // Global clock-enable

    // Control registers (CSR inputs)
    input wire translate_en,         // 0: Bypass translation (VA == PA), 1: Enable MMU
    input wire [PAW-13:0] satp_base_ppn, // Base PPN of the Page Table
    input wire [ASIDW-1:0] csr_asid,  // Active context ASID

    // CPU Side Interface
    input wire req_valid,
    input wire [VAW-1:0] req_va,
    input wire [1:0] req_acc,        // 2'b00: IFetch, 2'b01: Load, 2'b10: Store
    input wire req_priv,             // 0: User mode, 1: Supervisor mode
    output reg rsp_valid,
    output reg [PAW-1:0] rsp_pa,
    output reg rsp_fault,            // Page Fault / Permission Fault
    output reg rsp_xfault,           // Instruction Execution Fault

    // Main Memory Interface (for Page-Table Walker)
    output wire mem_req,
    output wire [PAW-1:0] mem_addr,
    input wire mem_rdy,
    input wire [31:0] mem_rdata,
    input wire mem_err
);

    // State definitions
    localparam STATE_IDLE   = 2'b00;
    localparam STATE_HIT    = 2'b01;
    localparam STATE_MISS   = 2'b10;
    localparam STATE_WAITRF = 2'b11;

    reg [1:0] st, nst;

    // Registers to latch CPU request on a TLB miss
    reg [VAW-1:0] vaddr_reg;
    reg [1:0] acc_reg;
    reg priv_reg;

    // TLB Signals
    wire [VAW-13:0] lookup_vpn;
    wire tlb_hit;
    wire [PAW-13:0] tlb_ppn;
    wire tlb_r, tlb_w, tlb_x, tlb_u, tlb_v;

    // PTW Signals
    reg miss_req;
    wire ptw_rf_valid;
    wire [VAW-13:0] ptw_rf_vpn;
    wire [ASIDW-1:0] ptw_rf_asid;
    wire [PAW-13:0] ptw_rf_ppn;
    wire ptw_rf_r, ptw_rf_w, ptw_rf_x, ptw_rf_u, ptw_rf_v;
    wire ptw_bus_fault;

    // Permission Checker Signals
    wire lookup_priv;
    wire lookup_acc_load;
    wire lookup_acc_store;
    wire lookup_acc_ifetch;
    wire allow, pf, xf;

    // Multiplex lookup signals based on state:
    // S_IDLE uses direct CPU inputs for fast single-cycle hit translation.
    // Other states use the latched registers to hold values stable during PTW search.
    assign lookup_vpn = (st == STATE_IDLE) ? req_va[VAW-1:12] : vaddr_reg[VAW-1:12];

    assign lookup_priv = (st == STATE_IDLE) ? req_priv : priv_reg;
    wire [1:0] active_acc = (st == STATE_IDLE) ? req_acc : acc_reg;

    assign lookup_acc_ifetch = (active_acc == 2'b00);
    assign lookup_acc_load   = (active_acc == 2'b01);
    assign lookup_acc_store  = (active_acc == 2'b10);

    // Instantiate TLB
    tlb #(
        .VAW(VAW),
        .PAW(PAW),
        .ASIDW(ASIDW),
        .SETS(SETS),
        .WAYS(WAYS)
    ) U_TLB (
        .clk(clk),
        .rst_n(rst_n),
        .en(en),
        .vpn(lookup_vpn),
        .asid(csr_asid),
        .hit(tlb_hit),
        .ppn(tlb_ppn),
        .perm_r(tlb_r),
        .perm_w(tlb_w),
        .perm_x(tlb_x),
        .perm_u(tlb_u),
        .valid(tlb_v),
        .refill(ptw_rf_valid),
        .rf_vpn(ptw_rf_vpn),
        .rf_asid(ptw_rf_asid),
        .rf_ppn(ptw_rf_ppn),
        .rf_r(ptw_rf_r),
        .rf_w(ptw_rf_w),
        .rf_x(ptw_rf_x),
        .rf_u(ptw_rf_u),
        .rf_v(ptw_rf_v)
    );

    // Instantiate Page-Table Walker
    ptw #(
        .VAW(VAW),
        .PAW(PAW)
    ) U_PTW (
        .clk(clk),
        .rst_n(rst_n),
        .en(en),
        .miss_req(miss_req),
        .miss_vpn(vaddr_reg[VAW-1:12]),
        .miss_asid(csr_asid),
        .satp_base_ppn(satp_base_ppn),
        .mem_req(mem_req),
        .mem_addr(mem_addr),
        .mem_rdy(mem_rdy),
        .mem_rdata(mem_rdata),
        .mem_err(mem_err),
        .rf_valid(ptw_rf_valid),
        .rf_vpn(ptw_rf_vpn),
        .rf_asid(ptw_rf_asid),
        .rf_ppn(ptw_rf_ppn),
        .rf_r(ptw_rf_r),
        .rf_w(ptw_rf_w),
        .rf_x(ptw_rf_x),
        .rf_u(ptw_rf_u),
        .rf_v(ptw_rf_v),
        .bus_fault(ptw_bus_fault)
    );

    // Instantiate Permission Checker
    perm_check U_PERM (
        .priv(lookup_priv),
        .acc_load(lookup_acc_load),
        .acc_store(lookup_acc_store),
        .acc_ifetch(lookup_acc_ifetch),
        .pV(tlb_v),
        .pR(tlb_r),
        .pW(tlb_w),
        .pX(tlb_x),
        .pU(tlb_u),
        .allow(allow),
        .pfault(pf),
        .xfault(xf)
    );

    // FSM Control and Output generation
    always @(*) begin
        nst = st;
        rsp_valid = 1'b0;
        rsp_pa = {PAW{1'b0}};
        rsp_fault = 1'b0;
        rsp_xfault = 1'b0;
        miss_req = 1'b0;

        if (!translate_en) begin
            // Bypass mode: virtual address maps directly to physical address
            if (req_valid) begin
                rsp_valid = 1'b1;
                rsp_pa = req_va;
                rsp_fault = 1'b0;
                rsp_xfault = 1'b0;
            end
        end else begin
            case (st)
                STATE_IDLE: begin
                    if (req_valid) begin
                        if (tlb_hit) begin
                            rsp_valid = 1'b1;
                            if (allow) begin
                                rsp_pa = {tlb_ppn, req_va[11:0]};
                            end else begin
                                rsp_fault = pf;
                                rsp_xfault = xf;
                            end
                            nst = STATE_IDLE;
                        end else begin
                            nst = STATE_MISS;
                        end
                    end
                end

                STATE_MISS: begin
                    miss_req = 1'b1;
                    nst = STATE_WAITRF;
                end

                STATE_WAITRF: begin
                    if (ptw_bus_fault) begin
                        rsp_valid = 1'b1;
                        rsp_fault = 1'b1; // Page fault driven on bus error
                        nst = STATE_IDLE;
                    end else if (ptw_rf_valid) begin
                        nst = STATE_HIT;
                    end
                end

                STATE_HIT: begin
                    rsp_valid = 1'b1;
                    if (allow) begin
                        rsp_pa = {tlb_ppn, vaddr_reg[11:0]};
                    end else begin
                        rsp_fault = pf;
                        rsp_xfault = xf;
                    end
                    nst = STATE_IDLE;
                end

                default: begin
                    nst = STATE_IDLE;
                end
            endcase
        end
    end

    // Sequential State Update and Latch Logic
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            st <= STATE_IDLE;
            vaddr_reg <= {VAW{1'b0}};
            acc_reg <= 2'b00;
            priv_reg <= 1'b0;
        end else if (en) begin
            st <= nst;
            // Latch request parameters on transition from IDLE to MISS
            if (st == STATE_IDLE && req_valid && !tlb_hit && translate_en) begin
                vaddr_reg <= req_va;
                acc_reg <= req_acc;
                priv_reg <= req_priv;
            end
        end
    end

endmodule
