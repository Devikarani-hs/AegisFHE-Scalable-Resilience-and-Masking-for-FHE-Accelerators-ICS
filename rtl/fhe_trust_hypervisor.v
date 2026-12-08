`timescale 1ns/1ps
`default_nettype none
// =============================================================================
// UNIFIED CYCLE-BOUNDED HARDWARE TRUST HYPERVISOR (F1 & CraterLake)
//   - Saturating trust register T(t) in [0, T_MAX], m* = 1 + floor((T-theta)/d-)
//   - Dual-rail write-enable fault gate (wr_en_p / wr_en_n) + zero-masking
//   - Safe-state lockout after N_SAFE consecutive degraded cycles or T < THETA_LOCK
//   - 64-bit DICE-style chained execution attestation digest
//   - Real-time Hamming-distance switching-activity telemetry
// =============================================================================
module fhe_trust_hypervisor #(
    parameter [3:0]  MAX_STATE     = 4'd11,
    parameter [7:0]  T_MAX         = 8'd63,
    parameter [7:0]  THETA_HIGH    = 8'd48,
    parameter [7:0]  THETA_LOCK    = 8'd16,
    parameter [7:0]  DELTA_POS     = 8'd1,
    parameter [7:0]  DELTA_NEG     = 8'd4,
    parameter [3:0]  N_SAFE        = 4'd6,
    parameter [63:0] DEVICE_SECRET = 64'hA5F1_C105_2026_D1CE
)(
    input  wire        clk,
    input  wire        rst,
    input  wire        cmd_fire,
    input  wire [31:0] cmd,
    input  wire [3:0]  state,
    input  wire [3:0]  idx,
    input  wire [3:0]  idx_step,
    input  wire        valid_wr_state,
    input  wire        wr_en_raw,
    input  wire [31:0] wr_data_raw,
    input  wire        alg_fault,
    input  wire        bypass_range_chk,
    output wire        wr_en_p,
    output wire        wr_en_n,
    output wire [31:0] wr_data_safe,
    output reg  [7:0]  trust_score,
    output reg  [3:0]  trust_flags,
    output wire [1:0]  trust_mode,
    output reg         safe_lockout,
    output reg  [63:0] attest_digest,
    output reg  [7:0]  switching_activity
);
    // 1. Structural FSM & sequential index determinism
    reg  [3:0] prev_idx;
    wire fsm_illegal  = (state > MAX_STATE);
    wire idx_jump_err = (idx != prev_idx) && (idx != (prev_idx + idx_step)) && (idx != 4'd0);
    wire v_fsm        = fsm_illegal || idx_jump_err;

    // 2. Canonical Z_q (q = 12289) range & write-protocol hygiene
    wire wr_is_x      = (^wr_data_raw === 1'bx);
    wire v_range      = wr_en_raw && !bypass_range_chk && !wr_is_x && (wr_data_raw >= 32'd12289);
    wire v_alg        = alg_fault;
    wire v_proto      = wr_en_raw && !valid_wr_state;

    wire [3:0] cycle_fault_vec = {v_proto, v_alg, v_range, v_fsm};
    wire       v_any           = |cycle_fault_vec;

    // 3. Saturating post-update trust computation T+(t)
    wire [7:0] trust_dec  = (trust_score >= DELTA_NEG) ? (trust_score - DELTA_NEG) : 8'd0;
    wire [8:0] trust_sum  = {1'b0, trust_score} + {1'b0, DELTA_POS};
    wire [7:0] trust_inc  = (trust_sum > {1'b0, T_MAX}) ? T_MAX : trust_sum[7:0];
    wire [7:0] trust_next = safe_lockout ? trust_score : (v_any ? trust_dec : trust_inc);

    // 4. True dual-rail hardened fault gate (independent De Morgan cones)
    (* DONT_TOUCH = "TRUE" *) wire gate_allow_p = !v_any && !safe_lockout;
    (* DONT_TOUCH = "TRUE" *) wire gate_block_n =  v_any ||  safe_lockout;
    assign wr_en_p =  wr_en_raw && gate_allow_p;
    assign wr_en_n = !wr_en_raw || gate_block_n;
    assign wr_data_safe = (v_any || safe_lockout) ? 32'd0 : wr_data_raw;

    // Mode encoding: 0 = High-Trust, 1 = Degraded/DMR Lockstep, 2 = Safe-State Lockout
    assign trust_mode = (safe_lockout || (trust_score < THETA_LOCK)) ? 2'd2 :
                        (trust_score < THETA_HIGH)                   ? 2'd1 : 2'd0;

    // 5. Switching-activity popcount (Hamming distance)
    function [5:0] popcount32;
        input [31:0] v;
        integer b;
        begin
            popcount32 = 6'd0;
            for (b = 0; b < 32; b = b + 1)
                popcount32 = popcount32 + {5'd0, v[b]};
        end
    endfunction

    reg  [31:0] prev_wr_data;
    wire [31:0] clean_wr_data = wr_is_x ? 32'd0 : wr_data_raw;
    wire [5:0]  wr_hd         = popcount32(clean_wr_data ^ prev_wr_data);

    // 6. Lightweight DICE-style ARX chained execution attestation digest
    wire [63:0] mix_in = {cmd, trust_next, 4'd0, (trust_flags | cycle_fault_vec), 12'd0, state};
    wire [63:0] mix_x  = attest_digest ^ mix_in;
    wire [63:0] mix_r1 = {mix_x[50:0], mix_x[63:51]} + 64'h9E37_79B9_7F4A_7C15;
    wire [63:0] mix_r2 = mix_r1 ^ {mix_r1[18:0], mix_r1[63:19]};

    reg [3:0] low_trust_cnt;

    always @(posedge clk) begin
        if (rst) begin
            prev_idx           <= 4'd0;
            prev_wr_data       <= 32'd0;
            trust_score        <= T_MAX;
            trust_flags        <= 4'b0000;
            safe_lockout       <= 1'b0;
            low_trust_cnt      <= 4'd0;
            attest_digest      <= DEVICE_SECRET;
            switching_activity <= 8'd0;
        end else begin
            prev_idx    <= idx;
            trust_score <= trust_next;

            if (v_any)
                trust_flags <= trust_flags | cycle_fault_vec;

            if (trust_next < THETA_LOCK) begin
                safe_lockout <= 1'b1;
            end else if (trust_next < THETA_HIGH) begin
                if (low_trust_cnt + 4'd1 >= N_SAFE)
                    safe_lockout <= 1'b1;
                else
                    low_trust_cnt <= low_trust_cnt + 4'd1;
            end else begin
                low_trust_cnt <= 4'd0;
            end

            if (cmd_fire || v_any)
                attest_digest <= mix_r2;

            if (wr_en_raw) begin
                prev_wr_data       <= clean_wr_data;
                switching_activity <= {2'b00, wr_hd};
            end else begin
                switching_activity <= 8'd0;
            end
        end
    end
endmodule
`default_nettype wire
