`timescale 1ns/1ps
module basys3_spi_loopback_tb;
    reg clk=0, btnC=0;
    always #5 clk = ~clk;
    wire mosi, sck;
    wire [2:0] cs_n;
    wire [15:0] led;
    reg wire_connected=1;
    reg stuck_value=0;
    wire miso = wire_connected ? mosi : stuck_value;
    basys3_spi_loopback top (
        .clk(clk), .btnC(btnC), .spi_miso(miso), .spi_mosi(mosi),
        .spi_sck(sck), .spi_cs_n(cs_n), .led(led)
    );

    // Independent pin-level checks for the physical 100 MHz clock and divider
    // 50: 8 rising edges, 8 falling edges, 50-cycle post-word select hold.
    task automatic frame(input [2:0] expected_cs, input [7:0] word_data);
        integer age, bit_number;
        reg expected_sck;
        begin
            while (cs_n === 3'b111) @(negedge clk);
            for (age=0; age<850; age=age+1) begin
                expected_sck = age < 800 && ((age/50)%2 == 1);
                bit_number = (age < 800) ? 7 - age/100 : 0;
                if (cs_n !== expected_cs || sck !== expected_sck ||
                    mosi !== word_data[bit_number])
                    $fatal(1, "frame pin mismatch age=%0d cs=%b expected=%b sck=%b expected=%b MOSI=%b expected=%b",
                        age,cs_n,expected_cs,sck,expected_sck,mosi,word_data[bit_number]);
                @(negedge clk);
            end
            if (cs_n !== 3'b111 || sck !== 0 || mosi !== 0)
                $fatal(1, "bus did not return to idle after frame");
        end
    endtask

    task automatic push_reset;
        begin
            @(negedge clk); btnC=1;
            repeat (4) @(negedge clk);
            if (cs_n !== 3'b111 || sck !== 0 || mosi !== 0 ||
                led[15:13] !== 0 || led[2:0] !== 0)
                $fatal(1, "reset did not clear transaction/status");
            btnC=0;
        end
    endtask

    task automatic good_run;
        begin
            frame(3'b110,8'ha5);
            frame(3'b101,8'h3c);
            frame(3'b011,8'h96);
            frame(3'b110,8'h00);
            frame(3'b101,8'hff);
            frame(3'b011,8'h69);
            // Seventh command has illegal CS; no serial activity allowed.
            repeat (20) begin
                @(negedge clk);
                if (cs_n !== 3'b111 || sck !== 0 || mosi !== 0)
                    $fatal(1, "invalid selector activated bus");
            end
            if (led[15:12] !== 4'b1000 || led[2:0] !== 3'd7)
                $fatal(1, "missing sticky PASS or seven accepted responses");
        end
    endtask

    task automatic bad_run(input stuck);
        begin
            wire_connected=0; stuck_value=stuck;
            push_reset();
            repeat (1000) @(negedge clk);
            if (led[15:12] !== 4'b0100 || led[2:0] !== 0)
                $fatal(1, "constant MISO=%b failed to be rejected",stuck);
            repeat (50) @(negedge clk);
            if (led[15:12] !== 4'b0100)
                $fatal(1, "FAIL not sticky");
        end
    endtask

    initial begin
        // Start from power-on initialization without pressing the button.
        repeat (2) @(negedge clk);
        good_run();
        bad_run(0);
        bad_run(1);
        wire_connected=1;
        // Negative control: artificially block response. This is a simulation
        // fault injection, not an input available on the physical board.
        push_reset();
        force top.rsp_valid=1'b0;
        repeat (2100) @(negedge clk);
        if (led[15:12] !== 4'b0110)
            $fatal(1, "watchdog failed");
        release top.rsp_valid;
        push_reset();
        // Abort the first frame while CS is low and recover using the button.
        repeat (100) @(negedge clk);
        if (cs_n !== 3'b110) $fatal(1, "expected active frame before reset");
        push_reset();
        good_run();
        $display("PASS Basys 3 SPI loopback: 12 pin-scored frames, 2 invalid selectors, stuck-low/high rejection, watchdog, reset recovery");
        $finish;
    end
    initial begin
        #500000;
        $fatal(1, "testbench global timeout");
    end
endmodule
