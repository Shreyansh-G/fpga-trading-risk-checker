`timescale 1ns/1ps
module tb_order_validator;
    logic [7:0] qty; logic [15:0] price;
    logic qty_zero, qty_high, price_bad;
    int pass = 0, fail = 0;

    order_validator dut (.*);

    // exp is {qty_zero, qty_high, price_bad}
    task automatic check(string name, int q, int p, logic [2:0] exp);
        qty = q; price = p; #1;   // no clock: just let the logic settle
        if ({qty_zero, qty_high, price_bad} === exp) begin pass++; $display("PASS  %s", name); end
        else begin fail++; $display("FAIL  %s: got %b, expected %b", name, {qty_zero, qty_high, price_bad}, exp); end
    endtask

    initial begin
        check("normal order",       50,   500, 3'b000);
        check("quantity 0",          0,   500, 3'b100);
        check("quantity 1",          1,   500, 3'b000);
        check("quantity at limit", 100,   500, 3'b000);
        check("quantity over",     101,   500, 3'b010);
        check("largest quantity",  255,   500, 3'b010);
        check("price 0",            50,     0, 3'b001);
        check("price 1",            50,     1, 3'b000);
        check("price at limit",     50,  1000, 3'b000);
        check("price over",         50,  1001, 3'b001);
        check("largest price",      50, 65535, 3'b001);
        check("both bad",          101,  1001, 3'b011);
        $display("order_validator: %0d passed, %0d failed", pass, fail);
        if (fail != 0) $fatal(1); else $finish;
    end
endmodule
