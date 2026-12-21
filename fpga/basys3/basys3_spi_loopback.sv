`timescale 1ns/1ps
// Basys 3 physical MOSI-to-MISO jumper loopback at nominal 1 MHz SCK.
// This wrapper is for the lab self-test, not an external slave interface.
module basys3_spi_loopback (
    input wire clk,
    input wire btnC,
    input wire spi_miso,
    output wire spi_mosi,
    output wire spi_sck,
    output wire [2:0] spi_cs_n,
    output wire [15:0] led
);
    // Assert reset from the button, release through two system-clock stages.
    (* ASYNC_REG = "TRUE" *) reg [1:0] reset_sync = 2'b00;
    always @(posedge clk or posedge btnC) begin
        if (btnC) reset_sync <= 2'b00;
        else reset_sync <= {reset_sync[0], 1'b1};
    end
    wire rst = !reset_sync[1];

    // At 1 MHz, the looped MOSI value settles many 100 MHz clocks before
    // its sampling edge. A two-flop input synchronizer is suitable for
    // this deliberately slow loopback, not general-purpose SPI timing.
    (* ASYNC_REG = "TRUE" *) reg [1:0] miso_sync;
    always @(posedge clk) begin
        if (rst) miso_sync <= 2'b00;
        else miso_sync <= {miso_sync[0], spi_miso};
    end

    localparam [1:0] ISSUE = 2'd0, WAIT_RSP = 2'd1,
                     PASSED = 2'd2, FAILED = 2'd3;
    reg [1:0] state;
    reg [2:0] checked;
    reg [10:0] watchdog;
    reg timed_out;
    reg [26:0] heartbeat;

    reg [7:0] test_word;
    reg [1:0] test_cs;
    always @* begin
        case (checked)
            3'd0: begin test_word=8'ha5; test_cs=2'd0; end
            3'd1: begin test_word=8'h3c; test_cs=2'd1; end
            3'd2: begin test_word=8'h96; test_cs=2'd2; end
            3'd3: begin test_word=8'h00; test_cs=2'd0; end
            3'd4: begin test_word=8'hff; test_cs=2'd1; end
            3'd5: begin test_word=8'h69; test_cs=2'd2; end
            default: begin test_word=8'h00; test_cs=2'd3; end
        endcase
    end

    wire cmd_ready, rsp_valid, rsp_error;
    wire [7:0] rsp_rx;
    spi_master #(.WORD_BITS(8), .CLK_DIV(50), .CS_COUNT(3)) dut (
        .clk(clk), .rst(rst),
        .cmd_valid(state == ISSUE), .cmd_ready(cmd_ready),
        .cmd_tx(test_word), .cmd_cs(test_cs),
        .rsp_valid(rsp_valid), .rsp_ready(state == WAIT_RSP),
        .rsp_rx(rsp_rx), .rsp_error(rsp_error),
        .sck(spi_sck), .mosi(spi_mosi), .miso(miso_sync[1]), .cs_n(spi_cs_n)
    );

    always @(posedge clk) begin
        if (rst) begin
            state <= ISSUE;
            checked <= 0;
            watchdog <= 0;
            timed_out <= 0;
            heartbeat <= 0;
        end else begin
            heartbeat <= heartbeat + 1'b1;
            if (state == ISSUE || state == WAIT_RSP) begin
                if (watchdog == 11'd2047) begin
                    state <= FAILED;
                    timed_out <= 1'b1;
                end else begin
                    watchdog <= watchdog + 1'b1;
                    if (state == ISSUE && cmd_ready) begin
                        state <= WAIT_RSP;
                    end else if (state == WAIT_RSP && rsp_valid) begin
                        // Fail closed in four-state simulation. Error/zero
                        // are required for the seventh (illegal-CS) command.
                        if (rsp_error !== (test_cs == 2'd3) ||
                            rsp_rx !== test_word || spi_cs_n !== 3'b111 ||
                            spi_sck !== 1'b0 || spi_mosi !== 1'b0) begin
                            state <= FAILED;
                        end else begin
                            checked <= checked + 1'b1;
                            watchdog <= 0;
                            state <= (checked == 3'd6) ? PASSED : ISSUE;
                        end
                    end
                end
            end
        end
    end

    assign led = {state == PASSED, state == FAILED, timed_out,
                  (state == ISSUE || state == WAIT_RSP), heartbeat[26],
                  8'b0, checked};
endmodule
