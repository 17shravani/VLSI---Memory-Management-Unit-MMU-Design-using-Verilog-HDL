# File: constraints/mmu_constraints.xdc
# Description: Xilinx Vivado physical constraints file for MMU implementation on Basys 3 FPGA Board

# ==========================================
# 1. System Clock (100 MHz)
# ==========================================
set_property PACKAGE_PIN W5 [get_ports clk]
set_property IOSTANDARD LVCMOS33 [get_ports clk]
create_clock -add -name sys_clk_pin -period 10.00 -waveform {0 5} [get_ports clk]

# ==========================================
# 2. Reset Button (Center Button)
# ==========================================
set_property PACKAGE_PIN U18 [get_ports rst_n]
set_property IOSTANDARD LVCMOS33 [get_ports rst_n]

# ==========================================
# 3. Slide Switches (Inputs)
# ==========================================
# Switch [0] to Switch [7]: Map to req_va[7:0] (for simple local address demo)
set_property PACKAGE_PIN V17 [get_ports {req_va[0]}]
set_property IOSTANDARD LVCMOS33 [get_ports {req_va[0]}]
set_property PACKAGE_PIN V16 [get_ports {req_va[1]}]
set_property IOSTANDARD LVCMOS33 [get_ports {req_va[1]}]
set_property PACKAGE_PIN W16 [get_ports {req_va[2]}]
set_property IOSTANDARD LVCMOS33 [get_ports {req_va[2]}]
set_property PACKAGE_PIN W17 [get_ports {req_va[3]}]
set_property IOSTANDARD LVCMOS33 [get_ports {req_va[3]}]
set_property PACKAGE_PIN W15 [get_ports {req_va[4]}]
set_property IOSTANDARD LVCMOS33 [get_ports {req_va[4]}]
set_property PACKAGE_PIN V15 [get_ports {req_va[5]}]
set_property IOSTANDARD LVCMOS33 [get_ports {req_va[5]}]
set_property PACKAGE_PIN W14 [get_ports {req_va[6]}]
set_property IOSTANDARD LVCMOS33 [get_ports {req_va[6]}]
set_property PACKAGE_PIN W13 [get_ports {req_va[7]}]
set_property IOSTANDARD LVCMOS33 [get_ports {req_va[7]}]

# Ground the rest of the 32-bit Virtual Address inputs for safe FPGA test
# (Vivado will optimize these to constants, or we can tie them off in a top-level wrapper)

# Switch [8] and Switch [9]: Map to req_acc[1:0] (00:IF, 01:LD, 10:ST)
set_property PACKAGE_PIN V2 [get_ports {req_acc[0]}]
set_property IOSTANDARD LVCMOS33 [get_ports {req_acc[0]}]
set_property PACKAGE_PIN T3 [get_ports {req_acc[1]}]
set_property IOSTANDARD LVCMOS33 [get_ports {req_acc[1]}]

# Switch [10]: Map to req_priv (0: User, 1: Supervisor)
set_property PACKAGE_PIN T2 [get_ports req_priv]
set_property IOSTANDARD LVCMOS33 [get_ports req_priv]

# Switch [11]: Map to translate_en (0: Bypass, 1: Enable MMU)
set_property PACKAGE_PIN R3 [get_ports translate_en]
set_property IOSTANDARD LVCMOS33 [get_ports translate_en]

# Switch [12]: Map to en (Global Clock Enable)
set_property PACKAGE_PIN W2 [get_ports en]
set_property IOSTANDARD LVCMOS33 [get_ports en]

# ==========================================
# 4. LEDs (Outputs)
# ==========================================
# LED [0] to LED [7]: Map to rsp_pa[7:0] (translated physical address output)
set_property PACKAGE_PIN U16 [get_ports {rsp_pa[0]}]
set_property IOSTANDARD LVCMOS33 [get_ports {rsp_pa[0]}]
set_property PACKAGE_PIN E19 [get_ports {rsp_pa[1]}]
set_property IOSTANDARD LVCMOS33 [get_ports {rsp_pa[1]}]
set_property PACKAGE_PIN U19 [get_ports {rsp_pa[2]}]
set_property IOSTANDARD LVCMOS33 [get_ports {rsp_pa[2]}]
set_property PACKAGE_PIN V19 [get_ports {rsp_pa[3]}]
set_property IOSTANDARD LVCMOS33 [get_ports {rsp_pa[3]}]
set_property PACKAGE_PIN W18 [get_ports {rsp_pa[4]}]
set_property IOSTANDARD LVCMOS33 [get_ports {rsp_pa[4]}]
set_property PACKAGE_PIN U15 [get_ports {rsp_pa[5]}]
set_property IOSTANDARD LVCMOS33 [get_ports {rsp_pa[5]}]
set_property PACKAGE_PIN U14 [get_ports {rsp_pa[6]}]
set_property IOSTANDARD LVCMOS33 [get_ports {rsp_pa[6]}]
set_property PACKAGE_PIN V14 [get_ports {rsp_pa[7]}]
set_property IOSTANDARD LVCMOS33 [get_ports {rsp_pa[7]}]

# LED [13]: Map to rsp_valid (Translation complete)
set_property PACKAGE_PIN N3 [get_ports rsp_valid]
set_property IOSTANDARD LVCMOS33 [get_ports rsp_valid]

# LED [14]: Map to rsp_fault (Page Fault / Permission Fault indicator)
set_property PACKAGE_PIN P1 [get_ports rsp_fault]
set_property IOSTANDARD LVCMOS33 [get_ports rsp_fault]

# LED [15]: Map to rsp_xfault (Instruction Execute Fault indicator)
set_property PACKAGE_PIN L1 [get_ports rsp_xfault]
set_property IOSTANDARD LVCMOS33 [get_ports rsp_xfault]

# ==========================================
# 5. Configurations & PPA Constraints
# ==========================================
# Voltage configuration standard for Basys 3 board
set_property CFGBVS VCCO [current_design]
set_property CONFIG_VOLTAGE 3.3 [current_design]
