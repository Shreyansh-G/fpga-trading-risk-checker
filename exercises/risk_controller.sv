// Exercise: risk_controller. Write the body yourself. See docs/LEARN.md.
module risk_controller (
    input  logic       clk,
    input  logic       rst,
    input  logic       order_valid,
    input  logic       kill_switch,
    input  logic       qty_zero,
    input  logic       qty_high,
    input  logic       price_bad,
    input  logic       pos_bad,
    output logic       order_ready,   // 1 = an order can be taken now
    output logic       capture,       // tells the top level to store the order
    output logic       update_en,     // tells position_tracker to update
    output logic       accepted,
    output logic       rejected,
    output logic [2:0] reason
);

    localparam logic [2:0] R_NONE     = 3'd0,
                           R_KILL     = 3'd1,
                           R_QTY_ZERO = 3'd2,
                           R_QTY_HIGH = 3'd3,
                           R_PRICE    = 3'd4,
                           R_POSITION = 3'd5;

    typedef enum logic [1:0] {IDLE, CHECK, DONE} state_t;
    state_t     state, next_state;
    logic [2:0] reason_next;

    // PART 1: where to go next. IDLE -> CHECK -> DONE -> IDLE
    always_comb begin
        next_state = state;                              // default: stay here
        case (state)
            IDLE:    if (order_valid) next_state = CHECK; // an order arrived
            CHECK:   next_state = DONE;
            DONE:    next_state = IDLE;
            default: next_state = IDLE;
        endcase
    end

    // PART 2: pick the reason. The first match wins.
    always_comb begin
        if      (kill_switch) reason_next = R_KILL;
        else if (qty_zero)    reason_next = R_QTY_ZERO;
        else if (qty_high)    reason_next = R_QTY_HIGH;
        else if (price_bad)   reason_next = R_PRICE;
        else if (pos_bad)     reason_next = R_POSITION;
        else                  reason_next = R_NONE;       // no problem
    end

    // PART 3: remember the state and the reason, on each clock edge.
    always_ff @(posedge clk) begin
        if (rst) begin
            state  <= IDLE;
            reason <= R_NONE;
        end else begin
            state <= next_state;
            if (state == CHECK) reason <= reason_next;    // save the decision
        end
    end

    // PART 4: outputs, worked out from the state.
    assign order_ready = (state == IDLE);
    assign capture     = (state == IDLE)  && order_valid;
    assign update_en   = (state == CHECK) && (reason_next == R_NONE);
    assign accepted    = (state == DONE)  && (reason == R_NONE);
    assign rejected    = (state == DONE)  && (reason != R_NONE);

endmodule
