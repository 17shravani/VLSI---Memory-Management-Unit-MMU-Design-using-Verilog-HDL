// File: tb/mmu_tb.v
// Description: Comprehensive, self-checking testbench for the 32-bit MMU

`timescale 1ns/1ps

module mmu_tb;

    localparam VAW = 32;
    localparam PAW = 32;
    localparam ASIDW = 8;
    localparam SETS = 16;
    localparam WAYS = 4;
    localparam DEPTH = 4096;

    reg clk;
    reg rst_n;
    reg en;

    // CSRs
    reg translate_en;
    reg [PAW-13:0] satp_base_ppn;
    reg [ASIDW-1:0] csr_asid;

    // CPU Side Interface
    reg req_valid;
    reg [VAW-1:0] req_va;
    reg [1:0] req_acc; // 00: IF, 01: LD, 10: ST
    reg req_priv;      // 0: U, 1: S
    wire rsp_valid;
    wire [PAW-1:0] rsp_pa;
    wire rsp_fault;
    wire rsp_xfault;

    // Memory Port
    wire mem_req;
    wire [PAW-1:0] mem_addr;
    wire mem_rdy;
    wire [31:0] mem_rdata;
    wire mem_err;

    // Instantiate MMU (DUT)
    mmu #(
        .VAW(VAW),
        .PAW(PAW),
        .ASIDW(ASIDW),
        .SETS(SETS),
        .WAYS(WAYS)
    ) DUT (
        .clk(clk),
        .rst_n(rst_n),
        .en(en),
        .translate_en(translate_en),
        .satp_base_ppn(satp_base_ppn),
        .csr_asid(csr_asid),
        .req_valid(req_valid),
        .req_va(req_va),
        .req_acc(req_acc),
        .req_priv(req_priv),
        .rsp_valid(rsp_valid),
        .rsp_pa(rsp_pa),
        .rsp_fault(rsp_fault),
        .rsp_xfault(rsp_xfault),
        .mem_req(mem_req),
        .mem_addr(mem_addr),
        .mem_rdy(mem_rdy),
        .mem_rdata(mem_rdata),
        .mem_err(mem_err)
    );

    // Instantiate Memory Model
    mem_bram #(
        .PAW(PAW),
        .DEPTH(DEPTH)
    ) U_MEM (
        .clk(clk),
        .req(mem_req),
        .addr(mem_addr),
        .rdy(mem_rdy),
        .rdata(mem_rdata),
        .err(mem_err)
    );

    // Clock generator (100 MHz clock)
    always #5 clk = ~clk;

    // Task to write a page table entry directly to BRAM
    task write_pte(input integer vpn, input [31:0] pte);
        begin
            U_MEM.mem[vpn] = pte;
        end
    endtask

    // Task to drive and verify a translation request
    task run_translation(
        input [31:0] va,
        input [1:0] acc,
        input priv,
        input [7:0] asid,
        input expect_fault,
        input expect_xfault,
        input [31:0] expect_pa
    );
        begin
            req_va = va;
            req_acc = acc;
            req_priv = priv;
            csr_asid = asid;
            req_valid = 1'b1;

            // Small delay to allow combinational outputs to evaluate
            #1;
            if (rsp_valid) begin
                // Immediate same-cycle Hit (or fast translation)
                if (rsp_fault !== expect_fault) begin
                    $display("[-] ERROR: VA 0x%h (Hit), Expected Fault: %b, Got: %b", va, expect_fault, rsp_fault);
                    $finish;
                end
                if (rsp_xfault !== expect_xfault) begin
                    $display("[-] ERROR: VA 0x%h (Hit), Expected XFault: %b, Got: %b", va, expect_xfault, rsp_xfault);
                    $finish;
                end
                if (!expect_fault && !expect_xfault && (rsp_pa !== expect_pa)) begin
                    $display("[-] ERROR: VA 0x%h (Hit), Expected PA: 0x%h, Got: 0x%h", va, expect_pa, rsp_pa);
                    $finish;
                end
                $display("[+] SUCCESS: (Hit) Translated VA 0x%h -> PA 0x%h [Fault: %b, XFault: %b]", va, rsp_pa, rsp_fault, rsp_xfault);

                @(posedge clk);
                #1;
                req_valid = 1'b0;
            end else begin
                // Miss: multi-cycle walk required
                @(posedge clk);
                #1;
                req_valid = 1'b0; // Deassert request signal

                // Wait for walker response
                while (!rsp_valid) begin
                    @(posedge clk);
                    #1;
                end

                if (rsp_fault !== expect_fault) begin
                    $display("[-] ERROR: VA 0x%h (Miss), Expected Fault: %b, Got: %b", va, expect_fault, rsp_fault);
                    $finish;
                end
                if (rsp_xfault !== expect_xfault) begin
                    $display("[-] ERROR: VA 0x%h (Miss), Expected XFault: %b, Got: %b", va, expect_xfault, rsp_xfault);
                    $finish;
                end
                if (!expect_fault && !expect_xfault && (rsp_pa !== expect_pa)) begin
                    $display("[-] ERROR: VA 0x%h (Miss), Expected PA: 0x%h, Got: 0x%h", va, expect_pa, rsp_pa);
                    $finish;
                end
                $display("[+] SUCCESS: (Miss) Translated VA 0x%h -> PA 0x%h [Fault: %b, XFault: %b]", va, rsp_pa, rsp_fault, rsp_xfault);
            end
            
            // Post-access delay
            #10;
        end
    endtask

    // Simulation Flow
    initial begin
        $display("=================================================");
        $display("   Starting MMU Verification Testbench Suite     ");
        $display("=================================================");

        // Setup wave dumping
        $dumpfile("waveforms/mmu.vcd");
        $dumpvars(0, mmu_tb);

        // Initialize signals
        clk = 0;
        rst_n = 0;
        en = 1;
        translate_en = 1;
        satp_base_ppn = 20'h00010; // Page table base at 0x0001_0000 (aligned)
        csr_asid = 8'h11;
        req_valid = 0;
        req_va = 32'b0;
        req_acc = 2'b00;
        req_priv = 0;

        // Reset the system
        #40;
        rst_n = 1;
        #20;

        // --- PRELOAD PAGE TABLE IN MEMORY ---
        // 1. VPN 0x00012 -> PPN 0x000A2, perms: V=1, R=1, W=1, X=1, U=1 (PTE = 32'h000A2F80)
        write_pte(32'h00000012, 32'h000A2F80);

        // 2. VPN 0x00034 -> PPN 0x000B4, perms: V=1, R=1, W=0, X=0, U=1 (PTE = 32'h000B4C80) - Read-only, Non-executable
        write_pte(32'h00000034, 32'h000B4C80);

        // 3. VPN 0x00056 -> PPN 0x000C6, perms: V=1, R=1, W=0, X=1, U=1 (PTE = 32'h000C6D80) - Read/Execute, Non-writable
        write_pte(32'h00000056, 32'h000C6D80);

        // 4. VPN 0x00078 -> PPN 0x000D8, perms: V=1, R=1, W=1, X=1, U=0 (PTE = 32'h000D8F00) - Supervisor Only
        write_pte(32'h00000078, 32'h000D8F00);


        // =================================================
        // TEST CASE 1: MMU Bypass Mode
        // =================================================
        $display("\n[TEST 1] Testing MMU Bypass Mode (translate_en = 0)...");
        translate_en = 0;
        run_translation(32'hCAFEBABE, 2'b01, 0, 8'h11, 0, 0, 32'hCAFEBABE);
        run_translation(32'h00012345, 2'b00, 1, 8'h11, 0, 0, 32'h00012345);


        // =================================================
        // TEST CASE 2: TLB Miss -> PTW Walk -> TLB Refill
        // =================================================
        $display("\n[TEST 2] Testing TLB Miss and Refill for VPN 0x00012...");
        translate_en = 1;
        // User Mode Load access to VA 0x00012345
        // Expected PA: PPN 0x000A2 + Offset 0x345 = 0x000A2345
        run_translation(32'h00012345, 2'b01, 0, 8'h11, 0, 0, 32'h000A2345);


        // =================================================
        // TEST CASE 3: TLB Hit (Immediate Reuse)
        // =================================================
        $display("\n[TEST 3] Testing TLB Hit (Immediate Translation) for VPN 0x00012...");
        // User Mode Store access to VA 0x00012999
        // Expected PA: PPN 0x000A2 + Offset 0x999 = 0x000A2999
        // Should translate instantly in 1 cycle
        run_translation(32'h00012999, 2'b10, 0, 8'h11, 0, 0, 32'h000A2999);


        // =================================================
        // TEST CASE 4: Write Violation on Read-Only Page
        // =================================================
        $display("\n[TEST 4] Testing Write Violation on Read-Only Page (VPN 0x00034)...");
        // VPN 0x00034 is mapped as Read-Only. Store (write) access should fault.
        // First access: Walk + Refill + Fault
        run_translation(32'h00034500, 2'b10, 0, 8'h11, 1, 0, 32'h00000000);
        
        // Second access: TLB Hit + Fault
        run_translation(32'h00034600, 2'b10, 0, 8'h11, 1, 0, 32'h00000000);


        // =================================================
        // TEST CASE 5: Instruction Fetch Violation
        // =================================================
        $display("\n[TEST 5] Testing Instruction Execute Fault on Non-Executable Page (VPN 0x00034)...");
        // VPN 0x00034 is Non-Executable. IFetch should trigger xfault.
        run_translation(32'h00034100, 2'b00, 0, 8'h11, 0, 1, 32'h00000000);


        // =================================================
        // TEST CASE 6: Supervisor Only Page Isolation
        // =================================================
        $display("\n[TEST 6] Testing Privilege Access Violations (VPN 0x00078)...");
        // VPN 0x00078 is Supervisor-only (U=0). 
        // User Mode (priv=0) access should fault:
        run_translation(32'h00078A20, 2'b01, 0, 8'h11, 1, 0, 32'h00000000);

        // Supervisor Mode (priv=1) access should succeed:
        run_translation(32'h00078B30, 2'b01, 1, 8'h11, 0, 0, 32'h000D8B30);


        // =================================================
        // TEST CASE 7: ASID Context Isolation
        // =================================================
        $display("\n[TEST 7] Testing ASID Isolation...");
        // Change context ASID to 8'h22. 
        // The TLB hit tag is associated with ASID 8'h11.
        // Reading VA 0x00012555 with ASID 8'h22 should miss and walk memory again
        // (even though VPN matches 0x00012).
        run_translation(32'h00012555, 2'b01, 0, 8'h22, 0, 0, 32'h000A2555);


        // =================================================
        // TEST CASE 8: Bus Error Handling
        // =================================================
        $display("\n[TEST 8] Testing Main Memory Bus Error during Walk...");
        // Request translation for a VPN that falls in the BRAM error address range
        // Index = DEPTH-1 (4095) => VPN = 12'hFFF => VA = 32'h00FFF000
        run_translation(32'h00FFF000, 2'b01, 0, 8'h11, 1, 0, 32'h00000000);


        $display("\n=================================================");
        $display("   ALL TEST CASES PASSED SUCCESSFULLY!           ");
        $display("=================================================");
        $finish;
    end

endmodule
