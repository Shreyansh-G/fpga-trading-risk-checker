`timescale 1ns/1ps
// Self-checking test of the whole design. A small software model works out the
// expected answer for every order, and the hardware has to match it.
module tb_trading_top;
    localparam int MAX_QTY = 100, MAX_PRICE = 1000, MAX_POS = 250;

    logic clk = 0, rst = 1, kill_switch = 0;
    logic order_valid = 0, order_sell = 0, order_ready;
    logic [7:0] order_qty = 0;
    logic [15:0] order_price = 0;
    logic accepted, rejected;
    logic [2:0] reason;
    logic signed [9:0] position;

    int pass = 0, fail = 0, model_pos = 0, cycle = 0;
    int seen [0:5];
    int latency_min = 1000, latency_max = 0;

    trading_top dut (.*);
    always #5 clk = ~clk;
    always @(posedge clk) cycle++;

    // Watchdog: stop if the design hangs (for example, order_ready never goes high).
    initial begin
        #1_000_000;
        $display("FAIL  timeout: the design stopped responding");
        $fatal(1);
    end

    task automatic tally(string name, logic ok, logic quiet = 0);
        if (ok === 1'b1) begin pass++; if (!quiet) $display("PASS  %s", name); end
        else begin
            fail++;
            $display("FAIL  %s: acc %b rej %b reason %0d position %0d (model position %0d)",
                     name, accepted, rejected, reason, position, model_pos);
        end
    endtask

    // want = the reason written by hand in the test list, or -1 for random orders
    task automatic send(string name, logic sell, int q, int p, int want = -1, logic quiet = 0);
        int exp, next_pos, t0, waited;
        next_pos = sell ? model_pos - q : model_pos + q;
        if      (kill_switch)                              exp = 1;
        else if (q == 0)                                   exp = 2;
        else if (q > MAX_QTY)                              exp = 3;
        else if (p == 0 || p > MAX_PRICE)                  exp = 4;
        else if (next_pos > MAX_POS || next_pos < -MAX_POS) exp = 5;
        else                                               exp = 0;
        if (want != -1 && want != exp) begin
            fail++; $display("FAIL  %s: test list says %0d, model says %0d", name, want, exp);
        end
        if (exp == 0) model_pos = next_pos;
        seen[exp]++;

        while (!order_ready) @(negedge clk);
        order_valid = 1; order_sell = sell; order_qty = q; order_price = p;
        t0 = cycle;
        @(negedge clk);
        // Change the inputs straight away: the design must have stored the order.
        order_valid = 0; order_sell = ~sell; order_qty = 8'hFF; order_price = 16'hFFFF;
        waited = 0;
        while (!accepted && !rejected && waited < 10) begin @(negedge clk); waited++; end
        if (cycle - t0 < latency_min) latency_min = cycle - t0;
        if (cycle - t0 > latency_max) latency_max = cycle - t0;
        tally(name, accepted == (exp == 0) && rejected == (exp != 0)
                    && reason == exp && position == model_pos, quiet);
    endtask

    initial begin
        $dumpfile("simulation/trading_top.vcd");
        $dumpvars(0, tb_trading_top);
        for (int i = 0; i < 6; i++) seen[i] = 0;
        @(negedge clk); @(negedge clk); rst = 0;
        tally("reset: position is 0 and ready", position == 0 && order_ready && !accepted && !rejected);

        send("valid buy 60",                 0,  60,  500, 0);
        send("valid sell 20",                1,  20,  500, 0);
        send("quantity 101 rejected",        0, 101,  500, 3);
        send("price 1001 rejected",          0,  10, 1001, 4);
        send("price 0 rejected",             0,  10,    0, 4);
        send("quantity 0 rejected",          0,   0,  500, 2);
        send("boundary: quantity 100",       0, 100,  500, 0);
        send("boundary: price 1000",         0,  10, 1000, 0);
        send("boundary: position to +250",   0, 100,  500, 0);
        send("position +251 rejected",       0,   1,  500, 5);
        kill_switch = 1;
        send("kill switch blocks a sell",    1,  10,  500, 1);
        kill_switch = 0;
        send("trading resumes after kill",   1,  50,  500, 0);
        for (int i = 0; i < 4; i++)
            send($sformatf("consecutive sell %0d", i + 1), 1, 100, 500, 0);
        send("boundary: position to -250",   1,  50,  500, 0);
        send("position -251 rejected",       1,   1,  500, 5);

        // Reset in the middle of an order: the order is dropped.
        while (!order_ready) @(negedge clk);
        order_valid = 1; order_sell = 0; order_qty = 10; order_price = 500;
        @(negedge clk); order_valid = 0; rst = 1;
        @(negedge clk); rst = 0; model_pos = 0;
        tally("reset drops an order in progress", position == 0 && order_ready && !accepted && !rejected);
        send("valid buy after reset",        0,  25,  500, 0);
        $display("directed tests: %0d passed, %0d failed", pass, fail);

        // Random orders, all checked against the model.
        for (int i = 0; i < 2000; i++) begin
            kill_switch = ($urandom_range(0, 19) == 0);
            send($sformatf("random %0d", i), $urandom_range(0, 1), $urandom_range(0, 115),
                 $urandom_range(0, 1100), -1, 1);
        end
        $display("random orders: 2000 sent");
        $display("results seen: accepted %0d, kill %0d, qty zero %0d, qty high %0d, price %0d, position %0d",
                 seen[0], seen[1], seen[2], seen[3], seen[4], seen[5]);
        $display("latency, order taken to result: min %0d, max %0d clock cycles", latency_min, latency_max);
        $display("trading_top: %0d passed, %0d failed", pass, fail);
        if (fail != 0) $fatal(1); else $finish;
    end
endmodule
