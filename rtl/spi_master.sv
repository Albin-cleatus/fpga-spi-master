`timescale 1ns/1ps
// Single-word SPI mode-0 master. All logic is synchronous to clk.
module spi_master #(
    parameter integer WORD_BITS = 8,
    parameter integer CLK_DIV = 4,
    parameter integer CS_COUNT = 2,
    parameter integer CS_BITS = (CS_COUNT <= 1) ? 1 : $clog2(CS_COUNT)
) (
    input  wire                  clk,
    input  wire                  rst,
    input  wire                  cmd_valid,
    output wire                  cmd_ready,
    input  wire [WORD_BITS-1:0]  cmd_tx,
    input  wire [CS_BITS-1:0]    cmd_cs,
    output wire                  rsp_valid,
    input  wire                  rsp_ready,
    output reg  [WORD_BITS-1:0]  rsp_rx,
    output reg                   rsp_error,
    output reg                   sck,
    output wire                  mosi,
    input  wire                  miso,
    output reg  [CS_COUNT-1:0]   cs_n
);
    localparam integer DIV_BITS = (CLK_DIV <= 1) ? 1 : $clog2(CLK_DIV);
    localparam integer BIT_BITS = (WORD_BITS <= 1) ? 1 : $clog2(WORD_BITS);
    localparam [1:0] IDLE = 2'd0, ACTIVE = 2'd1, HOLD = 2'd2;

    generate
        if (WORD_BITS < 1 || WORD_BITS > 32 || CLK_DIV < 1 ||
            CS_COUNT < 1 || CS_COUNT > 16 ||
            CS_BITS != ((CS_COUNT <= 1) ? 1 : $clog2(CS_COUNT))) begin : invalid_parameters
            initial $fatal(1, "Unsupported SPI master parameters");
        end
    endgenerate

    reg [1:0] state;
    reg [DIV_BITS-1:0] timer;
    reg [BIT_BITS-1:0] bit_index;
    reg [WORD_BITS-1:0] tx_shift, rx_shift;
    reg pending_response;

    assign cmd_ready = !rst && state == IDLE && !pending_response;
    assign rsp_valid = !rst && pending_response;
    assign mosi = tx_shift[WORD_BITS-1];

    always @(posedge clk) begin
        if (rst) begin
            state <= IDLE;
            timer <= 0;
            bit_index <= 0;
            tx_shift <= 0;
            rx_shift <= 0;
            pending_response <= 0;
            rsp_rx <= 0;
            rsp_error <= 0;
            cs_n <= {CS_COUNT{1'b1}};
            sck <= 0;
        end else begin
            if (rsp_valid && rsp_ready)
                pending_response <= 0;

            case (state)
                IDLE: if (cmd_valid && cmd_ready) begin
                    if ($unsigned(cmd_cs) >= CS_COUNT) begin
                        // Invalid selection never activates a chip or clock.
                        rsp_rx <= 0;
                        rsp_error <= 1;
                        pending_response <= 1;
                    end else begin
                        cs_n <= ~(CS_COUNT'(1) << cmd_cs);
                        tx_shift <= cmd_tx;
                        rx_shift <= 0;
                        bit_index <= BIT_BITS'(WORD_BITS - 1);
                        timer <= 0;
                        state <= ACTIVE;
                    end
                end

                ACTIVE: begin
                    if (timer == DIV_BITS'(CLK_DIV - 1)) begin
                        timer <= 0;
                        if (!sck) begin
                            // CPOL=0, CPHA=0: sample on the leading edge.
                            sck <= 1;
                            rx_shift <= (rx_shift << 1) | WORD_BITS'(miso);
                        end else begin
                            // The trailing edge prepares the next transmit bit.
                            sck <= 0;
                            if (bit_index == 0) begin
                                state <= HOLD;
                            end else begin
                                tx_shift <= tx_shift << 1;
                                bit_index <= bit_index - 1'b1;
                            end
                        end
                    end else begin
                        timer <= timer + 1'b1;
                    end
                end

                HOLD: begin
                    // Keep chip select low for a full half-period after SCK falls.
                    if (timer == DIV_BITS'(CLK_DIV - 1)) begin
                        timer <= 0;
                        cs_n <= {CS_COUNT{1'b1}};
                        tx_shift <= 0;
                        rsp_rx <= rx_shift;
                        rsp_error <= 0;
                        pending_response <= 1;
                        state <= IDLE;
                    end else begin
                        timer <= timer + 1'b1;
                    end
                end

                default: begin
                    state <= IDLE;
                    timer <= 0;
                    cs_n <= {CS_COUNT{1'b1}};
                    tx_shift <= 0;
                    sck <= 0;
                    rsp_rx <= 0;
                    rsp_error <= 1;
                    pending_response <= 1;
                end
            endcase
        end
    end
endmodule
