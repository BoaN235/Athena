`default_nettype none

module program_block (
    input wire clk,
    input wire reset,

    input wire advance,
    input wire jump_bool,
    input wire [11:0] cmd_address,

    input wire load_byte_done,
    input wire download_done,

    output reg write_enable,
    output reg [11:0] program_counter,
    output reg new_program_address
);

    wire [12:0] sequential_next =
        {1'b0, program_counter} + 13'd4;

    always @(posedge clk) begin
        if (reset) begin
            program_counter <= 12'd0;
            write_enable <= 1'b1;
            new_program_address <= 1'b0;
        end else begin
            new_program_address <= 1'b0;

            if (write_enable) begin
                if (download_done) begin
                    write_enable <= 1'b0;
                    program_counter <= 12'd0;
                    new_program_address <= 1'b1;
                end else if (load_byte_done) begin
                    program_counter <= program_counter + 12'd1;
                end
            end else if (advance) begin
                if (jump_bool) begin
                    program_counter <= cmd_address;
                end else if (sequential_next > 13'd4095) begin
                    program_counter <= 12'd0;
                end else begin
                    program_counter <= sequential_next[11:0];
                end

                new_program_address <= 1'b1;
            end
        end
    end

endmodule

`default_nettype wire
