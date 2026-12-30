// ============================================================================
// Testbench   : tb_smarthome_core
// Project     : Smart Home Multi-Zone Security Controller (Kelompok 8 - ACK3DAB3)
// Description : Self-checking testbench matching tb/golden_model.py
//               Covers 100% of all 8 FSM states + VCD waveform dump
// ============================================================================
`timescale 1ns/1ps

module tb_smarthome_core;

    localparam logic [3:0] VALID_PIN   = 4'b1010;
    localparam logic [3:0] EXIT_TICKS  = 4'd2;
    localparam logic [3:0] ENTRY_TICKS = 4'd2;
    localparam logic [3:0] PRE_TICKS   = 4'd2;

    logic       clk;
    logic       rst_n;
    logic       tick_en;
    logic [3:0] pin_in;
    logic       arm_mode;
    logic       arm_btn;
    logic       disarm_btn;
    logic       panic_btn;
    logic [3:0] zone_sens;

    logic       siren_en;
    logic       warn_led;
    logic       door_lock;
    logic       err_flag;
    logic [3:0] timer_val;
    logic [3:0] breach_log;
    logic [1:0] retry_left;
    logic [2:0] fsm_state;

    int pass_cnt = 0;
    int fail_cnt = 0;
    logic [7:0] state_visited = 8'b0000_0000;

    smarthome_core #(
        .VALID_PIN   (VALID_PIN),
        .EXIT_TICKS  (EXIT_TICKS),
        .ENTRY_TICKS (ENTRY_TICKS),
        .PRE_TICKS   (PRE_TICKS)
    ) u_dut (
        .clk        (clk),
        .rst_n      (rst_n),
        .tick_en    (tick_en),
        .pin_in     (pin_in),
        .arm_mode   (arm_mode),
        .arm_btn    (arm_btn),
        .disarm_btn (disarm_btn),
        .panic_btn  (panic_btn),
        .zone_sens  (zone_sens),
        .siren_en   (siren_en),
        .warn_led   (warn_led),
        .door_lock  (door_lock),
        .err_flag   (err_flag),
        .timer_val  (timer_val),
        .breach_log (breach_log),
        .retry_left (retry_left),
        .fsm_state  (fsm_state)
    );

    // Clock 50 MHz (Period = 20 ns)
    initial clk = 1'b0;
    always #10 clk = ~clk;

    // Rekam seluruh state yang pernah dilewati untuk state coverage 8/8
    always @(fsm_state) begin
        state_visited[fsm_state] = 1'b1;
    end

    task automatic pulse_arm();
        begin
            @(negedge clk);
            arm_btn = 1'b1;
            @(negedge clk);
            arm_btn = 1'b0;
        end
    endtask

    task automatic pulse_disarm();
        begin
            @(negedge clk);
            disarm_btn = 1'b1;
            @(negedge clk);
            disarm_btn = 1'b0;
        end
    endtask

    task automatic check_cond(input string name, input logic cond);
        begin
            if (cond) begin
                $display("[PASS] %s", name);
                pass_cnt++;
            end else begin
                $display("[FAIL] %s | st=%0d siren=%0b warn=%0b lock=%0b err=%0b tmr=%0d log=%4b retry=%0d",
                         name, fsm_state, siren_en, warn_led, door_lock, err_flag, timer_val, breach_log, retry_left);
                fail_cnt++;
            end
        end
    endtask

    initial begin
        $dumpfile("tb/smarthome_tb.vcd");
        $dumpvars(0, tb_smarthome_core);

        rst_n      = 1'b0;
        tick_en    = 1'b1;
        pin_in     = 4'd0;
        arm_mode   = 1'b0;
        arm_btn    = 1'b0;
        disarm_btn = 1'b0;
        panic_btn  = 1'b0;
        zone_sens  = 4'b0000;

        repeat (2) @(posedge clk);
        @(negedge clk);
        rst_n = 1'b1;
        @(posedge clk); #1;
        check_cond("VEC 0: Reset -> S_DISARMED (0) & retry=3", (fsm_state == 3'd0) && (retry_left == 2'd3));

        // VEC 1: Gagal arm saat pintu masih terbuka
        pin_in    = VALID_PIN;
        zone_sens = 4'b0001;
        pulse_arm(); #1;
        check_cond("VEC 1: Pintu terbuka -> Arm ditolak (err=1)", (fsm_state == 3'd0) && (err_flag == 1'b1));

        // VEC 2: Arm mode HOME -> masuk EXIT_DELAY lalu ARMED_HOME
        zone_sens = 4'b0000;
        arm_mode  = 1'b0;
        pulse_arm(); #1;
        check_cond("VEC 2a: Arm valid -> S_EXIT_DELAY (1) & warn=1", (fsm_state == 3'd1) && (warn_led == 1'b1));

        repeat (3) @(posedge clk); #1;
        check_cond("VEC 2b: Exit selesai -> S_ARMED_HOME (2) & lock=1", (fsm_state == 3'd2) && (door_lock == 1'b1));

        // VEC 3: Mode HOME mengabaikan sensor PIR (zone_sens[2]=1)
        @(negedge clk); zone_sens = 4'b0100;
        @(posedge clk); #1;
        check_cond("VEC 3: ARMED_HOME mengabaikan PIR (tetap state 2)", (fsm_state == 3'd2) && (siren_en == 1'b0));

        // VEC 4: Disarm lalu Arm mode AWAY
        @(negedge clk); zone_sens = 4'b0000;
        pulse_disarm(); #1;
        arm_mode = 1'b1;
        pulse_arm(); #1;
        repeat (3) @(posedge clk); #1;
        check_cond("VEC 4: Masuk ke S_ARMED_AWAY (3)", (fsm_state == 3'd3) && (door_lock == 1'b1));

        // VEC 5: Anti-False-Alarm -> PIR sesaat ke PRE_ALARM (5) lalu pulih ke ARMED_AWAY (3)
        @(negedge clk); zone_sens = 4'b0100;
        @(posedge clk); #1;
        check_cond("VEC 5a: PIR tunggal -> S_PRE_ALARM (5)", (fsm_state == 3'd5) && (warn_led == 1'b1));

        @(negedge clk); zone_sens = 4'b0000; // Gerakan berhenti
        repeat (3) @(posedge clk); #1;
        check_cond("VEC 5b: PIR hilang -> pulih ke S_ARMED_AWAY (3)", (fsm_state == 3'd3) && (siren_en == 1'b0));

        // VEC 6: Pintu dibuka -> ENTRY_DELAY (4) -> salah PIN 1x -> timeout -> FULL_SIREN (6)
        @(negedge clk); zone_sens = 4'b0001;
        @(posedge clk); #1;
        check_cond("VEC 6a: Pintu dibuka -> S_ENTRY_DELAY (4)", (fsm_state == 3'd4) && (warn_led == 1'b1));

        pin_in = 4'b0000; // PIN salah
        pulse_disarm(); #1;
        check_cond("VEC 6b: Salah PIN 1x -> err=1, retry=2", (err_flag == 1'b1) && (retry_left == 2'd2));

        repeat (2) @(posedge clk); #1;
        check_cond("VEC 6c: Entry timeout -> S_FULL_SIREN (6) & breach=0101",
                   (fsm_state == 3'd6) && (siren_en == 1'b1) && (breach_log == 4'b0101));

        // VEC 7: Disarm valid mematikan sirine & mereset log
        @(negedge clk); zone_sens = 4'b0000; pin_in = VALID_PIN;
        pulse_disarm(); #1;
        check_cond("VEC 7: Disarm valid -> S_DISARMED (0) & breach=0000",
                   (fsm_state == 3'd0) && (siren_en == 1'b0) && (breach_log == 4'b0000));

        // VEC 8: Salah PIN 3x berturut-turut -> S_TAMPER_LOCK (7)
        pin_in = 4'b0001;
        pulse_arm();
        pulse_arm();
        pulse_arm();
        #1;
        check_cond("VEC 8: Salah PIN 3x -> S_TAMPER_LOCK (7) & siren=1",
                   (fsm_state == 3'd7) && (siren_en == 1'b1) && (retry_left == 2'd0));

        $display("------------------------------------------------------------");
        $display("FSM State Coverage (Bit 7..0 = LOCK..DISARMED): %8b", state_visited);
        if ((fail_cnt == 0) && (state_visited == 8'b1111_1111)) begin
            $display("HASIL AKHIR: PASS (%0d/%0d test lolos, coverage 8/8 state 100%%)",
                     pass_cnt, pass_cnt + fail_cnt);
        end else begin
            $display("HASIL AKHIR: FAIL (%0d PASS, %0d FAIL, state_visited=%8b)",
                     pass_cnt, fail_cnt, state_visited);
        end
        $display("------------------------------------------------------------");

        #20;
        $finish;
    end

endmodule
