// Exercise: trading_top. Write the body yourself. See docs/LEARN.md.
module trading_top #(
    parameter int QTY_W     = 8,
    parameter int PRICE_W   = 16,
    parameter int POS_W     = 10,
    parameter int MAX_QTY   = 100,
    parameter int MAX_PRICE = 1000,
    parameter int MAX_POS   = 250
) (
    input  logic                    clk,
    input  logic                    rst,
    input  logic                    kill_switch,
    // order input: taken on a clock edge where valid and ready are both 1
    input  logic                    order_valid,
    output logic                    order_ready,
    input  logic                    order_sell,
    input  logic [QTY_W-1:0]        order_qty,
    input  logic [PRICE_W-1:0]      order_price,
    // result: one of these is 1 for a single cycle
    output logic                    accepted,
    output logic                    rejected,
    output logic [2:0]              reason,
    output logic signed [POS_W-1:0] position
);

    // The stored copy of the order (_q means "saved in a register").
    logic               sell_q;
    logic [QTY_W-1:0]   qty_q;
    logic [PRICE_W-1:0] price_q;

    // Wires between the modules.
    logic capture, update_en;
    logic qty_zero, qty_high, price_bad, pos_bad;

    // PART 1: save the order when risk_controller says capture.
    always_ff @(posedge clk) begin
        if (rst) begin
            sell_q  <= 1'b0;
            qty_q   <= '0;
            price_q <= '0;
        end else if (capture) begin
            sell_q  <= order_sell;
            qty_q   <= order_qty;
            price_q <= order_price;
        end
    end

    // PART 2: connect the three modules. .port(signal) joins a port to a wire.

    // Module 1: checks quantity and price
    order_validator #(
        .QTY_W(QTY_W), .PRICE_W(PRICE_W), .MAX_QTY(MAX_QTY), .MAX_PRICE(MAX_PRICE)
    ) u_validator (
        .qty(qty_q), .price(price_q),
        .qty_zero(qty_zero), .qty_high(qty_high), .price_bad(price_bad)
    );

    // Module 2: remembers the position and checks its limit
    position_tracker #(
        .QTY_W(QTY_W), .POS_W(POS_W), .MAX_POS(MAX_POS)
    ) u_position (
        .clk(clk), .rst(rst), .is_sell(sell_q), .qty(qty_q),
        .update_en(update_en), .position(position), .pos_bad(pos_bad)
    );

    // Module 3: accepts or rejects
    risk_controller u_control (
        .clk(clk), .rst(rst), .order_valid(order_valid), .kill_switch(kill_switch),
        .qty_zero(qty_zero), .qty_high(qty_high), .price_bad(price_bad), .pos_bad(pos_bad),
        .order_ready(order_ready), .capture(capture), .update_en(update_en),
        .accepted(accepted), .rejected(rejected), .reason(reason)
    );

endmodule
