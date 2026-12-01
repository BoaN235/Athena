`default_nettype none

module spi_sram_master (
    input wire clk,
    input wire rst_n,

    input wire program_read_request,
    input wire program_write_request,

    input wire [11:0] program_address,
    input wire [7:0] program_write_data,

    output reg [7:0] program_data_out,
    output reg program_done,

    input wire data_read_request,
    input wire data_write_request,

    input wire [11:0] data_address,
    input wire [7:0] data_write_data,

    output reg [7:0] data_out,
    output reg data_done,

    input wire spi_miso,

    output reg spi_clk,
    output reg spi_mosi,
    output reg spi_cs_n
);

    localparam [7:0] CMD_WRITE = 8'h02;
    localparam [7:0] CMD_READ = 8'h03;

    localparam [15:0] DATA_BASE_ADDRESS = 16'h1000;

    localparam [1:0] ST_IDLE = 2'd0;
    localparam [1:0] ST_SHIFT = 2'd1;
    localparam [1:0] ST_DONE = 2'd2;
    localparam [1:0] ST_RECOVER = 2'd3;

    reg [1:0] state;

    reg program_read_pending;
    reg program_write_pending;

    wire want_program_read =
        program_read_request | program_read_pending;

    wire want_program_write =
        program_write_request | program_write_pending;

    reg transaction_program;
    reg transaction_write;

    reg [31:0] tx_shift;
    reg [7:0] rx_shift;

    reg [5:0] bit_count;
    reg [2:0] clk_div;

    wire [15:0] program_sram_address =
        {4'd0, program_address};

    wire [15:0] data_sram_address =
        DATA_BASE_ADDRESS + {4'd0, data_address};

    always @(posedge clk) begin
        if (!rst_n) begin
            state <= ST_IDLE;

            spi_clk <= 1'b0;
            spi_mosi <= 1'b0;
            spi_cs_n <= 1'b1;

            tx_shift <= 32'd0;
            rx_shift <= 8'd0;

            bit_count <= 6'd0;
            clk_div <= 3'd0;

            transaction_program <= 1'b0;
            transaction_write <= 1'b0;

            program_data_out <= 8'd0;
            data_out <= 8'd0;

            program_done <= 1'b0;
            data_done <= 1'b0;

            program_read_pending <= 1'b0;
            program_write_pending <= 1'b0;
        end else begin
            program_done <= 1'b0;
            data_done <= 1'b0;

            if (program_read_request)
                program_read_pending <= 1'b1;

            if (program_write_request)
                program_write_pending <= 1'b1;

            case (state)
                ST_IDLE: begin
                    spi_clk <= 1'b0;
                    spi_cs_n <= 1'b1;
                    spi_mosi <= 1'b0;

                    clk_div <= 3'd0;
                    bit_count <= 6'd0;
                    rx_shift <= 8'd0;

                    if (want_program_write) begin
                        program_write_pending <= 1'b0;

                        transaction_program <= 1'b1;
                        transaction_write <= 1'b1;

                        tx_shift <= {
                            CMD_WRITE,
                            program_sram_address,
                            program_write_data
                        };

                        bit_count <= 6'd0;
                        spi_cs_n <= 1'b0;
                        spi_mosi <= CMD_WRITE[7];

                        state <= ST_SHIFT;
                    end else if (want_program_read) begin
                        program_read_pending <= 1'b0;

                        transaction_program <= 1'b1;
                        transaction_write <= 1'b0;

                        tx_shift <= {
                            CMD_READ,
                            program_sram_address,
                            8'h00
                        };

                        bit_count <= 6'd0;
                        spi_cs_n <= 1'b0;
                        spi_mosi <= CMD_READ[7];

                        state <= ST_SHIFT;
                    end else if (data_write_request) begin
                        transaction_program <= 1'b0;
                        transaction_write <= 1'b1;

                        tx_shift <= {
                            CMD_WRITE,
                            data_sram_address,
                            data_write_data
                        };

                        bit_count <= 6'd0;
                        spi_cs_n <= 1'b0;
                        spi_mosi <= CMD_WRITE[7];

                        state <= ST_SHIFT;
                    end else if (data_read_request) begin
                        transaction_program <= 1'b0;
                        transaction_write <= 1'b0;

                        tx_shift <= {
                            CMD_READ,
                            data_sram_address,
                            8'h00
                        };

                        bit_count <= 6'd0;
                        spi_cs_n <= 1'b0;
                        spi_mosi <= CMD_READ[7];

                        state <= ST_SHIFT;
                    end
                end

                ST_SHIFT: begin
                    if (clk_div == 3'd7) begin
                        clk_div <= 3'd0;

                        if (spi_clk == 1'b0) begin
                            spi_clk <= 1'b1;

                            if (!transaction_write &&
                                (bit_count >= 6'd24)) begin
                                rx_shift <= {
                                    rx_shift[6:0],
                                    spi_miso
                                };
                            end
                        end else begin
                            spi_clk <= 1'b0;

                            if (bit_count == 6'd31) begin
                                spi_mosi <= 1'b0;
                                state <= ST_DONE;
                            end else begin
                                bit_count <= bit_count + 1'b1;

                                tx_shift <= {
                                    tx_shift[30:0],
                                    1'b0
                                };

                                spi_mosi <= tx_shift[30];
                            end
                        end
                    end else begin
                        clk_div <= clk_div + 1'b1;
                    end
                end

                ST_DONE: begin
                    spi_clk <= 1'b0;
                    spi_cs_n <= 1'b1;
                    spi_mosi <= 1'b0;

                    if (!transaction_write) begin
                        if (transaction_program)
                            program_data_out <= rx_shift;
                        else
                            data_out <= rx_shift;
                    end

                    if (transaction_program)
                        program_done <= 1'b1;
                    else
                        data_done <= 1'b1;

                    state <= ST_RECOVER;
                end

                ST_RECOVER: begin
                    spi_clk <= 1'b0;
                    spi_cs_n <= 1'b1;
                    spi_mosi <= 1'b0;

                    state <= ST_IDLE;
                end

                default: begin
                    state <= ST_IDLE;
                    spi_clk <= 1'b0;
                    spi_cs_n <= 1'b1;
                    spi_mosi <= 1'b0;
                end
            endcase
        end
    end

endmodule

`default_nettype wire