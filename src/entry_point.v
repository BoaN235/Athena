`default_nettype none

module tt_um_athena_cpu (
    input wire [7:0] ui_in,
    output wire [7:0] uo_out,

    input wire [7:0] uio_in,
    output wire [7:0] uio_out,
    output wire [7:0] uio_oe,

    input wire ena,
    input wire clk,
    input wire rst_n
);

    reg rst_n_meta;
    reg rst_n_sync;

    reg [7:0] uo_out_q;

    wire spi_miso;
    wire spi_clk;
    wire spi_mosi;
    wire spi_cs_n;

    reg program_read_request;
    reg program_write_request;
    wire program_mem_done;
    wire [7:0] program_data_out;

    wire data_mem_done;
    wire [7:0] data_out;

    wire data_read_enable;
    wire data_write_enable;

    wire [11:0] program_address;
    wire [11:0] data_address;

    wire [7:0] command_data_output;

    wire [11:0] program_counter;

    wire [11:0] cmd_address;
    wire [7:0] result;
    wire result_valid;

    reg [15:0] value_mem;

    wire [1:0] command_counter;

    wire command_done;
    reg advance_program;
    wire new_program_address;

    wire loader_write_enable;

    wire jump_bool;

    reg ready_for_next;

    wire data_valid;
    wire download_done;
    wire input_received;
    wire input_ready;

    reg hold_command;
    reg fetching;

    reg [1:0] fetch_byte;
    reg [11:0] fetch_address;

    reg [31:0] command_mem;

    reg program_write_active;
    reg load_byte_done_q;

    reg [7:0] write_data_q;
    reg [11:0] load_address_q;

    assign spi_miso = uio_in[3];

    assign uio_out = {
        input_ready,
        2'b00,
        ready_for_next,
        1'b0,
        spi_cs_n,
        spi_mosi,
        spi_clk
    };

    assign uio_oe = 8'b10010111;

    assign data_valid = uio_in[6];
    assign input_received = uio_in[6];

    assign program_address =
        loader_write_enable ? load_address_q : fetch_address;

    assign uo_out = uo_out_q;

    always @(posedge clk) begin
        rst_n_meta <= rst_n;
        rst_n_sync <= rst_n_meta;
    end

    always @(posedge clk) begin
        if (!rst_n_sync) begin
            uo_out_q <= 8'd0;
        end else if (command_done && result_valid) begin
            uo_out_q <= result;
        end
    end

    always @(posedge clk) begin
        if (!rst_n_sync) begin
            value_mem <= 16'd0;
        end else if (data_mem_done && data_read_enable) begin
            if (command_counter == 2'd0)
                value_mem[7:0] <= data_out;
            else if (command_counter == 2'd1)
                value_mem[15:8] <= data_out;
        end
    end

    always @(posedge clk) begin
        if (!rst_n_sync) begin
            hold_command <= 1'b1;
            fetching <= 1'b0;

            fetch_byte <= 2'd0;
            fetch_address <= 12'd0;

            advance_program <= 1'b0;

            command_mem <= 32'd0;

            program_read_request <= 1'b0;
            program_write_request <= 1'b0;

            program_write_active <= 1'b0;

            write_data_q <= 8'd0;
            load_address_q <= 12'd0;

            load_byte_done_q <= 1'b0;

            ready_for_next <= 1'b1;
        end else begin
            program_read_request <= 1'b0;
            program_write_request <= 1'b0;
            advance_program <= 1'b0;
            load_byte_done_q <= 1'b0;

            if (loader_write_enable) begin
                if (program_write_active && program_mem_done) begin
                    program_write_active <= 1'b0;
                    load_byte_done_q <= 1'b1;
                end else if (load_byte_done_q) begin
                    ready_for_next <= 1'b1;
                end else if (!program_write_active &&
                             ready_for_next &&
                             data_valid &&
                             !download_done) begin
                    write_data_q <= ui_in;
                    load_address_q <= program_counter;

                    program_write_active <= 1'b1;
                    program_write_request <= 1'b1;

                    ready_for_next <= 1'b0;
                end
            end else begin
                ready_for_next <= 1'b1;

                if (command_done && !fetching) begin
                    advance_program <= 1'b1;
                    hold_command <= 1'b1;
                end

                if (!fetching && new_program_address) begin
                    fetching <= 1'b1;
                    hold_command <= 1'b1;

                    fetch_byte <= 2'd0;
                    fetch_address <= program_counter;

                    program_read_request <= 1'b1;
                end else if (fetching && program_mem_done) begin
                    case (fetch_byte)
                        2'd0: begin
                            command_mem[7:0] <= program_data_out;
                            hold_command <= 1'b1;
                            fetch_byte <= 2'd1;
                            fetch_address <= fetch_address + 12'd1;
                            program_read_request <= 1'b1;
                        end

                        2'd1: begin
                            command_mem[15:8] <= program_data_out;
                            fetch_byte <= 2'd2;
                            fetch_address <= fetch_address + 12'd1;
                            hold_command <= 1'b1;
                            program_read_request <= 1'b1;
                        end

                        2'd2: begin
                            command_mem[23:16] <= program_data_out;
                            fetch_byte <= 2'd3;
                            fetch_address <= fetch_address + 12'd1;
                            program_read_request <= 1'b1;
                        end

                        2'd3: begin
                            command_mem[31:24] <= program_data_out;
                            fetching <= 1'b0;
                            hold_command <= 1'b0;
                        end

                        default: begin
                            fetch_byte <= 2'd0;
                        end
                    endcase
                end
            end
        end
    end

`ifdef SYNTH

    reg [7:0] fpga_program [0:4095];
    reg [7:0] fpga_data [0:4095];

    assign download_done = uio_in[5];

    initial begin
        $readmemh("code.hex", fpga_program);
    end

    reg [7:0] fpga_program_q;
    reg [7:0] fpga_data_q;

    reg fpga_program_done_q;
    reg fpga_data_done_q;

    always @(posedge clk) begin
        if (!rst_n_sync) begin
            fpga_program_q <= 8'd0;
            fpga_data_q <= 8'd0;

            fpga_program_done_q <= 1'b0;
            fpga_data_done_q <= 1'b0;
        end else begin
            fpga_program_done_q <=
                program_read_request | program_write_request;

            fpga_data_done_q <=
                (data_read_enable | data_write_enable) &&
                !fpga_data_done_q;

            if (program_write_request) begin
                fpga_program[program_address] <= write_data_q;
            end else if (program_read_request) begin
                fpga_program_q <= fpga_program[program_address];
            end

            if (data_write_enable) begin
                fpga_data[data_address] <= command_data_output;
            end else if (data_read_enable) begin
                fpga_data_q <= fpga_data[data_address];
            end
        end
    end

    assign program_data_out = fpga_program_q;
    assign data_out = fpga_data_q;
    assign program_mem_done = fpga_program_done_q;
    assign data_mem_done = fpga_data_done_q;

`else

    assign download_done = uio_in[5];

    spi_sram_master sram_master (
        .clk(clk),
        .rst_n(rst_n_sync),

        .program_read_request(program_read_request),
        .program_write_request(program_write_request),
        .program_address(program_address),
        .program_write_data(write_data_q),
        .program_data_out(program_data_out),
        .program_done(program_mem_done),

        .data_read_request(data_read_enable),
        .data_write_request(data_write_enable),
        .data_address(data_address),
        .data_write_data(command_data_output),
        .data_out(data_out),
        .data_done(data_mem_done),

        .spi_miso(spi_miso),
        .spi_clk(spi_clk),
        .spi_mosi(spi_mosi),
        .spi_cs_n(spi_cs_n)
    );

`endif

    command_block command (
        .clk(clk),
        .reset(~rst_n_sync),
        .hold_command(hold_command),
        .command_mem(command_mem),
        .value_mem(value_mem),
        .input_value(ui_in),
        .input_received(input_received),
        .input_ready(input_ready),
        .jump_bool(jump_bool),
        .cmd_address(cmd_address),
        .write_enable(data_write_enable),
        .read_enable(data_read_enable),
        .data_address(data_address),
        .data_output(command_data_output),
        .data_mem_done(data_mem_done),
        .result(result),
        .result_valid(result_valid),
        .command_done(command_done),
        .output_counter(command_counter)
    );

    program_block programs (
        .clk(clk),
        .reset(~rst_n_sync),
        .advance(advance_program),
        .cmd_address(cmd_address),
        .jump_bool(jump_bool),
        .load_byte_done(load_byte_done_q),
        .download_done(download_done),
        .write_enable(loader_write_enable),
        .program_counter(program_counter),
        .new_program_address(new_program_address)
    );

endmodule

`default_nettype wire
