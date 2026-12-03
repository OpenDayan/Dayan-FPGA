# The core and MAT clocks share an MMCM and exchange data on related edges.
set mat4x_clock_buffers [get_pins {soc_i/clk_wiz_0/inst/clkout1_buf/O soc_i/clk_wiz_0/inst/clkout2_buf/O}]
set_property CLOCK_DELAY_GROUP mat4x_clocks [get_nets -of_objects $mat4x_clock_buffers]
