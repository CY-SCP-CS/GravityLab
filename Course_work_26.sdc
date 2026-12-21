create_clock -period 83.333 -name clk [get_ports clk]
derive_clock_uncertainty
# Asynchronous sources terminate in two-stage synchronizers. Reset asserts
# asynchronously and is released synchronously by reset_sync.
set_false_path -from [get_ports {sw[*] col_n[*] rst_n scl sda wifi_rx enc_*}]
set_false_path -to [get_ports {led_n[*]}]
# Registered serial pins: adjacent edges separated by >=83 ns (I2C >=2.5 us).
# Budget 20 ns register-to-pin for board outputs, keeping >60 ns between edges.
set_max_delay 20.0 -from [get_clocks clk] -to [get_ports {lcd_* seg_* row_n[*] scl sda wifi_tx dac_* beep}]
set_min_delay 0.0 -from [get_clocks clk] -to [get_ports {lcd_* seg_* row_n[*] scl sda wifi_tx dac_* beep}]
