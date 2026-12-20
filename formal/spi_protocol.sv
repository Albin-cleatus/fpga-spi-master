// Bounded safety check for arbitrary inputs on a small parameter instance.
// The sample-level scoreboard in simulation separately checks actual SPI data.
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
    always @(posedge clk) begin
        if(rst)
            outstanding <= 0;
        else if(cmd_valid && cmd_ready)
            outstanding <= 1;
        else if(rsp_valid && rsp_ready)
            outstanding <= 0;
        past_reset <= rst;
        past_stall <= !rst && rsp_valid && !rsp_ready;
        held_rx <= rsp_rx;
        held_error <= rsp_error;
    end
    wire chip_active = cs_n != 3'b111;
    wire cs_legal = cs_n == 3'b111 || cs_n == 3'b110 ||
                    cs_n == 3'b101 || cs_n == 3'b011;
    assign ok = cs_legal &&
                (!rst || (!cmd_ready && !rsp_valid)) &&
                (rst || (cmd_ready == !outstanding)) &&
                (!rsp_valid || (outstanding && !chip_active && !sck)) &&
                (!chip_active || outstanding) &&
                (!sck || chip_active) &&
                (!past_reset || (cs_n==3'b111 && !sck && !mosi && !rsp_valid)) &&
                (!past_stall || rst ||
                    (rsp_valid && rsp_rx==held_rx && rsp_error==held_error));
endmodule
