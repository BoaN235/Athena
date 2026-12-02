import cocotb
from cocotb.clock import Clock
from cocotb.triggers import RisingEdge, FallingEdge, ValueChange, Timer


# ============================================================
# Shared testbench utilities and external SPI SRAM model
# ============================================================

PROGRAM_BYTES = 4096
DATA_BASE = 0x1000
OUTPUT_ADDRESS = 0xFE

# UIO handshake pins.
MISO_BIT = 3
READY_BIT = 4
DOWNLOAD_DONE_BIT = 5
INPUT_RECEIVED_BIT = 6
INPUT_READY_BIT = 7
DATA_VALID_BIT = INPUT_RECEIVED_BIT


def read_int(signal):
    try:
        return int(signal.value)
    except (ValueError, TypeError):
        return None


async def set_input_bit(dut, bit, value):
    current = read_int(dut.uio_in)
    if current is None:
        current = 0

    if value:
        current |= (1 << bit)
    else:
        current &= ~(1 << bit)

    dut.uio_in.value = current


async def wait_for_cs_falling(dut):
    previous = read_int(dut.uio_out)

    while True:
        await ValueChange(dut.uio_out)
        current = read_int(dut.uio_out)

        if current is None:
            previous = None
            continue

        if previous is not None:
            if (previous & 0x04) and not (current & 0x04):
                return

        previous = current


async def spi_sram_model(dut, memory, events):
    """
    Models the 23LC-style SPI SRAM transactions used by spi_sram_master.

    SPI pins:
      uio_out[0] = SCLK
      uio_out[1] = MOSI
      uio_out[2] = CS_n
      uio_in[3]  = MISO

    Each transaction is:
      8-bit opcode + 16-bit address + 8-bit data.
    """

    while True:
        await wait_for_cs_falling(dut)

        bit_count = 0
        header = 0
        write_data = 0
        opcode = 0
        address = 0
        read_data = 0
        previous_spi_clk = 0

        while True:
            await ValueChange(dut.uio_out)

            output = read_int(dut.uio_out)
            if output is None:
                continue

            spi_clk = output & 0x01
            spi_mosi = (output >> 1) & 0x01
            spi_cs_n = (output >> 2) & 0x01

            if spi_cs_n:
                if opcode == 0x03:
                    memory_value = read_data & 0xFF
                    if DATA_BASE <= address < DATA_BASE + 4096:
                        events["data_reads"].append(
                            (address - DATA_BASE, memory_value)
                        )
                    elif 0 <= address < PROGRAM_BYTES:
                        events["program_reads"].append(
                            (address, memory_value)
                        )
                break

            # SPI mode 0: sample MOSI on rising edges.
            if previous_spi_clk == 0 and spi_clk == 1:
                if bit_count < 24:
                    header = ((header << 1) | spi_mosi) & 0xFFFFFF

                    if bit_count == 23:
                        opcode = (header >> 16) & 0xFF
                        address = header & 0xFFFF

                        if opcode == 0x03:
                            read_data = memory[address]

                elif bit_count < 32:
                    if opcode == 0x02:
                        write_data = (
                            (write_data << 1) | spi_mosi
                        ) & 0xFF

                        if bit_count == 31:
                            memory[address] = write_data
                            events["writes"].append(
                                (address, write_data)
                            )

                bit_count += 1

            # Drive MISO on falling edges.
            elif previous_spi_clk == 1 and spi_clk == 0:
                if opcode == 0x03 and 24 <= bit_count <= 31:
                    bit_index = bit_count - 24
                    miso_bit = (read_data >> (7 - bit_index)) & 1
                else:
                    miso_bit = 0

                await set_input_bit(dut, 3, miso_bit)

            previous_spi_clk = spi_clk

        await set_input_bit(dut, 3, 0)


def command(opcode, address1=0, address2=0, subop=0):
    """
    Command encoding:
      [31:28] suboperation
      [27:16] address2 / immediate value
      [15:4]  address1
      [3:0]   opcode
    """
    return (
        ((subop & 0xF) << 28)
        | ((address2 & 0xFFF) << 16)
        | ((address1 & 0xFFF) << 4)
        | (opcode & 0xF)
    )


def write(address, value):
    return command(0x3, address1=address, address2=value)


def read_cmd(address):
    return command(0x1, address1=address)


def save(address):
    return command(0x2, address1=address)


def copy(source, destination):
    return command(0x4, address1=source, address2=destination)


def math_cmd(subop, address1, address2):
    return command(0x5, address1, address2, subop)


def logic_cmd(subop, address1, address2):
    return command(0x6, address1, address2, subop)


def shift_cmd(subop, address1, address2):
    return command(0x7, address1, address2, subop)


def if_cmd(false_byte_address, true_byte_address):
    return command(
        0x8,
        address1=false_byte_address,
        address2=true_byte_address,
    )


def jump(byte_address):
    # IMPORTANT: current command_block.v decodes JUMP as opcode 0x9.
    return command(0x9, address1=byte_address)


def input_cmd():
    return command(0xA)


def wait_cmd():
    return command(0xB)


def command_to_bytes(instruction):
    return [
        instruction & 0xFF,
        (instruction >> 8) & 0xFF,
        (instruction >> 16) & 0xFF,
        (instruction >> 24) & 0xFF,
    ]


def assemble(instructions):
    result = []
    for instruction in instructions:
        if not 0 <= instruction <= 0xFFFFFFFF:
            raise ValueError(
                f"Instruction does not fit in 32 bits: {instruction}"
            )
        result.extend(command_to_bytes(instruction))

    if len(result) > PROGRAM_BYTES:
        raise ValueError(
            f"Program is {len(result)} bytes; maximum is {PROGRAM_BYTES}"
        )

    return result


async def wait_for_ready(dut, expected, timeout_cycles=30000):
    for _ in range(timeout_cycles):
        output = read_int(dut.uio_out)
        if output is not None and ((output >> 4) & 1) == expected:
            return
        await RisingEdge(dut.clk)

    raise AssertionError(
        f"Timed out waiting for ready_for_next={expected}"
    )


async def send_byte(dut, value):
    await wait_for_ready(dut, 1)

    # Make sure data_valid is low before presenting the next byte.
    await set_input_bit(dut, DATA_VALID_BIT, 0)
    await FallingEdge(dut.clk)

    dut.ui_in.value = value & 0xFF
    await set_input_bit(dut, DATA_VALID_BIT, 1)

    await wait_for_ready(dut, 0)

    await set_input_bit(dut, DATA_VALID_BIT, 0)
    await wait_for_ready(dut, 1)


async def wait_for_input_ready(dut, expected, timeout_cycles=30000):
    for _ in range(timeout_cycles):
        output = read_int(dut.uio_out)
        if output is not None and ((output >> INPUT_READY_BIT) & 1) == expected:
            return
        await RisingEdge(dut.clk)

    raise AssertionError(
        f"Timed out waiting for input_ready={expected}"
    )


async def provide_input(dut, value):
    await wait_for_input_ready(dut, 1)

    await FallingEdge(dut.clk)
    dut.ui_in.value = value & 0xFF
    await set_input_bit(dut, INPUT_RECEIVED_BIT, 1)

    await wait_for_input_ready(dut, 0)

    await FallingEdge(dut.clk)
    await set_input_bit(dut, INPUT_RECEIVED_BIT, 0)


async def reset_cpu(dut, memory, events):
    dut.rst_n.value = 0
    dut.ena.value = 1
    dut.ui_in.value = 0
    dut.uio_in.value = 0

    memory[:] = [0] * 65536
    for key in events:
        events[key].clear()

    await Timer(500, unit="ns")
    dut.rst_n.value = 1

    for _ in range(8):
        await RisingEdge(dut.clk)

    # On silicon a uio pin is either driven by the chip or by the host,
    # never both. The host-driven pins must not be outputs.
    oe = read_int(dut.uio_oe)
    if oe is None:
        raise AssertionError("uio_oe is not a valid value after reset")
    for bit in (MISO_BIT, DOWNLOAD_DONE_BIT, INPUT_RECEIVED_BIT):
        if (oe >> bit) & 1:
            raise AssertionError(
                f"uio[{bit}] is host-driven but uio_oe=0b{oe:08b} "
                f"configures it as an output"
            )


async def download_program(dut, memory, instructions):
    program_bytes = assemble(instructions)

    for value in program_bytes:
        await send_byte(dut, value)

    if memory[:len(program_bytes)] != program_bytes:
        raise AssertionError(
            "Program SRAM verification failed.\n"
            f"Expected: {program_bytes}\n"
            f"Actual:   {memory[:len(program_bytes)]}"
        )

    # Signal end of download for one clock cycle.
    await FallingEdge(dut.clk)
    await set_input_bit(dut, DOWNLOAD_DONE_BIT, 1)
    await RisingEdge(dut.clk)
    await FallingEdge(dut.clk)
    await set_input_bit(dut, DOWNLOAD_DONE_BIT, 0)

    for _ in range(8):
        await RisingEdge(dut.clk)

    return program_bytes


async def run_program_and_check(
    dut,
    memory,
    events,
    instructions,
    expected,
    output_address=OUTPUT_ADDRESS,
    timeout_cycles=150000,
    settle_cycles=4,
    input_value=None,
):
    await reset_cpu(dut, memory, events)
    await download_program(dut, memory, instructions)

    if input_value is not None:
        await provide_input(dut, input_value)

    # Wait until the final READ of the result address has completed.
    start_index = len(events["data_reads"])

    for _ in range(timeout_cycles):
        await RisingEdge(dut.clk)

        matching_reads = [
            item
            for item in events["data_reads"][start_index:]
            if item[0] == output_address
        ]

        if matching_reads:
            # Allow the CPU output register to capture command result.
            # Larger values check that the output holds while later
            # instructions run.
            for _ in range(settle_cycles):
                await RisingEdge(dut.clk)

            actual = read_int(dut.uo_out)
            if actual != expected:
                raise AssertionError(
                    f"Expected output 0x{expected:02X}, "
                    f"got {actual!r}; "
                    f"result address 0x{output_address:02X}"
                )
            return actual

    actual = read_int(dut.uo_out)
    raise AssertionError(
        f"Timed out waiting for READ of data address "
        f"0x{output_address:02X}; final output={actual!r}"
    )