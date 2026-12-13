# ============================================================
# CPU_RV32I_pipeline_rtlmem timing constraints
# Target clock: 100 MHz = 10 ns
# ============================================================

# Main system clock
create_clock -name clk -period 10.000 [get_ports clk]

# Clock quality assumptions
set_clock_uncertainty 0.250 [get_clocks clk]
set_clock_transition 0.150 [get_clocks clk]


# ============================================================
# RESET
# ============================================================
# Reset is an asynchronous/control input, not normal timed data.
# Do not analyze functional timing paths originating from reset.
set_false_path -from [get_ports reset]


# ============================================================
# MEMORY PROGRAMMING INTERFACE
# Board-level programming inputs, sampled on clk while reset is asserted.
set_input_delay -clock clk -max 1.000 [get_ports {mem_prog_we mem_prog_data_select mem_prog_addr[*] mem_prog_data[*]}]
set_input_delay -clock clk -min 0.000 [get_ports {mem_prog_we mem_prog_data_select mem_prog_addr[*] mem_prog_data[*]}]

# ============================================================
# INSTRUCTION MEMORY ADDRESS OUTPUT
# ============================================================
# imem_addr is driven primarily from the PC register.
#
# Give the core 1.0 ns after the clock edge to produce a valid
# instruction-memory address.

set_output_delay -clock clk -max 1.000 [get_ports {imem_addr[*]}]
set_output_delay -clock clk -min 0.000 [get_ports {imem_addr[*]}]


# ============================================================
# DATA MEMORY OUTPUT INTERFACE
# ============================================================

set_output_delay -clock clk -max 1.000 [get_ports {dmem_addr[*]}]
set_output_delay -clock clk -min 0.000 [get_ports {dmem_addr[*]}]

set_output_delay -clock clk -max 1.000 [get_ports {dmem_write_data[*]}]
set_output_delay -clock clk -min 0.000 [get_ports {dmem_write_data[*]}]

set_output_delay -clock clk -max 1.000 [get_ports dmem_write_en]
set_output_delay -clock clk -min 0.000 [get_ports dmem_write_en]

set_output_delay -clock clk -max 1.000 [get_ports dmem_read_en]
set_output_delay -clock clk -min 0.000 [get_ports dmem_read_en]


# ============================================================
# DEBUG OUTPUT
# ============================================================
# imem_value is a debug mirror of the IF/ID instruction register.
# It is not part of the intended CPU timing interface.

set_false_path -to [get_ports {imem_value[*]}]
