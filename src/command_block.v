`default_nettype none

module command_block (
    input wire clk,
    input wire reset,
    input wire hold_command,
    input wire data_mem_done,

    input wire [31:0] command_mem,
    input wire [15:0] value_mem,
    input wire [7:0] input_value,
    input wire input_received,

    output wire input_ready,
    output reg jump_bool,
    output reg write_enable,
    output reg read_enable,
    output reg [11:0] data_address,
    output reg [11:0] cmd_address,
    output reg [7:0] data_output,
    output reg [7:0] result,
    output wire result_valid,
    output reg command_done,
    output reg [1:0] output_counter
);

    reg [7:0] prev;

    wire read_active;
    wire save_active;
    wire write_active;
    wire copy_active;
    wire math_active;
    wire logic_active;
    wire shift_active;
    wire if_active;
    wire jump_active;
    wire input_active;
    wire wait_active;

    assign read_active = !hold_command && (command_mem[3:0] == 4'd1);
    assign save_active = !hold_command && (command_mem[3:0] == 4'd2);
    assign write_active = !hold_command && (command_mem[3:0] == 4'd3);
    assign copy_active = !hold_command && (command_mem[3:0] == 4'd4);
    assign math_active = !hold_command && (command_mem[3:0] == 4'd5);
    assign logic_active = !hold_command && (command_mem[3:0] == 4'd6);
    assign shift_active = !hold_command && (command_mem[3:0] == 4'd7);
    assign if_active = !hold_command && (command_mem[3:0] == 4'd8);
    assign jump_active = !hold_command && (command_mem[3:0] == 4'd9);
    assign input_active = !hold_command && (command_mem[3:0] == 4'd10);
    assign wait_active = !hold_command && (command_mem[3:0] >= 4'd11);

    assign result_valid =
        ((command_mem[3:0] >= 4'd1) &&
         (command_mem[3:0] <= 4'd7)) ||
        (command_mem[3:0] == 4'd10);

    wire read_re;
    wire save_we;
    wire write_we;
    wire copy_we;
    wire copy_re;
    wire math_re;
    wire logic_re;
    wire shift_re;

    wire [7:0] read_result;
    wire [7:0] save_result;
    wire [7:0] write_result;
    wire [7:0] copy_result;
    wire [7:0] math_result;
    wire [7:0] logic_result;
    wire [7:0] shift_result;
    wire [7:0] input_result;
    wire input_ready_internal;

    wire [11:0] read_data_address;
    wire [11:0] save_data_address;
    wire [11:0] write_data_address;
    wire [11:0] copy_data_address;
    wire [11:0] math_data_address;
    wire [11:0] logic_data_address;
    wire [11:0] shift_data_address;

    wire [11:0] if_cmd_address;
    wire [11:0] jump_cmd_address;

    wire if_done;
    wire jump_done;
    wire input_done;
    wire wait_done;
    wire read_done;
    wire save_done;
    wire write_done;
    wire copy_done;
    wire math_done;
    wire logic_done;
    wire shift_done;

    wire [1:0] read_counter;
    wire [1:0] save_counter;
    wire [1:0] write_counter;
    wire [1:0] copy_counter;
    wire [1:0] math_counter;
    wire [1:0] logic_counter;
    wire [1:0] shift_counter;
    wire [1:0] if_counter;
    wire [1:0] jump_counter;
    wire [1:0] input_counter;
    wire [1:0] wait_counter;

    command_read READ (
        .clk(clk),
        .reset(reset),
        .active(read_active),
        .data_mem_done(data_mem_done),
        .cmd(command_mem),
        .values(value_mem),
        .read_enable(read_re),
        .data_address(read_data_address),
        .result(read_result),
        .command_done(read_done),
        .output_counter(read_counter)
    );

    command_save SAVE (
        .clk(clk),
        .reset(reset),
        .active(save_active),
        .data_mem_done(data_mem_done),
        .cmd(command_mem),
        .prev(prev),
        .write_enable(save_we),
        .data_address(save_data_address),
        .result(save_result),
        .command_done(save_done),
        .output_counter(save_counter)
    );

    command_write WRITE (
        .clk(clk),
        .reset(reset),
        .active(write_active),
        .data_mem_done(data_mem_done),
        .cmd(command_mem),
        .write_enable(write_we),
        .data_address(write_data_address),
        .result(write_result),
        .command_done(write_done),
        .output_counter(write_counter)
    );

    command_copy COPY (
        .clk(clk),
        .reset(reset),
        .active(copy_active),
        .data_mem_done(data_mem_done),
        .cmd(command_mem),
        .values(value_mem),
        .write_enable(copy_we),
        .read_enable(copy_re),
        .data_address(copy_data_address),
        .result(copy_result),
        .command_done(copy_done),
        .output_counter(copy_counter)
    );

    command_math MATH (
        .clk(clk),
        .reset(reset),
        .active(math_active),
        .data_mem_done(data_mem_done),
        .cmd(command_mem),
        .values(value_mem),
        .read_enable(math_re),
        .data_address(math_data_address),
        .result(math_result),
        .command_done(math_done),
        .output_counter(math_counter)
    );

    command_logic LOGIC (
        .clk(clk),
        .reset(reset),
        .active(logic_active),
        .data_mem_done(data_mem_done),
        .cmd(command_mem),
        .values(value_mem),
        .read_enable(logic_re),
        .data_address(logic_data_address),
        .result(logic_result),
        .command_done(logic_done),
        .output_counter(logic_counter)
    );

    command_shift SHIFT (
        .clk(clk),
        .reset(reset),
        .active(shift_active),
        .data_mem_done(data_mem_done),
        .cmd(command_mem),
        .values(value_mem),
        .read_enable(shift_re),
        .data_address(shift_data_address),
        .result(shift_result),
        .command_done(shift_done),
        .output_counter(shift_counter)
    );

    command_if IF_COMMAND (
        .clk(clk),
        .reset(reset),
        .active(if_active),
        .cmd(command_mem),
        .prev(prev),
        .cmd_address(if_cmd_address),
        .command_done(if_done),
        .output_counter(if_counter)
    );

    command_jump JUMP (
        .clk(clk),
        .reset(reset),
        .active(jump_active),
        .cmd(command_mem),
        .cmd_address(jump_cmd_address),
        .command_done(jump_done),
        .output_counter(jump_counter)
    );

    command_input INPUT_COMMAND (
        .clk(clk),
        .reset(reset),
        .active(input_active),
        .input_value(input_value),
        .input_received(input_received),
        .input_ready(input_ready_internal),
        .result(input_result),
        .command_done(input_done),
        .output_counter(input_counter)
    );

    assign input_ready = input_ready_internal;

    command_wait WAIT_COMMAND (
        .clk(clk),
        .reset(reset),
        .active(wait_active),
        .command_done(wait_done),
        .output_counter(wait_counter)
    );

    always @(*) begin
        output_counter = 2'b00;

        case (command_mem[3:0])
            4'd1: output_counter = read_counter;
            4'd2: output_counter = save_counter;
            4'd3: output_counter = write_counter;
            4'd4: output_counter = copy_counter;
            4'd5: output_counter = math_counter;
            4'd6: output_counter = logic_counter;
            4'd7: output_counter = shift_counter;
            4'd8: output_counter = if_counter;
            4'd9: output_counter = jump_counter;
            4'd10: output_counter = input_counter;
            4'd11,
            4'd12,
            4'd13,
            4'd14,
            4'd15: output_counter = wait_counter;
            default: output_counter = 2'b00;
        endcase
    end

    always @(posedge clk) begin
        if (reset) begin
            prev <= 8'd0;
        end else if (read_active && read_done) begin
            prev <= read_result;
        end else if (write_active && write_done) begin
            prev <= write_result;
        end else if (copy_active && copy_done) begin
            prev <= copy_result;
        end else if (math_active && math_done) begin
            prev <= math_result;
        end else if (logic_active && logic_done) begin
            prev <= logic_result;
        end else if (shift_active && shift_done) begin
            prev <= shift_result;
        end else if (input_active && input_done) begin
            prev <= input_result;
        end
    end

    always @(*) begin
        jump_bool = 1'b0;
        write_enable = 1'b0;
        read_enable = 1'b0;
        data_address = 12'd0;
        cmd_address = 12'd0;
        data_output = 8'd0;
        result = 8'd0;
        command_done = 1'b0;

        case (command_mem[3:0])
            4'd1: begin
                read_enable = read_re;
                data_address = read_data_address;
                result = read_result;
                command_done = read_done;
            end

            4'd2: begin
                write_enable = save_we;
                data_address = save_data_address;
                data_output = prev;
                result = save_result;
                command_done = save_done;
            end

            4'd3: begin
                write_enable = write_we;
                data_address = write_data_address;
                data_output = write_result;
                result = write_result;
                command_done = write_done;
            end

            4'd4: begin
                write_enable = copy_we;
                read_enable = copy_re;
                data_address = copy_data_address;
                data_output = copy_result;
                result = copy_result;
                command_done = copy_done;
            end

            4'd5: begin
                read_enable = math_re;
                data_address = math_data_address;
                result = math_result;
                command_done = math_done;
            end

            4'd6: begin
                read_enable = logic_re;
                data_address = logic_data_address;
                result = logic_result;
                command_done = logic_done;
            end

            4'd7: begin
                read_enable = shift_re;
                data_address = shift_data_address;
                result = shift_result;
                command_done = shift_done;
            end

            4'd8: begin
                cmd_address = if_cmd_address;
                command_done = if_done;
                jump_bool = 1'b1;
            end

            4'd9: begin
                cmd_address = jump_cmd_address;
                command_done = jump_done;
                jump_bool = 1'b1;
            end

            4'd10: begin
                result = input_result;
                command_done = input_done;
            end

            4'd11,
            4'd12,
            4'd13,
            4'd14,
            4'd15: begin
                command_done = wait_done;
            end
        endcase
    end

endmodule

module command_read (
    input wire clk,
    input wire reset,
    input wire active,
    input wire data_mem_done,
    input wire [31:0] cmd,
    input wire [15:0] values,

    output reg read_enable,
    output reg [11:0] data_address,
    output reg [7:0] result,
    output reg command_done,
    output wire [1:0] output_counter
);

    reg [2:0] counter;

    assign output_counter =
        (counter <= 3'd1) ? 2'd0 :
        2'd2;

    always @(posedge clk) begin
        if (reset) begin
            counter <= 3'd0;
            read_enable <= 1'b0;
            data_address <= 12'd0;
            result <= 8'd0;
            command_done <= 1'b0;
        end else begin
            command_done <= 1'b0;

            if (!active) begin
                counter <= 3'd0;
                read_enable <= 1'b0;
            end else begin
                case (counter)
                    3'd0: begin
                        read_enable <= 1'b1;
                        data_address <= cmd[15:4];
                        counter <= 3'd1;
                    end

                    3'd1: begin
                        read_enable <= 1'b1;

                        if (data_mem_done) begin
                            read_enable <= 1'b0;
                            counter <= 3'd2;
                        end
                    end

                    3'd2: begin
                        result <= values[7:0];
                        command_done <= 1'b1;
                        counter <= 3'd3;
                    end

                    3'd3: begin
                        counter <= 3'd0;
                    end

                    default: begin
                        counter <= 3'd0;
                        read_enable <= 1'b0;
                    end
                endcase
            end
        end
    end

endmodule

module command_save (
    input wire clk,
    input wire reset,
    input wire active,
    input wire data_mem_done,
    input wire [31:0] cmd,
    input wire [7:0] prev,

    output reg write_enable,
    output reg [11:0] data_address,
    output reg [7:0] result,
    output reg command_done,
    output wire [1:0] output_counter
);

    reg [2:0] counter;

    assign output_counter = 2'd2;

    always @(posedge clk) begin
        if (reset) begin
            counter <= 3'd0;
            write_enable <= 1'b0;
            data_address <= 12'd0;
            result <= 8'd0;
            command_done <= 1'b0;
        end else begin
            command_done <= 1'b0;

            if (!active) begin
                counter <= 3'd0;
                write_enable <= 1'b0;
            end else begin
                case (counter)
                    3'd0: begin
                        write_enable <= 1'b1;
                        data_address <= cmd[15:4];
                        result <= prev;
                        counter <= 3'd1;
                    end

                    3'd1: begin
                        write_enable <= 1'b1;

                        if (data_mem_done) begin
                            write_enable <= 1'b0;
                            counter <= 3'd2;
                        end
                    end

                    3'd2: begin
                        command_done <= 1'b1;
                        counter <= 3'd3;
                    end

                    3'd3: begin
                        counter <= 3'd0;
                    end

                    default: begin
                        counter <= 3'd0;
                        write_enable <= 1'b0;
                    end
                endcase
            end
        end
    end

endmodule

module command_write (
    input wire clk,
    input wire reset,
    input wire active,
    input wire data_mem_done,
    input wire [31:0] cmd,

    output reg write_enable,
    output reg [11:0] data_address,
    output reg [7:0] result,
    output reg command_done,
    output wire [1:0] output_counter
);

    reg [2:0] counter;

    assign output_counter = 2'd2;

    always @(posedge clk) begin
        if (reset) begin
            counter <= 3'd0;
            write_enable <= 1'b0;
            data_address <= 12'd0;
            result <= 8'd0;
            command_done <= 1'b0;
        end else begin
            command_done <= 1'b0;

            if (!active) begin
                counter <= 3'd0;
                write_enable <= 1'b0;
            end else begin
                case (counter)
                    3'd0: begin
                        write_enable <= 1'b1;
                        data_address <= cmd[15:4];
                        result <= cmd[23:16];
                        counter <= 3'd1;
                    end

                    3'd1: begin
                        write_enable <= 1'b1;

                        if (data_mem_done) begin
                            write_enable <= 1'b0;
                            counter <= 3'd2;
                        end
                    end

                    3'd2: begin
                        command_done <= 1'b1;
                        counter <= 3'd3;
                    end

                    3'd3: begin
                        counter <= 3'd0;
                    end

                    default: begin
                        counter <= 3'd0;
                        write_enable <= 1'b0;
                    end
                endcase
            end
        end
    end

endmodule

module command_copy (
    input wire clk,
    input wire reset,
    input wire active,
    input wire data_mem_done,
    input wire [31:0] cmd,
    input wire [15:0] values,

    output reg write_enable,
    output reg read_enable,
    output reg [11:0] data_address,
    output reg [7:0] result,
    output reg command_done,
    output wire [1:0] output_counter
);

    reg [3:0] counter;

    assign output_counter =
        (counter <= 4'd1) ? 2'd0 :
        (counter <= 4'd3) ? 2'd1 :
        2'd2;

    always @(posedge clk) begin
        if (reset) begin
            counter <= 4'd0;
            write_enable <= 1'b0;
            read_enable <= 1'b0;
            data_address <= 12'd0;
            result <= 8'd0;
            command_done <= 1'b0;
        end else begin
            command_done <= 1'b0;

            if (!active) begin
                counter <= 4'd0;
                write_enable <= 1'b0;
                read_enable <= 1'b0;
            end else begin
                case (counter)
                    4'd0: begin
                        read_enable <= 1'b1;
                        write_enable <= 1'b0;
                        data_address <= cmd[15:4];
                        counter <= 4'd1;
                    end

                    4'd1: begin
                        read_enable <= 1'b1;

                        if (data_mem_done) begin
                            read_enable <= 1'b0;
                            counter <= 4'd2;
                        end
                    end

                    4'd2: begin
                        result <= values[7:0];
                        write_enable <= 1'b1;
                        read_enable <= 1'b0;
                        data_address <= cmd[27:16];
                        counter <= 4'd3;
                    end

                    4'd3: begin
                        write_enable <= 1'b1;

                        if (data_mem_done) begin
                            write_enable <= 1'b0;
                            counter <= 4'd4;
                        end
                    end

                    4'd4: begin
                        command_done <= 1'b1;
                        counter <= 4'd5;
                    end

                    4'd5: begin
                        counter <= 4'd0;
                    end

                    default: begin
                        counter <= 4'd0;
                        write_enable <= 1'b0;
                        read_enable <= 1'b0;
                    end
                endcase
            end
        end
    end

endmodule

module command_math (
    input wire clk,
    input wire reset,
    input wire active,
    input wire data_mem_done,
    input wire [31:0] cmd,
    input wire [15:0] values,

    output reg read_enable,
    output reg [11:0] data_address,
    output reg [7:0] result,
    output reg command_done,
    output wire [1:0] output_counter
);

    reg [3:0] counter;

    assign output_counter =
        (counter <= 4'd1) ? 2'd0 :
        (counter <= 4'd3) ? 2'd1 :
        2'd2;

    always @(posedge clk) begin
        if (reset) begin
            counter <= 4'd0;
            read_enable <= 1'b0;
            data_address <= 12'd0;
            result <= 8'd0;
            command_done <= 1'b0;
        end else begin
            command_done <= 1'b0;

            if (!active) begin
                counter <= 4'd0;
                read_enable <= 1'b0;
            end else begin
                case (counter)
                    4'd0: begin
                        read_enable <= 1'b1;
                        data_address <= cmd[15:4];
                        counter <= 4'd1;
                    end

                    4'd1: begin
                        read_enable <= 1'b1;

                        if (data_mem_done) begin
                            read_enable <= 1'b0;
                            counter <= 4'd2;
                        end
                    end

                    4'd2: begin
                        read_enable <= 1'b1;
                        data_address <= cmd[27:16];
                        counter <= 4'd3;
                    end

                    4'd3: begin
                        read_enable <= 1'b1;

                        if (data_mem_done) begin
                            read_enable <= 1'b0;
                            counter <= 4'd4;
                        end
                    end

                    4'd4: begin
                        case (cmd[31:28])
                            4'b0000: result <= values[7:0] + values[15:8];
                            4'b0001: result <= values[7:0] - values[15:8];
                            4'b0010: result <= values[7:0] * values[15:8];
                            4'b0011: begin
                                if (values[15:8] != 8'd0)
                                    result <= values[7:0] / values[15:8];
                                else
                                    result <= 8'd0;
                            end
                            default: result <= 8'd0;
                        endcase

                        counter <= 4'd5;
                    end

                    4'd5: begin
                        command_done <= 1'b1;
                        counter <= 4'd6;
                    end

                    4'd6: begin
                        counter <= 4'd0;
                    end

                    default: begin
                        counter <= 4'd0;
                        read_enable <= 1'b0;
                    end
                endcase
            end
        end
    end

endmodule

module command_logic (
    input wire clk,
    input wire reset,
    input wire active,
    input wire data_mem_done,
    input wire [31:0] cmd,
    input wire [15:0] values,

    output reg read_enable,
    output reg [11:0] data_address,
    output reg [7:0] result,
    output reg command_done,
    output wire [1:0] output_counter
);

    reg [3:0] counter;

    assign output_counter =
        (counter <= 4'd1) ? 2'd0 :
        (counter <= 4'd3) ? 2'd1 :
        2'd2;

    always @(posedge clk) begin
        if (reset) begin
            counter <= 4'd0;
            read_enable <= 1'b0;
            data_address <= 12'd0;
            result <= 8'd0;
            command_done <= 1'b0;
        end else begin
            command_done <= 1'b0;

            if (!active) begin
                counter <= 4'd0;
                read_enable <= 1'b0;
            end else begin
                case (counter)
                    4'd0: begin
                        read_enable <= 1'b1;
                        data_address <= cmd[15:4];
                        counter <= 4'd1;
                    end

                    4'd1: begin
                        read_enable <= 1'b1;

                        if (data_mem_done) begin
                            read_enable <= 1'b0;
                            counter <= 4'd2;
                        end
                    end

                    4'd2: begin
                        read_enable <= 1'b1;
                        data_address <= cmd[27:16];
                        counter <= 4'd3;
                    end

                    4'd3: begin
                        read_enable <= 1'b1;

                        if (data_mem_done) begin
                            read_enable <= 1'b0;
                            counter <= 4'd4;
                        end
                    end

                    4'd4: begin
                        case (cmd[31:28])
                            4'b0000: result <= values[7:0] && values[15:8];
                            4'b0001: result <= values[7:0] || values[15:8];
                            4'b0010: result <= !values[7:0];
                            4'b0011: result <= !values[15:8];
                            4'b0100: result <= values[7:0] & values[15:8];
                            4'b0101: result <= values[7:0] | values[15:8];
                            4'b0110: result <= ~values[7:0];
                            4'b0111: result <= ~values[15:8];
                            4'b1000: result <= values[7:0] ^ values[15:8];
                            default: result <= 8'd0;
                        endcase

                        counter <= 4'd5;
                    end

                    4'd5: begin
                        command_done <= 1'b1;
                        counter <= 4'd6;
                    end

                    4'd6: begin
                        counter <= 4'd0;
                    end

                    default: begin
                        counter <= 4'd0;
                        read_enable <= 1'b0;
                    end
                endcase
            end
        end
    end

endmodule

module command_shift (
    input wire clk,
    input wire reset,
    input wire active,
    input wire data_mem_done,
    input wire [31:0] cmd,
    input wire [15:0] values,

    output reg read_enable,
    output reg [11:0] data_address,
    output reg [7:0] result,
    output reg command_done,
    output wire [1:0] output_counter
);

    reg [3:0] counter;

    wire [2:0] rotate_amount = values[10:8];

    assign output_counter =
        (counter <= 4'd1) ? 2'd0 :
        (counter <= 4'd3) ? 2'd1 :
        2'd2;

    always @(posedge clk) begin
        if (reset) begin
            counter <= 4'd0;
            read_enable <= 1'b0;
            data_address <= 12'd0;
            result <= 8'd0;
            command_done <= 1'b0;
        end else begin
            command_done <= 1'b0;

            if (!active) begin
                counter <= 4'd0;
                read_enable <= 1'b0;
            end else begin
                case (counter)
                    4'd0: begin
                        read_enable <= 1'b1;
                        data_address <= cmd[15:4];
                        counter <= 4'd1;
                    end

                    4'd1: begin
                        read_enable <= 1'b1;

                        if (data_mem_done) begin
                            read_enable <= 1'b0;
                            counter <= 4'd2;
                        end
                    end

                    4'd2: begin
                        read_enable <= 1'b1;
                        data_address <= cmd[27:16];
                        counter <= 4'd3;
                    end

                    4'd3: begin
                        read_enable <= 1'b1;

                        if (data_mem_done) begin
                            read_enable <= 1'b0;
                            counter <= 4'd4;
                        end
                    end

                    4'd4: begin
                        case (cmd[31:28])
                            4'b0000: result <= values[7:0] << values[15:8];
                            4'b0001: result <= values[7:0] >> values[15:8];
                            4'b0010: result <= $signed(values[7:0]) <<< values[15:8];
                            4'b0011: result <= $signed(values[7:0]) >>> values[15:8];

                            4'b0100: begin
                                if (rotate_amount == 3'd0)
                                    result <= values[7:0];
                                else
                                    result <= (values[7:0] << rotate_amount) |
                                              (values[7:0] >> (4'd8 - rotate_amount));
                            end

                            4'b0101: begin
                                if (rotate_amount == 3'd0)
                                    result <= values[7:0];
                                else
                                    result <= (values[7:0] >> rotate_amount) |
                                              (values[7:0] << (4'd8 - rotate_amount));
                            end

                            default: result <= 8'd0;
                        endcase

                        counter <= 4'd5;
                    end

                    4'd5: begin
                        command_done <= 1'b1;
                        counter <= 4'd6;
                    end

                    4'd6: begin
                        counter <= 4'd0;
                    end

                    default: begin
                        counter <= 4'd0;
                        read_enable <= 1'b0;
                    end
                endcase
            end
        end
    end

endmodule

module command_if (
    input wire clk,
    input wire reset,
    input wire active,
    input wire [31:0] cmd,
    input wire [7:0] prev,

    output reg [11:0] cmd_address,
    output reg command_done,
    output wire [1:0] output_counter
);

    reg [1:0] counter;
    reg if_bool;

    assign output_counter = counter;

    always @(posedge clk) begin
        if (reset) begin
            counter <= 2'd0;
            cmd_address <= 12'd0;
            command_done <= 1'b0;
            if_bool <= 1'b0;
        end else begin
            command_done <= 1'b0;

            if (active) begin
                case (counter)
                    2'b00: begin
                        counter <= 2'b01;

                        if ((prev == 8'd1) || (prev == 8'hFF))
                            if_bool <= 1'b1;
                        else
                            if_bool <= 1'b0;
                    end

                    2'b01: begin
                        if (if_bool == 1'b0)
                            cmd_address <= cmd[15:4];
                        else
                            cmd_address <= cmd[27:16];

                        counter <= 2'b10;
                    end

                    2'b10: begin
                        counter <= 2'b11;
                        command_done <= 1'b1;
                    end

                    2'b11: begin
                        counter <= 2'b00;
                    end

                    default: counter <= 2'b00;
                endcase
            end else begin
                counter <= 2'b00;
            end
        end
    end

endmodule

module command_jump (
    input wire clk,
    input wire reset,
    input wire active,
    input wire [31:0] cmd,

    output reg [11:0] cmd_address,
    output reg command_done,
    output wire [1:0] output_counter
);

    reg [1:0] counter;

    assign output_counter = counter;

    always @(posedge clk) begin
        if (reset) begin
            counter <= 2'd0;
            cmd_address <= 12'd0;
            command_done <= 1'b0;
        end else begin
            command_done <= 1'b0;

            if (active) begin
                case (counter)
                    2'b00: begin
                        counter <= 2'b01;
                        cmd_address <= cmd[15:4];
                    end

                    2'b01: begin
                        counter <= 2'b10;
                        command_done <= 1'b1;
                    end

                    2'b10: begin
                        counter <= 2'b11;
                    end

                    2'b11: begin
                        counter <= 2'b00;
                    end

                    default: counter <= 2'b00;
                endcase
            end else begin
                counter <= 2'b00;
            end
        end
    end

endmodule

module command_input (
    input wire clk,
    input wire reset,
    input wire active,
    input wire [7:0] input_value,
    input wire input_received,

    output reg input_ready,
    output reg [7:0] result,
    output reg command_done,
    output wire [1:0] output_counter
);

    reg [1:0] counter;

    assign output_counter = counter;

    always @(posedge clk) begin
        if (reset) begin
            counter <= 2'd0;
            input_ready <= 1'b0;
            result <= 8'd0;
            command_done <= 1'b0;
        end else begin
            command_done <= 1'b0;

            if (!active) begin
                counter <= 2'd0;
                input_ready <= 1'b0;
            end else begin
                case (counter)
                    2'b00: begin
                        input_ready <= 1'b1;
                        counter <= 2'b01;
                    end

                    2'b01: begin
                        input_ready <= 1'b1;

                        if (input_received) begin
                            result <= input_value;
                            input_ready <= 1'b0;
                            counter <= 2'b10;
                        end
                    end

                    2'b10: begin
                        input_ready <= 1'b0;
                        counter <= 2'b11;
                        command_done <= 1'b1;
                    end

                    2'b11: begin
                        counter <= 2'b00;
                    end

                    default: begin
                        counter <= 2'b00;
                        input_ready <= 1'b0;
                    end
                endcase
            end
        end
    end

endmodule

module command_wait (
    input wire clk,
    input wire reset,
    input wire active,

    output reg command_done,
    output wire [1:0] output_counter
);

    reg [1:0] counter;

    assign output_counter = counter;

    always @(posedge clk) begin
        if (reset) begin
            counter <= 2'd0;
            command_done <= 1'b0;
        end else begin
            command_done <= 1'b0;

            if (active) begin
                case (counter)
                    2'b00: counter <= 2'b01;
                    2'b01: counter <= 2'b10;
                    2'b10: counter <= 2'b11;

                    2'b11: begin
                        counter <= 2'b00;
                        command_done <= 1'b1;
                    end

                    default: counter <= 2'b00;
                endcase
            end else begin
                counter <= 2'b00;
            end
        end
    end

endmodule

`default_nettype wire