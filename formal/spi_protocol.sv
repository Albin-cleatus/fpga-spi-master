// Bounded transaction check for arbitrary inputs on a small parameter instance.
// Independent clock-age model checks exact mode-0 timing, pins and returned data.
module spi_protocol(
    input wire clk,rst,cmd_valid,rsp_ready,miso,
    input wire [1:0] cmd_tx,cmd_cs,
    output wire ok
);
    wire cmd_ready,rsp_valid,rsp_error,sck,mosi;
    wire [1:0] rsp_rx;
    wire [2:0] cs_n;
    spi_master #(.WORD_BITS(2),.CLK_DIV(1),.CS_COUNT(3))
        dut(clk,rst,cmd_valid,cmd_ready,cmd_tx,cmd_cs,rsp_valid,rsp_ready,
            rsp_rx,rsp_error,sck,mosi,miso,cs_n);
    reg outstanding, past_reset, past_stall;
    reg [1:0] held_rx;
    reg held_error;
    reg [2:0] age;
    reg [1:0] expected_tx, expected_cs, expected_rx;
    always @(posedge clk) begin
        if(rst) begin
            outstanding <= 0;
            age <= 0;
            expected_tx <= 0;
            expected_cs <= 0;
            expected_rx <= 0;
        end else if(cmd_valid && cmd_ready) begin
            outstanding <= 1;
            age <= 0;
            expected_tx <= cmd_tx;
            expected_cs <= cmd_cs;
            expected_rx <= 0;
        end else if(rsp_valid && rsp_ready) begin
            outstanding <= 0;
        end else if(outstanding && expected_cs != 3 && age < 5) begin
            age <= age + 1'b1;
            // Leading edges occur one and three clocks after acceptance.
            if (age == 0 || age == 2)
                expected_rx <= {expected_rx[0], miso};
        end
        past_reset <= rst;
        past_stall <= !rst && rsp_valid && !rsp_ready;
        held_rx <= rsp_rx;
        held_error <= rsp_error;
    end
    wire chip_active = cs_n != 3'b111;
    wire cs_legal = cs_n == 3'b111 || cs_n == 3'b110 ||
                    cs_n == 3'b101 || cs_n == 3'b011;
    wire expected_active = outstanding && expected_cs != 3 && age < 5;
    wire expected_valid = outstanding && (expected_cs == 3 || age == 5);
    wire [2:0] expected_select = ~(3'b001 << expected_cs);
    wire transaction_ok =
        rsp_valid == expected_valid &&
        (expected_active ?
            (cs_n == expected_select && sck == (age == 1 || age == 3) &&
             mosi == (age < 2 ? expected_tx[1] : expected_tx[0])) :
            (cs_n == 3'b111 && !sck && !mosi)) &&
        (!expected_valid ||
            (rsp_error == (expected_cs == 3) &&
             rsp_rx == (expected_cs == 3 ? 2'b00 : expected_rx)));
    assign ok = cs_legal &&
                (!rst || (!cmd_ready && !rsp_valid)) &&
                (rst || (cmd_ready == !outstanding)) &&
                (!rsp_valid || (outstanding && !chip_active && !sck)) &&
                (!chip_active || outstanding) &&
                (!sck || chip_active) &&
                (!past_reset || (cs_n==3'b111 && !sck && !mosi && !rsp_valid)) &&
                (!past_stall || rst ||
                    (rsp_valid && rsp_rx==held_rx && rsp_error==held_error)) &&
                (rst || transaction_ok);
endmodule
