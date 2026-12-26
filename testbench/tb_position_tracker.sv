`timescale 1ns/1ps
module tb_position_tracker;
    logic clk = 0, rst = 1, is_sell = 0, update_en = 0;
    logic [7:0] qty = 0;
    logic signed [9:0] position;
    logic pos_bad;
    int pass = 0, fail = 0;

    position_tracker dut (.*);
    always #5 clk = ~clk;

    // Inputs change on the falling edge, so they are steady at the rising edge.
    task automatic step(string name, logic sell, int q, logic en, int exp_pos, logic exp_bad);
        logic bad;
        is_sell = sell; qty = q; update_en = en;
        #1 bad = pos_bad;                       // combinational: before the edge
        @(negedge clk);                         // position changes at the edge between
        if (position === exp_pos && bad === exp_bad) begin pass++; $display("PASS  %s", name); end
        else begin fail++; $display("FAIL  %s: position %0d bad %b, expected %0d %b", name, position, bad, exp_pos, exp_bad); end
    endtask

    initial begin
        @(negedge clk); @(negedge clk); rst = 0;
        step("starts at 0",              0,   0, 0,    0, 0);
        step("no update without enable", 0, 100, 0,    0, 0);
        step("buy 100",                  0, 100, 1,  100, 0);
        step("buy 100 again",            0, 100, 1,  200, 0);
        step("buy 51 is over",           0,  51, 0,  200, 1);
        step("buy 50 reaches limit",     0,  50, 1,  250, 0);
        step("buy 1 is over",            0,   1, 0,  250, 1);
        step("sell 200",                 1, 200, 1,   50, 0);
        step("sell through zero",        1, 100, 1,  -50, 0);
        step("sell to short limit",      1, 200, 1, -250, 0);
        step("sell 1 is over",           1,   1, 0, -250, 1);
        step("sell 255, no overflow",    1, 255, 0, -250, 1);
        rst = 1;
        step("reset clears position",    0,  10, 1,    0, 0);
        $display("position_tracker: %0d passed, %0d failed", pass, fail);
        if (fail != 0) $fatal(1); else $finish;
    end
endmodule
