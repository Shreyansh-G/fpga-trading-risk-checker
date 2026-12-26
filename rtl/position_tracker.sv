// Module 2: position_tracker
// Remembers the net position and works out what it would be after this order.
//   position  = a register. It only changes on a clock edge.
//   projected = combinational. It is always "position plus or minus qty".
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

    // One bit wider than position, so the sum cannot overflow.
    logic signed [POS_W:0] projected;
    logic signed [POS_W:0] qty_signed;

    always_comb begin
        // qty is unsigned. The 0 in front keeps it positive when read as signed.
        qty_signed = $signed({1'b0, qty});

        if (is_sell) projected = position - qty_signed;
        else         projected = position + qty_signed;

        pos_bad = (projected > MAX_POS) || (projected < -MAX_POS);
    end

    // always_ff = registers, so use non-blocking assignment (<=).
    always_ff @(posedge clk) begin
        if (rst)            position <= '0;
        else if (update_en) position <= projected[POS_W-1:0];
        // otherwise it keeps its old value: this is the memory
    end

endmodule
