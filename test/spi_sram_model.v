`timescale 1ns/1ps
`default_nettype none

module spi_sram_model (
    input wire spi_clk,
    input wire spi_mosi,
    input wire spi_cs_n,
    output reg spi_miso
);

    reg [7:0] mem [0:65535];

    reg [23:0] header_shift;
    reg [7:0] write_shift;

    reg [7:0] opcode;
    reg [15:0] address;

    integer bit_count;
    integer i;

    initial begin
        spi_miso = 1'b0;
        header_shift = 24'd0;
        write_shift = 8'd0;
        opcode = 8'd0;
        address = 16'd0;
        bit_count = 0;

        for (i = 0; i < 65536; i = i + 1)
            mem[i] = 8'd0;
    end

    // Start of an SPI transaction.
    always @(negedge spi_cs_n) begin
        bit_count = 0;
        header_shift = 24'd0;
        write_shift = 8'd0;
        opcode = 8'd0;
        address = 16'd0;
        spi_miso = 1'b0;
    end

    // Sample MOSI on rising SPI clock edges.
    always @(posedge spi_clk) begin
        if (!spi_cs_n) begin

            if (bit_count < 24) begin
                header_shift = {
                    header_shift[22:0],
                    spi_mosi
                };

                if (bit_count == 23) begin
                    opcode = header_shift[23:16];
                    address = header_shift[15:0];
                end
            end

            else if (bit_count < 32) begin
                if (opcode == 8'h02) begin
                    write_shift = {
                        write_shift[6:0],
                        spi_mosi
                    };

                    if (bit_count == 31)
                        mem[address] = {
                            write_shift[6:0],
                            spi_mosi
                        };
                end
            end

            bit_count = bit_count + 1;
        end
    end

    // Present read data before the CPU samples each rising edge.
    always @(negedge spi_clk) begin
        if (!spi_cs_n && opcode == 8'h03 &&
            bit_count >= 24 && bit_count < 32) begin

            spi_miso = mem[address][7 - (bit_count - 24)];
        end else begin
            spi_miso = 1'b0;
        end
    end

endmodule

`default_nettype wire