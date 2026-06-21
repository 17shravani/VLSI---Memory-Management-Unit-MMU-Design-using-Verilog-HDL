// File: rtl/perm_check.v
// Description: Combinational Permission Check Module for MMU Access Types

`timescale 1ns/1ps

module perm_check (
    input wire priv,              // 0: User mode, 1: Supervisor mode
    input wire acc_load,          // Access is a load (read data)
    input wire acc_store,         // Access is a store (write data)
    input wire acc_ifetch,        // Access is an instruction fetch

    // Page Table Entry (PTE) Permission bits
    input wire pV,                // Valid bit
    input wire pR,                // Read permission
    input wire pW,                // Write permission
    input wire pX,                // Execute permission
    input wire pU,                // User-mode accessible page

    // Decision Outputs
    output wire allow,            // Access is allowed
    output wire pfault,           // Page/Permission fault (invalid page or R/W violation)
    output wire xfault            // Instruction Execution fault
);

    // User mode access check: User can only access pages with pU = 1.
    // Supervisor mode can access supervisor pages (pU = 0) and user pages (pU = 1).
    wire user_ok = (~priv) ? (pU == 1'b1) : 1'b1;

    // Access specific checks
    wire r_ok = acc_load   ? (pR & user_ok) : 1'b1;
    wire w_ok = acc_store  ? (pW & user_ok) : 1'b1;
    wire x_ok = acc_ifetch ? (pX & user_ok) : 1'b1;

    // Translation is allowed if the page is valid, user privileges are satisfied,
    // and requested access permissions are met.
    assign allow = pV & r_ok & w_ok & x_ok;

    // Page Fault condition:
    // 1. Page is invalid (pV == 0)
    // 2. Privilege violation (User mode accessing Supervisor page)
    // 3. Read violation (Load on non-readable page)
    // 4. Write violation (Store on non-writable page)
    assign pfault = ~pV | (pV & (~user_ok | (acc_load & ~pR) | (acc_store & ~pW)));

    // Instruction Execution Fault:
    // Attempting to fetch instructions from a non-executable page or a page violating user privileges
    assign xfault = pV & (acc_ifetch & (~pX | ~user_ok));

endmodule
