// -----------------------------------------------------------------------------
// Neural Compute Engine (NCE)
//
// Original RTL Architect and Digital Designer: Talha Alam
// RTL Implementation and Verification: Talha Alam
// Initial Verified RTL Milestone: 2026
//
// This notice records the original technical authorship of this RTL.
// Ownership and licensing are governed by the written project agreement.
// -----------------------------------------------------------------------------

`timescale 1ns/1ps
`default_nettype none

// -----------------------------------------------------------------------------
// Clocked IEEE-754 binary32 accumulator, two-stage pipelined add.
//
// Phase C step 3 (Dec 14, 2026): the single-cycle feedback loop
// accumulator_q -> FP32 add -> accumulator_q was the dominant slow-corner
// path in local3 STA (-4.34 ns at 40 ns, top 50 paths). The add is split:
//   Stage 1 (accept cycle): special-case detect, decode, align, raw
//     add/sub; raw result and special result/flags are registered.
//   Stage 2 (next cycle): normalize, round-pack, special mux; the result
//     commits to accumulator_q with sticky flags and valid.
// Numerics are unchanged (same submodules, order and rounding); addition
// stays strictly sequential, no reassociation or forwarding.
//
// Handshake / latency contract (docs/phasec_accumulator_pipeline_contract.md):
//   - An input is accepted when in_valid_i && in_ready_o.
//   - in_ready_o is low while an accepted add is in stage 2, so sustained
//     dependent accumulation throughput is one add per two cycles.
//   - An accepted addend commits two clock edges after acceptance.
//     accumulator_o always shows the last committed value;
//     accumulator_valid_o means at least one add has committed.
//   - clear_i: synchronous, priority over acceptance, also flushes an
//     in-flight stage-2 add. rst_ni: asynchronous active-low reset.
//   - Status flags are sticky until reset or clear, updated at commit.
// -----------------------------------------------------------------------------

module nce_fp32_accumulator (
    input  logic        clk_i,
    input  logic        rst_ni,

    input  logic        clear_i,

    input  logic        in_valid_i,
    output logic        in_ready_o,
    input  logic [31:0] addend_i,

    output logic [31:0] accumulator_o,
    output logic        accumulator_valid_o,

    output logic        invalid_o,
    output logic        overflow_o,
    output logic        underflow_o,
    output logic        inexact_o
);

    logic [31:0] accumulator_q;

    // Stage 1 combinational outputs
    logic        special_handled;
    logic [31:0] special_result;
    logic        special_invalid;

    logic        a_sign;
    logic [7:0]  a_exponent;
    logic [23:0] a_significand;

    logic        b_sign;
    logic [7:0]  b_exponent;
    logic [23:0] b_significand;

    logic        large_sign;
    logic        subtract;
    logic [7:0]  common_exponent;
    logic [26:0] large_significand;
    logic [26:0] small_significand;

    logic        raw_sign;
    logic [7:0]  raw_exponent;
    logic [27:0] raw_significand;
    logic        raw_exact_zero;

    // Pipeline registers between stage 1 and stage 2
    logic        pipe_valid_q;
    logic        pipe_special_handled_q;
    logic [31:0] pipe_special_result_q;
    logic        pipe_special_invalid_q;
    logic        pipe_raw_sign_q;
    logic [7:0]  pipe_raw_exponent_q;
    logic [27:0] pipe_raw_significand_q;
    logic        pipe_raw_exact_zero_q;

    // Stage 2 combinational outputs
    logic        normalized_sign;
    logic [7:0]  normalized_exponent;
    logic [26:0] normalized_significand;
    logic        normalized_subnormal;
    logic        normalized_exact_zero;

    logic [31:0] finite_result;
    logic        finite_inexact;
    logic        finite_overflow;
    logic        finite_underflow;

    logic [31:0] commit_result;
    logic        commit_invalid;
    logic        commit_overflow;
    logic        commit_underflow;
    logic        commit_inexact;

    logic        input_accepted;

    // Ready only when stage 2 is empty: the next dependent accumulation
    // needs the committed accumulator value, not the in-flight result.
    assign in_ready_o =
        rst_ni &&
        !clear_i &&
        !pipe_valid_q;

    assign input_accepted =
        in_valid_i &&
        in_ready_o;

    assign accumulator_o =
        accumulator_q;

    // -------------------------------------------------------------------------
    // Stage 1: special-case detect, decode, align, raw add/sub
    // -------------------------------------------------------------------------

    nce_fp32_add_special u_special (
        .a_i       (accumulator_q),
        .b_i       (addend_i),
        .handled_o (special_handled),
        .result_o  (special_result),
        .invalid_o (special_invalid)
    );

    nce_fp32_decode u_decode_a (
        .fp_i               (accumulator_q),
        .sign_o             (a_sign),
        .exponent_o         (a_exponent),
        .fraction_o         (),
        .significand_o      (a_significand),
        .is_zero_o          (),
        .is_subnormal_o     (),
        .is_normal_o        (),
        .is_infinity_o      (),
        .is_nan_o           (),
        .is_quiet_nan_o     (),
        .is_signaling_nan_o ()
    );

    nce_fp32_decode u_decode_b (
        .fp_i               (addend_i),
        .sign_o             (b_sign),
        .exponent_o         (b_exponent),
        .fraction_o         (),
        .significand_o      (b_significand),
        .is_zero_o          (),
        .is_subnormal_o     (),
        .is_normal_o        (),
        .is_infinity_o      (),
        .is_nan_o           (),
        .is_quiet_nan_o     (),
        .is_signaling_nan_o ()
    );

    nce_fp32_align u_align (
        .a_sign_i              (a_sign),
        .a_exponent_i          (a_exponent),
        .a_significand_i       (a_significand),

        .b_sign_i              (b_sign),
        .b_exponent_i          (b_exponent),
        .b_significand_i       (b_significand),

        .large_is_a_o          (),
        .large_sign_o          (large_sign),
        .small_sign_o          (),
        .subtract_o            (subtract),

        .common_exponent_o     (common_exponent),
        .exponent_difference_o (),

        .large_significand_o   (large_significand),
        .small_significand_o   (small_significand)
    );

    nce_fp32_addsub_raw u_addsub (
        .large_sign_i        (large_sign),
        .subtract_i          (subtract),
        .common_exponent_i   (common_exponent),
        .large_significand_i (large_significand),
        .small_significand_i (small_significand),

        .result_sign_o       (raw_sign),
        .exponent_o          (raw_exponent),
        .significand_o       (raw_significand),
        .exact_zero_o        (raw_exact_zero)
    );

    // -------------------------------------------------------------------------
    // Stage 2: normalize, round-pack, special-result mux
    // -------------------------------------------------------------------------

    nce_fp32_normalize u_normalize (
        .result_sign_i  (pipe_raw_sign_q),
        .exponent_i     (pipe_raw_exponent_q),
        .significand_i  (pipe_raw_significand_q),
        .exact_zero_i   (pipe_raw_exact_zero_q),

        .result_sign_o  (normalized_sign),
        .exponent_o     (normalized_exponent),
        .significand_o  (normalized_significand),
        .is_subnormal_o (normalized_subnormal),
        .exact_zero_o   (normalized_exact_zero)
    );

    nce_fp32_round_pack u_round_pack (
        .result_sign_i  (normalized_sign),
        .exponent_i     (normalized_exponent),
        .significand_i  (normalized_significand),
        .is_subnormal_i (normalized_subnormal),
        .exact_zero_i   (normalized_exact_zero),

        .fp32_o         (finite_result),
        .inexact_o      (finite_inexact),
        .overflow_o     (finite_overflow),
        .underflow_o    (finite_underflow)
    );

    assign commit_result =
        pipe_special_handled_q
        ? pipe_special_result_q
        : finite_result;

    assign commit_invalid =
        pipe_special_handled_q
        ? pipe_special_invalid_q
        : 1'b0;

    assign commit_overflow =
        pipe_special_handled_q
        ? 1'b0
        : finite_overflow;

    assign commit_underflow =
        pipe_special_handled_q
        ? 1'b0
        : finite_underflow;

    assign commit_inexact =
        pipe_special_handled_q
        ? 1'b0
        : finite_inexact;

    always_ff @(posedge clk_i or negedge rst_ni) begin
        if (!rst_ni) begin
            accumulator_q       <= 32'h0000_0000;
            accumulator_valid_o <= 1'b0;

            invalid_o           <= 1'b0;
            overflow_o          <= 1'b0;
            underflow_o         <= 1'b0;
            inexact_o           <= 1'b0;

            pipe_valid_q           <= 1'b0;
            pipe_special_handled_q <= 1'b0;
            pipe_special_result_q  <= 32'h0000_0000;
            pipe_special_invalid_q <= 1'b0;
            pipe_raw_sign_q        <= 1'b0;
            pipe_raw_exponent_q    <= 8'h00;
            pipe_raw_significand_q <= 28'h000_0000;
            pipe_raw_exact_zero_q  <= 1'b0;
        end
        else if (clear_i) begin
            // Clear also flushes an in-flight stage-2 add.
            accumulator_q       <= 32'h0000_0000;
            accumulator_valid_o <= 1'b0;

            invalid_o           <= 1'b0;
            overflow_o          <= 1'b0;
            underflow_o         <= 1'b0;
            inexact_o           <= 1'b0;

            pipe_valid_q           <= 1'b0;
            pipe_special_handled_q <= 1'b0;
            pipe_special_result_q  <= 32'h0000_0000;
            pipe_special_invalid_q <= 1'b0;
            pipe_raw_sign_q        <= 1'b0;
            pipe_raw_exponent_q    <= 8'h00;
            pipe_raw_significand_q <= 28'h000_0000;
            pipe_raw_exact_zero_q  <= 1'b0;
        end
        else begin
            // Stage 2 commit.
            if (pipe_valid_q) begin
                accumulator_q       <= commit_result;
                accumulator_valid_o <= 1'b1;

                invalid_o           <= invalid_o   | commit_invalid;
                overflow_o          <= overflow_o  | commit_overflow;
                underflow_o         <= underflow_o | commit_underflow;
                inexact_o           <= inexact_o   | commit_inexact;
            end

            // Stage 1 capture. input_accepted and pipe_valid_q are
            // mutually exclusive because ready requires an empty pipe.
            pipe_valid_q <= input_accepted;

            if (input_accepted) begin
                pipe_special_handled_q <= special_handled;
                pipe_special_result_q  <= special_result;
                pipe_special_invalid_q <= special_invalid;
                pipe_raw_sign_q        <= raw_sign;
                pipe_raw_exponent_q    <= raw_exponent;
                pipe_raw_significand_q <= raw_significand;
                pipe_raw_exact_zero_q  <= raw_exact_zero;
            end
        end
    end

endmodule

`default_nettype wire
