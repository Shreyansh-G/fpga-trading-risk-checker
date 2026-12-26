`timescale 1ns/1ps
module tb_risk_controller;
    logic clk = 0, rst = 1, order_valid = 0, kill_switch = 0;
    logic qty_zero = 0, qty_high = 0, price_bad = 0, pos_bad = 0;
    logic order_ready, capture, update_en, accepted, rejected;
    logic [2:0] reason;
    int pass = 0, fail = 0;

    risk_controller dut (.*);
    always #5 clk = ~clk;

    task automatic check(string name, logic ok);
        if (ok === 1'b1) begin pass++; $display("PASS  %s", name); end
        else begin fail++; $display("FAIL  %s: ready %b capture %b update %b acc %b rej %b reason %0d",
                                    name, order_ready, capture, update_en, accepted, rejected, reason); end
    endtask

    // flags = {kill, qty_zero, qty_high, price_bad, pos_bad}
    task automatic order(string name, logic [4:0] flags, int exp);
        {kill_switch, qty_zero, qty_high, price_bad, pos_bad} = flags;
        order_valid = 1; #1;
        check({name, ": IDLE takes it"}, order_ready && capture && !update_en);
        @(negedge clk); order_valid = 0; #1;
        check({name, ": CHECK decides"}, !order_ready && !capture && update_en == (exp == 0) && !accepted && !rejected);
        @(negedge clk);
        check({name, ": DONE result"}, accepted == (exp == 0) && rejected == (exp != 0) && reason == exp && !update_en);
        @(negedge clk);
        check({name, ": back to IDLE"}, order_ready && !accepted && !rejected);
    endtask

    initial begin
        @(negedge clk); @(negedge clk); rst = 0; #1;
        check("idle after reset", order_ready && !capture && !accepted && !rejected);
        @(negedge clk);
        order("good order",         5'b00000, 0);
        order("kill switch",        5'b10000, 1);
        order("quantity 0",         5'b01000, 2);
        order("quantity high",      5'b00100, 3);
        order("price",              5'b00010, 4);
        order("position",           5'b00001, 5);
        order("all bad, kill wins", 5'b11111, 1);
        order("price before position", 5'b00011, 4);
        $display("risk_controller: %0d passed, %0d failed", pass, fail);
        if (fail != 0) $fatal(1); else $finish;
    end
endmodule
