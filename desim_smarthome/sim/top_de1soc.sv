module top_de1soc (
    input  logic       CLOCK_50,
    input  logic [3:0] KEY,
    input  logic [9:0] SW,
    output logic [9:0] LEDR,
    output logic [6:0] HEX0,
    output logic [6:0] HEX1,
    output logic [6:0] HEX2,
    output logic [6:0] HEX3,
    output logic [6:0] HEX4,
    output logic [6:0] HEX5
);
    // Auto Power-On Reset singkat (15 siklus clock) agar DESim langsung masuk
    // S_DISARMED tanpa register X, sambil tetap mendukung reset manual KEY[0].
    logic [3:0]  por_cnt = 4'd0;
    logic        eff_rst_n;

    always_ff @(posedge CLOCK_50) begin
        if (por_cnt != 4'd15)
            por_cnt <= por_cnt + 4'd1;
    end
    assign eff_rst_n = KEY[0] & (por_cnt == 4'd15);

    logic [25:0] div_cnt;
    logic        tick_1hz;
    logic [22:0] blink_cnt;
    logic        blink_bit;

    // Skala DESim ~0.0001 sim s/real s (5000 siklus CLOCK_50 per detik nyata):
    // div_cnt = 4999 menghasilkan ~1 tick/detik; blink_cnt = 624 berkedip ~4 Hz.
    always_ff @(posedge CLOCK_50 or negedge eff_rst_n) begin
        if (!eff_rst_n) begin
            div_cnt   <= 26'd0;
            tick_1hz  <= 1'b0;
            blink_cnt <= 23'd0;
            blink_bit <= 1'b0;
        end else begin
            if (div_cnt == 26'd4999) begin
                div_cnt  <= 26'd0;
                tick_1hz <= 1'b1;
            end else begin
                div_cnt  <= div_cnt + 26'd1;
                tick_1hz <= 1'b0;
            end

            if (blink_cnt == 23'd624) begin
                blink_cnt <= 23'd0;
                blink_bit <= ~blink_bit;
            end else begin
                blink_cnt <= blink_cnt + 23'd1;
            end
        end
    end

    logic [2:0] key_sync1, key_sync2;
    always_ff @(posedge CLOCK_50 or negedge eff_rst_n) begin
        if (!eff_rst_n) begin
            key_sync1 <= 3'b000;
            key_sync2 <= 3'b000;
        end else begin
            key_sync1 <= ~KEY[3:1];
            key_sync2 <= key_sync1;
        end
    end

    logic       siren_w, warn_w, lock_w, err_w;
    logic [3:0] timer_w, breach_w;
    logic [1:0] retry_w;
    logic [2:0] state_w;

    smarthome_core #(
        .VALID_PIN   (4'b1010),
        .EXIT_TICKS  (4'd9),
        .ENTRY_TICKS (4'd9),
        .PRE_TICKS   (4'd4)
    ) u_smarthome_core (
        .clk        (CLOCK_50),
        .rst_n      (eff_rst_n),
        .tick_en    (tick_1hz),
        .pin_in     (SW[3:0]),
        .arm_mode   (SW[8]),
        .arm_btn    (key_sync2[0]),
        .disarm_btn (key_sync2[1]),
        .panic_btn  (SW[9] | key_sync2[2]),
        .zone_sens  (SW[7:4]),
        .siren_en   (siren_w),
        .warn_led   (warn_w),
        .door_lock  (lock_w),
        .err_flag   (err_w),
        .timer_val  (timer_w),
        .breach_log (breach_w),
        .retry_left (retry_w),
        .fsm_state  (state_w)
    );

    always_comb begin
        if (siren_w) begin
            LEDR = blink_bit ? 10'b11111_00000 : 10'b00000_11111;
        end else begin
            LEDR[3:0] = breach_w;
            LEDR[4]   = lock_w;
            LEDR[5]   = warn_w;
            LEDR[6]   = err_w;
            LEDR[9:7] = state_w;
        end
    end

    function automatic logic [6:0] hex_to_7seg(input logic [3:0] h);
        case (h)
            4'h0: hex_to_7seg = 7'b100_0000;
            4'h1: hex_to_7seg = 7'b111_1001;
            4'h2: hex_to_7seg = 7'b010_0100;
            4'h3: hex_to_7seg = 7'b011_0000;
            4'h4: hex_to_7seg = 7'b001_1001;
            4'h5: hex_to_7seg = 7'b001_0010;
            4'h6: hex_to_7seg = 7'b000_0010;
            4'h7: hex_to_7seg = 7'b111_1000;
            4'h8: hex_to_7seg = 7'b000_0000;
            4'h9: hex_to_7seg = 7'b001_0000;
            4'hA: hex_to_7seg = 7'b000_1000;
            4'hB: hex_to_7seg = 7'b000_0011;
            4'hC: hex_to_7seg = 7'b100_0110;
            4'hD: hex_to_7seg = 7'b010_0001;
            4'hE: hex_to_7seg = 7'b000_0110;
            4'hF: hex_to_7seg = 7'b000_1110;
            default: hex_to_7seg = 7'b111_1111;
        endcase
    endfunction

    localparam logic [6:0] SEG_H    = 7'b000_1001;
    localparam logic [6:0] SEG_L    = 7'b100_0111;
    localparam logic [6:0] SEG_N    = 7'b010_1011;
    localparam logic [6:0] SEG_P    = 7'b000_1100;
    localparam logic [6:0] SEG_R    = 7'b010_1111;
    localparam logic [6:0] SEG_T    = 7'b000_0111;
    localparam logic [6:0] SEG_U    = 7'b100_0001;
    localparam logic [6:0] SEG_DASH = 7'b011_1111;

    always_comb begin
        case (state_w)
            3'd0: begin HEX5 = hex_to_7seg(4'h0); HEX4 = hex_to_7seg(4'hF); HEX3 = hex_to_7seg(4'hF); end
            3'd1: begin HEX5 = hex_to_7seg(4'hE); HEX4 = SEG_DASH;          HEX3 = hex_to_7seg(4'hD); end
            3'd2: begin HEX5 = SEG_H;             HEX4 = hex_to_7seg(4'h0); HEX3 = SEG_N;             end
            3'd3: begin HEX5 = hex_to_7seg(4'hA); HEX4 = SEG_U;             HEX3 = hex_to_7seg(4'hA); end
            3'd4: begin HEX5 = hex_to_7seg(4'hE); HEX4 = SEG_N;             HEX3 = SEG_T;             end
            3'd5: begin HEX5 = SEG_P;             HEX4 = SEG_R;             HEX3 = hex_to_7seg(4'hE); end
            3'd6: begin HEX5 = hex_to_7seg(4'hA); HEX4 = SEG_L;             HEX3 = SEG_R;             end
            3'd7: begin HEX5 = SEG_L;             HEX4 = hex_to_7seg(4'h0); HEX3 = hex_to_7seg(4'hC); end
            default: begin HEX5 = 7'b111_1111; HEX4 = 7'b111_1111; HEX3 = 7'b111_1111; end
        endcase
    end

    assign HEX2 = hex_to_7seg({2'b00, retry_w});

    logic [3:0] tmr_tens, tmr_ones;
    assign tmr_tens = (timer_w >= 4'd10) ? 4'd1 : 4'd0;
    assign tmr_ones = (timer_w >= 4'd10) ? (timer_w - 4'd10) : timer_w;

    assign HEX1 = siren_w ? hex_to_7seg(4'hB)     : hex_to_7seg(tmr_tens);
    assign HEX0 = siren_w ? hex_to_7seg(breach_w) : hex_to_7seg(tmr_ones);
endmodule