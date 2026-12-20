`timescale 1ns/1ps
module spi_master_tb;
    parameter integer WORD_BITS = 8;
    parameter integer CLK_DIV = 4;
    parameter integer CS_COUNT = 3;
    localparam integer CS_BITS = CS_COUNT <= 1 ? 1 : $clog2(CS_COUNT);
    localparam [CS_COUNT-1:0] CS_IDLE = {CS_COUNT{1'b1}};

    reg clk=0, rst=1, cmd_valid=0, rsp_ready=0, miso=0;
    always #5 clk=~clk;
    reg [WORD_BITS-1:0] cmd_tx=0;
    reg [CS_BITS-1:0] cmd_cs=0;
    wire cmd_ready, rsp_valid, rsp_error, sck, mosi;
    wire [WORD_BITS-1:0] rsp_rx;
    wire [CS_COUNT-1:0] cs_n;
    spi_master #(.WORD_BITS(WORD_BITS), .CLK_DIV(CLK_DIV), .CS_COUNT(CS_COUNT))
        dut(clk,rst,cmd_valid,cmd_ready,cmd_tx,cmd_cs,rsp_valid,rsp_ready,
            rsp_rx,rsp_error,sck,mosi,miso,cs_n);

    integer completed=0, invalid=0, reset_cases=0, checked_edges=0;
    reg [31:0] prng=32'h590d1215;

    function automatic [31:0] next_random(input [31:0] old);
        reg [31:0] v;
        begin
            v=old^(old<<13);
            v=v^(v>>17);
            next_random=v^(v<<5);
        end
    endfunction

    task automatic tick;
        @(posedge clk); #1;
    endtask

    task automatic check_bus(input [CS_COUNT-1:0] cs,
                             input expected_clock, input expected_mosi);
        begin
            if (cs_n!==cs || sck!==expected_clock || mosi!==expected_mosi)
                $fatal(1,"SPI bus mismatch at time %0t: CS=%b SCK=%b MOSI=%b expected %b/%b/%b",
                    $time,cs_n,sck,mosi,cs,expected_clock,expected_mosi);
            if (cmd_ready!==1'b0 || rsp_valid!==1'b0)
                $fatal(1,"Unexpected command readiness or response mid-word");
        end
    endtask

    task automatic issue(input [WORD_BITS-1:0] tx, input integer chip);
        begin
            @(negedge clk);
            if(cmd_ready!==1'b1) $fatal(1,"Command unexpectedly blocked");
            cmd_valid=1;
            cmd_tx=tx;
            cmd_cs=CS_BITS'(chip);
            tick();
            // Inputs may change after the accepted transfer.
            cmd_valid=0;
            cmd_tx=~tx;
            cmd_cs=~CS_BITS'(chip);
        end
    endtask

    // Starts after the command has been accepted. Checks every system clock,
    // including setup, alternating edges, final hold, one-hot CS and MOSI.
    task automatic expect_word(input [WORD_BITS-1:0] tx,
                               input [WORD_BITS-1:0] rx,
                               input integer chip);
        integer b, n;
        reg [CS_COUNT-1:0] selected;
        begin
            selected=~(CS_COUNT'(1)<<chip);
            check_bus(selected,0,tx[WORD_BITS-1]);
            for(b=WORD_BITS-1;b>=0;b=b-1) begin
                miso=rx[b];
                for(n=1;n<=CLK_DIV;n=n+1) begin
                    tick();
                    check_bus(selected,n==CLK_DIV,tx[b]);
                end
                checked_edges=checked_edges+1;
                // Deliberately change MISO after the sample edge. A master
                // sampling the trailing edge instead would capture the wrong bit.
                miso=~rx[b];
                for(n=1;n<=CLK_DIV;n=n+1) begin
                    tick();
                    if (n==CLK_DIV && b>0)
                        check_bus(selected,0,tx[b-1]);
                    else
                        check_bus(selected,n!=CLK_DIV,tx[b]);
                end
                checked_edges=checked_edges+1;
            end
            for(n=1;n<CLK_DIV;n=n+1) begin
                tick();
                check_bus(selected,0,tx[0]);
            end
            tick();
            if (cs_n!==CS_IDLE || sck!==1'b0 || mosi!==1'b0 ||
                rsp_valid!==1'b1 || rsp_error!==1'b0 || rsp_rx!==rx ||
                cmd_ready!==1'b0)
                $fatal(1,"Response mismatch: got %h expected %h",rsp_rx,rx);
            completed=completed+1;
        end
    endtask

    task automatic hold_response(input [WORD_BITS-1:0] rx, input err, input integer cycles);
        integer n;
        begin
            for(n=0;n<cycles;n=n+1) begin
                tick();
                if(rsp_valid!==1'b1 || rsp_error!==err || rsp_rx!==rx ||
                   cmd_ready!==1'b0 || cs_n!==CS_IDLE || sck!==1'b0)
                    $fatal(1,"Response was modified, or new transaction started, while stalled");
            end
        end
    endtask

    task automatic retire;
        begin
            @(negedge clk);
            rsp_ready=1;
            tick();
            if(rsp_valid!==1'b0 || cmd_ready!==1'b1 || cs_n!==CS_IDLE)
                $fatal(1,"Response did not retire exactly once");
            rsp_ready=0;
        end
    endtask

    task automatic transact(input [WORD_BITS-1:0] tx,
                            input [WORD_BITS-1:0] rx,
                            input integer chip,
                            input integer stalls);
        begin
            issue(tx,chip);
            expect_word(tx,rx,chip);
            hold_response(rx,0,stalls);
            retire();
        end
    endtask

    task automatic reset_now;
        begin
            @(negedge clk);
            rst=1;
            cmd_valid=1;
            rsp_ready=1;
            #1;
            if(cmd_ready!==1'b0 || rsp_valid!==1'b0)
                $fatal(1,"Reset must mask both handshakes");
            tick();
            if(cs_n!==CS_IDLE || sck!==1'b0 || mosi!==1'b0 ||
               rsp_valid!==1'b0 || rsp_error!==1'b0 || rsp_rx!==0)
                $fatal(1,"Reset did not clear SPI and response outputs");
            @(negedge clk); rst=0; cmd_valid=0; rsp_ready=0;
            tick();
            if(cmd_ready!==1'b1 || rsp_valid!==1'b0 || cs_n!==CS_IDLE)
                $fatal(1,"Unexpected output after reset");
            reset_cases=reset_cases+1;
        end
    endtask

    integer i, chip;
    reg [WORD_BITS-1:0] tx, rx;
    initial begin
        if($test$plusargs("vcd")) begin
            $dumpfile("build/spi_master.vcd");
            $dumpvars(0,spi_master_tb);
        end
        repeat(2) tick();
        reset_now();
        for(chip=0;chip<CS_COUNT;chip=chip+1) begin
            transact('0,'1,chip,0);
            transact('1,'0,chip,3);
            transact(WORD_BITS'(32'haaaaaaaa),WORD_BITS'(32'h55555555),chip,7);
        end
        for(i=0;i<128;i=i+1) begin
            prng=next_random(prng); tx=WORD_BITS'(prng);
            prng=next_random(prng); rx=WORD_BITS'(prng);
            transact(tx,rx,i%CS_COUNT,i%9);
        end

        // Hold a new command across an occupied response slot. It must not
        // start before the old response retires and must then be accepted.
        issue('1,0);
        expect_word('1,'1,0);
        @(negedge clk);
        cmd_valid=1; cmd_tx='0; cmd_cs=0;
        hold_response('1,0,5);
        @(negedge clk); rsp_ready=1;
        tick();
        if(cmd_ready!==1'b1 || rsp_valid!==1'b0) $fatal(1,"Blocked command never became ready");
        tick();
        cmd_valid=0; rsp_ready=0;
        expect_word('0,'0,0);
        retire();

        // A receiver that is already ready must observe the response for a
        // complete handshake edge; it cannot disappear in its creation cycle.
        rsp_ready=1;
        issue('1,0);
        expect_word('1,'0,0);
        tick();
        if(rsp_valid!==1'b0 || cmd_ready!==1'b1) $fatal(1,"Ready response did not retire");
        rsp_ready=0;

        // Invalid CS codes must produce an error without changing the pins.
        for(chip=CS_COUNT;chip<(1<<CS_BITS);chip=chip+1) begin
            issue('1,chip);
            if(cs_n!==CS_IDLE || sck!==1'b0 || mosi!==1'b0)
                $fatal(1,"Invalid command drove SPI bus");
            if(rsp_valid!==1'b1 || rsp_error!==1'b1 || rsp_rx!==0)
                $fatal(1,"Invalid command failed to produce error response");
            hold_response('0,1,4);
            retire();
            invalid=invalid+1;
        end

        // Abort before the first edge, while clock is high, during the
        // post-clock hold, and discard a queued response on reset.
        issue('1,0);
        reset_now();
        issue('1,0);
        repeat(CLK_DIV) tick();
        if(sck!==1'b1) $fatal(1,"Expected active clock before reset");
        reset_now();
        issue('1,0);
        repeat(2*WORD_BITS*CLK_DIV) tick();
        if(sck!==1'b0 || cs_n===CS_IDLE || rsp_valid!==1'b0)
            $fatal(1,"Expected post-clock chip-select hold before reset");
        reset_now();
        issue('1,0);
        expect_word('1,'1,0);
        reset_now();
        transact('0,'1,0,2);
        $display("PASS WORD_BITS=%0d CLK_DIV=%0d CS_COUNT=%0d completed=%0d invalid_cs=%0d reset_cases=%0d checked_spi_edges=%0d",
            WORD_BITS,CLK_DIV,CS_COUNT,completed,invalid,reset_cases,checked_edges);
        $finish;
    end

    initial begin
        #100000000;
        $fatal(1,"Testbench watchdog expired");
    end
endmodule
