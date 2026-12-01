`timescale 1ns/1ps
`default_nettype none

module tb;

    reg clk;
    reg rst_n;
    reg ena;

    reg [7:0] ui_in;
    reg [7:0] uio_drive;

    wire [7:0] uo_out;
    wire [7:0] uio_out;
    wire [7:0] uio_oe;
    wire [7:0] uio_in;

    wire spi_miso;

    integer cycles;

    // SPI MISO is bit 3.
    // Ready-for-next is output bit 4; like a real pad, uio_in[4]
    // reads back what the chip drives.
    // Download-done is bit 5.
    // Data-valid is bit 6.
    assign uio_in = {
        uio_drive[7:6],
        uio_drive[5],
        uio_out[4],
        spi_miso,
        uio_drive[2:0]
    };

    // Clock: 20 MHz.
    initial clk = 1'b0;
    always #25 clk = ~clk;

    // CPU under test.
    tt_um_athena_cpu dut (
        .ui_in(ui_in),
        .uo_out(uo_out),

        .uio_in(uio_in),
        .uio_out(uio_out),
        .uio_oe(uio_oe),

        .ena(ena),
        .clk(clk),
        .rst_n(rst_n)
    );

    // External SPI SRAM.
    spi_sram_model sram (
        .spi_clk(uio_out[0]),
        .spi_mosi(uio_out[1]),
        .spi_cs_n(uio_out[2]),
        .spi_miso(spi_miso)
    );

    // Send one byte when the CPU says it is ready.
    task send_byte;
        input [7:0] value;
        begin
            // Wait until ready.
            while (uio_out[4] !== 1'b1)
                @(negedge clk);

            // Present the byte before the next rising edge.
            @(negedge clk);
            ui_in = value;
            uio_drive[6] = 1'b1;

            // CPU accepts the byte and lowers ready.
            wait (uio_out[4] === 1'b0);
            @(negedge clk);
            uio_drive[6] = 1'b0;

            // Wait for the SPI SRAM write to finish.
            wait (uio_out[4] === 1'b1);

            $display(
                "[%0t] Downloaded byte: %02h",
                $time,
                value
            );
        end
    endtask

    initial begin
        $dumpfile("tb.vcd");
        $dumpvars(0, tb);

        clk = 1'b0;
        rst_n = 1'b0;
        ena = 1'b1;

        ui_in = 8'h00;
        uio_drive = 8'h00;

        // Hold reset for several clock cycles.
        repeat (10) @(negedge clk);
        rst_n = 1'b1;

        // Allow reset synchronizer to release.
        repeat (5) @(negedge clk);

        $display("");
        $display("====================================");
        $display(" Starting program download");
        $display("====================================");

        // Instruction 1:
        // Write 7 to data address 0.
        send_byte(8'h03);
        send_byte(8'h00);
        send_byte(8'h07);
        send_byte(8'h00);

        // Instruction 2:
        // Write 9 to data address 1.
        send_byte(8'h13);
        send_byte(8'h00);
        send_byte(8'h09);
        send_byte(8'h00);

        // Instruction 3:
        // Add data address 0 and data address 1.
        send_byte(8'h05);
        send_byte(8'h00);
        send_byte(8'h01);
        send_byte(8'h00);

        $display("");
        $display("====================================");
        $display(" Download complete");
        $display("====================================");

        // Tell the CPU there are no more program bytes.
        @(negedge clk);
        uio_drive[5] = 1'b1;

        @(negedge clk);
        uio_drive[5] = 1'b0;

        // Wait for execution.
        $display("Waiting for CPU execution...");

        cycles = 0;

        while (uo_out !== 8'h10 && cycles < 2000000) begin
            @(negedge clk);
            cycles = cycles + 1;
        end

        $display("");
        $display("====================================");

        if (uo_out === 8'h10) begin
            $display("PASS: CPU output = %02h", uo_out);
            $display("Expected result: 16");
            $display("Cycles waited: %0d", cycles);
        end else begin
            $display("FAIL: CPU output = %02h", uo_out);
            $display("Expected result: 10");
            $display("Timed out after %0d cycles", cycles);
        end

        $display("====================================");

        $finish;
    end

endmodule

`default_nettype wire