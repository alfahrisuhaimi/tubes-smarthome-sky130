// ============================================================================
// Module      : smarthome_core
// Project     : Smart Home Multi-Zone Security Controller (Kelompok 8 - ACK3DAB3)
// Description : Portable, vendor-free RTL core using 8-state FSM, zone masking,
//               multi-sensor fusion, countdown timer, & breach logger.
// Target      : DESim (DE1-SoC) / Quartus Prime & LibreLane ASIC (PDK Sky130A)
// ============================================================================
module smarthome_core #(
    parameter logic [3:0] VALID_PIN   = 4'b1010, // Default PIN: 10 (4'hA)
    parameter logic [3:0] EXIT_TICKS  = 4'd9,    // Durasi keluar rumah (09..00)
    parameter logic [3:0] ENTRY_TICKS = 4'd9,    // Durasi masuk pintu (09..00)
    parameter logic [3:0] PRE_TICKS   = 4'd4     // Jendela verifikasi anti-false-alarm
)(
    input  logic       clk,          // Clock sistem utama (50 MHz)
    input  logic       rst_n,        // Active-low asynchronous reset
    input  logic       tick_en,      // Clock enable (1 Hz di DESim, 1 saat sim)
    input  logic [3:0] pin_in,       // Input kode PIN 4-bit
    input  logic       arm_mode,     // 0: HOME (PIR di-mask), 1: AWAY (4 zona aktif)
    input  logic       arm_btn,      // Tombol arm / konfirmasi (edge-detected)
    input  logic       disarm_btn,   // Tombol disarm / batal (edge-detected)
    input  logic       panic_btn,    // Tombol darurat (active-high)
    input  logic [3:0] zone_sens,    // [0]:Pintu, [1]:Jendela, [2]:PIR, [3]:Tamper
    output logic       siren_en,     // Aktuator sirine alarm penuh
    output logic       warn_led,     // Indikator countdown / pre-alarm
    output logic       door_lock,    // Aktuator pengunci pintu otomatis
    output logic       err_flag,     // Indikator PIN salah / zona masih terbuka
    output logic [3:0] timer_val,    // Sisa hitung mundur (0..9)
    output logic [3:0] breach_log,   // Bitmask zona pelanggaran yang ter-latch
    output logic [1:0] retry_left,   // Sisa kesempatan PIN (3..0)
    output logic [2:0] fsm_state     // Output status state FSM (000..111)
);

    // 1. Definisi 8 State FSM Penuh (0 Unused State)
    typedef enum logic [2:0] {
        S_DISARMED    = 3'd0,
        S_EXIT_DELAY  = 3'd1,
        S_ARMED_HOME  = 3'd2,
        S_ARMED_AWAY  = 3'd3,
        S_ENTRY_DELAY = 3'd4,
        S_PRE_ALARM   = 3'd5,
        S_FULL_SIREN  = 3'd6,
        S_TAMPER_LOCK = 3'd7
    } state_t;

    state_t state, next_state;

    // 2. Register Internal & Sinyal Bantu Datapath
    logic       arm_d, arm_p;
    logic       disarm_d, disarm_p;
    logic       mode_reg;

    logic       pin_ok;
    logic [3:0] active_mask;
    logic [3:0] eff_zone;
    logic       sens_door, sens_win, sens_pir, sens_tamper;
    logic       arm_blocked;
    logic       timer_done;

    // Rising-Edge Detector (1 tekanan tombol = tepat 1 pulsa 1 siklus clock)
    assign arm_p    = arm_btn    & ~arm_d;
    assign disarm_p = disarm_btn & ~disarm_d;

    // Zone Masking, Sensor Fusion & PIN Comparator
    assign pin_ok      = (pin_in == VALID_PIN);
    assign active_mask = (state == S_ARMED_HOME) ? 4'b1011 : 4'b1111;
    assign eff_zone    = zone_sens & active_mask;
    assign sens_door   = eff_zone[0];
    assign sens_win    = eff_zone[1];
    assign sens_pir    = eff_zone[2];
    assign sens_tamper = zone_sens[3];
    assign arm_blocked = zone_sens[3] | zone_sens[1] | zone_sens[0];
    assign timer_done  = tick_en && (timer_val == 4'd0);
    assign fsm_state   = 3'(state);

    // 3. Logika Sequential (always_ff) - Menggunakan non-blocking (<=)
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state      <= S_DISARMED;
            arm_d      <= 1'b0;
            disarm_d   <= 1'b0;
            mode_reg   <= 1'b0;
            timer_val  <= 4'd0;
            breach_log <= 4'd0;
            retry_left <= 2'd3;
            err_flag   <= 1'b0;
        end else begin
            state    <= next_state;
            arm_d    <= arm_btn;
            disarm_d <= disarm_btn;

            case (state)
                S_DISARMED: begin
                    timer_val <= 4'd0;
                    if (arm_p) begin
                        if (pin_ok && !arm_blocked) begin
                            mode_reg   <= arm_mode;
                            timer_val  <= EXIT_TICKS;
                            err_flag   <= 1'b0;
                            retry_left <= 2'd3;
                        end else if (pin_ok && arm_blocked) begin
                            err_flag <= 1'b1;
                        end else begin
                            err_flag   <= 1'b1;
                            retry_left <= (retry_left <= 2'd1) ? 2'd0 : (retry_left - 2'd1);
                        end
                    end
                end

                S_EXIT_DELAY: begin
                    if (sens_tamper) begin
                        breach_log <= breach_log | 4'b1000;
                    end else if (!panic_btn && disarm_p && pin_ok) begin
                        timer_val  <= 4'd0;
                        breach_log <= 4'd0;
                        retry_left <= 2'd3;
                        err_flag   <= 1'b0;
                    end else if (!panic_btn) begin
                        if (disarm_p && !pin_ok) begin
                            err_flag   <= 1'b1;
                            retry_left <= (retry_left <= 2'd1) ? 2'd0 : (retry_left - 2'd1);
                        end
                        if (tick_en && (timer_val > 4'd0) && !(disarm_p && !pin_ok && (retry_left <= 2'd1))) begin
                            timer_val <= timer_val - 4'd1;
                        end
                    end
                end

                S_ARMED_HOME: begin
                    if (sens_tamper) begin
                        breach_log <= breach_log | 4'b1000;
                    end else if (panic_btn || sens_win) begin
                        breach_log <= breach_log | eff_zone;
                    end else if (sens_door) begin
                        breach_log <= breach_log | 4'b0001;
                        timer_val  <= ENTRY_TICKS;
                    end else if (disarm_p) begin
                        if (pin_ok) begin
                            timer_val  <= 4'd0;
                            breach_log <= 4'd0;
                            retry_left <= 2'd3;
                            err_flag   <= 1'b0;
                        end else begin
                            err_flag   <= 1'b1;
                            retry_left <= (retry_left <= 2'd1) ? 2'd0 : (retry_left - 2'd1);
                        end
                    end
                end

                S_ARMED_AWAY: begin
                    if (sens_tamper) begin
                        breach_log <= breach_log | 4'b1000;
                    end else if (panic_btn || sens_win || (sens_door && sens_pir)) begin
                        breach_log <= breach_log | eff_zone;
                    end else if (sens_door) begin
                        breach_log <= breach_log | 4'b0001;
                        timer_val  <= ENTRY_TICKS;
                    end else if (sens_pir) begin
                        breach_log <= breach_log | 4'b0100;
                        timer_val  <= PRE_TICKS;
                    end else if (disarm_p) begin
                        if (pin_ok) begin
                            timer_val  <= 4'd0;
                            breach_log <= 4'd0;
                            retry_left <= 2'd3;
                            err_flag   <= 1'b0;
                        end else begin
                            err_flag   <= 1'b1;
                            retry_left <= (retry_left <= 2'd1) ? 2'd0 : (retry_left - 2'd1);
                        end
                    end
                end

                S_ENTRY_DELAY: begin
                    if (sens_tamper) begin
                        breach_log <= breach_log | 4'b1000;
                    end else if (panic_btn || sens_win) begin
                        breach_log <= breach_log | eff_zone;
                    end else if (disarm_p && pin_ok) begin
                        timer_val  <= 4'd0;
                        breach_log <= 4'd0;
                        retry_left <= 2'd3;
                        err_flag   <= 1'b0;
                    end else begin
                        if (disarm_p && !pin_ok) begin
                            err_flag   <= 1'b1;
                            retry_left <= (retry_left <= 2'd1) ? 2'd0 : (retry_left - 2'd1);
                        end
                        if (timer_done) begin
                            breach_log <= breach_log | eff_zone;
                        end else if (tick_en && (timer_val > 4'd0) && !(disarm_p && !pin_ok && (retry_left <= 2'd1))) begin
                            timer_val <= timer_val - 4'd1;
                        end
                    end
                end

                S_PRE_ALARM: begin
                    if (sens_tamper) begin
                        breach_log <= breach_log | 4'b1000;
                    end else if (panic_btn || sens_door || sens_win) begin
                        breach_log <= breach_log | eff_zone;
                    end else if (disarm_p && pin_ok) begin
                        timer_val  <= 4'd0;
                        breach_log <= 4'd0;
                        retry_left <= 2'd3;
                        err_flag   <= 1'b0;
                    end else begin
                        if (disarm_p && !pin_ok) begin
                            err_flag   <= 1'b1;
                            retry_left <= (retry_left <= 2'd1) ? 2'd0 : (retry_left - 2'd1);
                        end
                        if (timer_done && sens_pir) begin
                            breach_log <= breach_log | eff_zone;
                        end else if (!timer_done && tick_en && (timer_val > 4'd0) && !(disarm_p && !pin_ok && (retry_left <= 2'd1))) begin
                            timer_val <= timer_val - 4'd1;
                        end
                    end
                end

                S_FULL_SIREN: begin
                    if (sens_tamper) begin
                        breach_log <= breach_log | eff_zone | 4'b1000;
                    end else if (disarm_p && pin_ok) begin
                        timer_val  <= 4'd0;
                        breach_log <= 4'd0;
                        retry_left <= 2'd3;
                        err_flag   <= 1'b0;
                    end else begin
                        breach_log <= breach_log | eff_zone;
                        if (disarm_p && !pin_ok) begin
                            err_flag   <= 1'b1;
                            retry_left <= (retry_left <= 2'd1) ? 2'd0 : (retry_left - 2'd1);
                        end
                    end
                end

                S_TAMPER_LOCK: begin
                    err_flag   <= 1'b1;
                    breach_log <= breach_log | zone_sens;
                end

                default: begin
                    timer_val <= 4'd0;
                end
            endcase
        end
    end

    // 4. Combinational Next-State & Output Decode (always_comb) - Pakai (=)
    always_comb begin
        next_state = state;
        siren_en   = 1'b0;
        warn_led   = 1'b0;
        door_lock  = 1'b0;

        case (state)
            S_DISARMED: begin
                if (arm_p) begin
                    if (!pin_ok && (retry_left <= 2'd1)) begin
                        next_state = S_TAMPER_LOCK;
                    end else if (pin_ok && !arm_blocked) begin
                        next_state = S_EXIT_DELAY;
                    end
                end
            end

            S_EXIT_DELAY: begin
                warn_led = 1'b1;
                if (sens_tamper) begin
                    next_state = S_TAMPER_LOCK;
                end else if (panic_btn) begin
                    next_state = S_FULL_SIREN;
                end else if (disarm_p && pin_ok) begin
                    next_state = S_DISARMED;
                end else if (disarm_p && !pin_ok && (retry_left <= 2'd1)) begin
                    next_state = S_TAMPER_LOCK;
                end else if (timer_done) begin
                    next_state = state_t'(mode_reg ? S_ARMED_AWAY : S_ARMED_HOME);
                end
            end

            S_ARMED_HOME: begin
                door_lock = 1'b1;
                if (sens_tamper) begin
                    next_state = S_TAMPER_LOCK;
                end else if (panic_btn || sens_win) begin
                    next_state = S_FULL_SIREN;
                end else if (sens_door) begin
                    next_state = S_ENTRY_DELAY;
                end else if (disarm_p && pin_ok) begin
                    next_state = S_DISARMED;
                end else if (disarm_p && !pin_ok && (retry_left <= 2'd1)) begin
                    next_state = S_TAMPER_LOCK;
                end
            end

            S_ARMED_AWAY: begin
                door_lock = 1'b1;
                if (sens_tamper) begin
                    next_state = S_TAMPER_LOCK;
                end else if (panic_btn || sens_win || (sens_door && sens_pir)) begin
                    next_state = S_FULL_SIREN;
                end else if (sens_door) begin
                    next_state = S_ENTRY_DELAY;
                end else if (sens_pir) begin
                    next_state = S_PRE_ALARM;
                end else if (disarm_p && pin_ok) begin
                    next_state = S_DISARMED;
                end else if (disarm_p && !pin_ok && (retry_left <= 2'd1)) begin
                    next_state = S_TAMPER_LOCK;
                end
            end

            S_ENTRY_DELAY: begin
                door_lock = 1'b1;
                warn_led  = 1'b1;
                if (sens_tamper) begin
                    next_state = S_TAMPER_LOCK;
                end else if (panic_btn || sens_win) begin
                    next_state = S_FULL_SIREN;
                end else if (disarm_p && pin_ok) begin
                    next_state = S_DISARMED;
                end else if (disarm_p && !pin_ok && (retry_left <= 2'd1)) begin
                    next_state = S_TAMPER_LOCK;
                end else if (timer_done) begin
                    next_state = S_FULL_SIREN;
                end
            end

            S_PRE_ALARM: begin
                door_lock = 1'b1;
                warn_led  = 1'b1;
                if (sens_tamper) begin
                    next_state = S_TAMPER_LOCK;
                end else if (panic_btn || sens_door || sens_win) begin
                    next_state = S_FULL_SIREN;
                end else if (disarm_p && pin_ok) begin
                    next_state = S_DISARMED;
                end else if (disarm_p && !pin_ok && (retry_left <= 2'd1)) begin
                    next_state = S_TAMPER_LOCK;
                end else if (timer_done) begin
                    next_state = state_t'(sens_pir ? S_FULL_SIREN : S_ARMED_AWAY);
                end
            end

            S_FULL_SIREN: begin
                door_lock = 1'b1;
                siren_en  = 1'b1;
                if (sens_tamper) begin
                    next_state = S_TAMPER_LOCK;
                end else if (disarm_p && pin_ok) begin
                    next_state = S_DISARMED;
                end else if (disarm_p && !pin_ok && (retry_left <= 2'd1)) begin
                    next_state = S_TAMPER_LOCK;
                end
            end

            S_TAMPER_LOCK: begin
                door_lock  = 1'b1;
                siren_en   = 1'b1;
                next_state = S_TAMPER_LOCK;
            end

            default: begin
                next_state = S_DISARMED;
            end
        endcase
    end

endmodule
