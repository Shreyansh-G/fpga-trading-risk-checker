// Exercise: position_tracker. Write the body yourself. See docs/LEARN.md.
module position_tracker #(
    parameter int QTY_W   = 8,
    parameter int POS_W   = 10,            // signed, so -512 to +511
    parameter int MAX_POS = 250            // limit applies to long and short
) (
    input  logic                    clk,
    input  logic                    rst,        // synchronous, active high
    input  logic                    is_sell,    // 0 = buy, 1 = sell
    input  logic [QTY_W-1:0]        qty,
    input  logic                    update_en,  // 1 = this order was accepted
    output logic signed [POS_W-1:0] position,
    output logic                    pos_bad     // projected position breaks the limit
);

    // Two helper signals, one bit wider than position so the sum cannot overflow.
    logic signed [POS_W:0] projected;    // position if this order is accepted
    logic signed [POS_W:0] qty_signed;   // qty as a signed number

    // PART 1: calculate. No memory, always follows the inputs.
    always_comb begin
        // The 0 in front keeps qty positive when it is read as signed.
        qty_signed = $signed({1'b0, qty});

        if (is_sell) projected = position - qty_signed;   // sell: subtract
        else         projected = position + qty_signed;   // buy: add

        // Bad if above +250 or below -250.
        pos_bad = (projected > MAX_POS) || (projected < -MAX_POS);
    end

    // PART 2: remember. Changes only on a rising clock edge.
    always_ff @(posedge clk) begin
        if (rst)            position <= '0;                     // reset to 0
        else if (update_en) position <= projected[POS_W-1:0];   // accepted: save it
        // otherwise position keeps its old value
    end

endmodule
