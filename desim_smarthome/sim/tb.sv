// DESim Testbench Wrapper untuk Smart Home Multi-Zone Security Controller
// Menyesuaikan template resmi FPGAcademy DESim ($sim_fpga VPI)
`timescale 1ns / 1ns
`default_nettype none

module tb();

    reg         CLOCK_50 = 0;       // DE-series 50 MHz clock
    reg  [3:0]  KEY = 4'b1111;      // DE-series pushbutton keys (active-low)
    reg  [9:0]  SW = 10'd0;         // DE-series SW switches
    wire [47:0] HEX;                // HEX displays (6 x 8-bit ports)
    wire [9:0]  LEDR;               // DE-series LEDs

    // Sinyal tambahan wajib sesuai signature $sim_fpga DESim
    reg         key_action = 0;
    reg  [7:0]  scan_code = 0;
    wire [2:0]  ps2_lock_control;
    wire [7:0]  VGA_X;
    wire [6:0]  VGA_Y;
    wire [23:0] VGA_COLOR;
    wire        plot;
    wire [31:0] GPIO;

    initial $sim_fpga(CLOCK_50, SW, KEY, LEDR, HEX, key_action, scan_code,
                      ps2_lock_control, VGA_X, VGA_Y, VGA_COLOR, plot, GPIO);

    // Enam port HEX 7-segment DE1-SoC (active-low)
    wire [6:0] HEX0, HEX1, HEX2, HEX3, HEX4, HEX5;

    // Pembangkit clock 50 MHz (periode 20 ns)
    always #10
        CLOCK_50 <= ~CLOCK_50;

    // Pemetaan HEX0..HEX5 ke bus 48-bit DESim
    assign HEX[47:40] = {1'b0, HEX0};
    assign HEX[39:32] = {1'b0, HEX1};
    assign HEX[31:24] = {1'b0, HEX2};
    assign HEX[23:16] = {1'b0, HEX3};
    assign HEX[15: 8] = {1'b0, HEX4};
    assign HEX[ 7: 0] = {1'b0, HEX5};

    top_de1soc u_top (
        .CLOCK_50 (CLOCK_50),
        .KEY      (KEY),
        .SW       (SW),
        .LEDR     (LEDR),
        .HEX0     (HEX0),
        .HEX1     (HEX1),
        .HEX2     (HEX2),
        .HEX3     (HEX3),
        .HEX4     (HEX4),
        .HEX5     (HEX5)
    );

endmodule

`default_nettype wire
