# Source in an open Urbana RTL project (xc7s50csga324-1).
set ip_dir [file join [file dirname [file normalize [info script]]] ip]
if {![llength [get_ips -quiet mig_7series_0]]} {
    read_ip [file join $ip_dir mig_7series_0.xci]
}
foreach {core instance} {clk_wiz clk_wiz_0 axi_clock_converter axi_clock_converter_0} {
    if {![llength [get_ips -quiet $instance]]} {
        create_ip -vendor xilinx.com -library ip -name $core -module_name $instance
    }
}
set_property -dict [list CONFIG.PRIM_IN_FREQ {100.000} \
    CONFIG.CLKOUT1_REQUESTED_OUT_FREQ {50.000} \
    CONFIG.CLKOUT2_USED {true} CONFIG.CLKOUT2_REQUESTED_OUT_FREQ {333.333} \
    CONFIG.CLKOUT3_USED {true} CONFIG.CLKOUT3_REQUESTED_OUT_FREQ {200.000} \
    CONFIG.USE_LOCKED {true} CONFIG.USE_RESET {true} CONFIG.RESET_TYPE {ACTIVE_HIGH}] \
    [get_ips clk_wiz_0]
set_property -dict [list CONFIG.PROTOCOL {AXI4} CONFIG.ADDR_WIDTH {27} \
    CONFIG.DATA_WIDTH {64} CONFIG.ID_WIDTH {4} CONFIG.ACLK_ASYNC {1}] \
    [get_ips axi_clock_converter_0]
generate_target all [get_ips {clk_wiz_0 axi_clock_converter_0 mig_7series_0}]
