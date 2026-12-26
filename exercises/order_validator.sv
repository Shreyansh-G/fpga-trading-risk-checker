// Exercise: order_validator. Write the body yourself. See docs/LEARN.md.
module order_validator #(
    parameter int QTY_W     = 8,
    parameter int PRICE_W   = 16,
    parameter int MAX_QTY   = 100,
    parameter int MAX_PRICE = 1000
) (
    input  logic [QTY_W-1:0]   qty,
    input  logic [PRICE_W-1:0] price,
    output logic               qty_zero,   // quantity is 0
    output logic               qty_high,   // quantity is above MAX_QTY
    output logic               price_bad   // price is 0 or above MAX_PRICE
);

    always_comb begin
        // TODO: replace these three lines
        qty_zero  = (qty==0);
        qty_high  = (qty > MAX_QTY);
        price_bad = (price==0)||(price>MAX_PRICE);
    end

endmodule
