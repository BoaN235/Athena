import cocotb
from cocotb.clock import Clock
from cocotb.triggers import RisingEdge

from testbench import (
    DATA_BASE,
    OUTPUT_ADDRESS,
    command,
    write,
    read_cmd,
    save,
    copy,
    math_cmd,
    logic_cmd,
    shift_cmd,
    if_cmd,
    jump,
    wait_cmd,
    input_cmd,
    spi_sram_model,
    run_program_and_check,
)


def result_program(prefix):
    """Append SAVE-to-output and READ-output to a command sequence."""
    return list(prefix) + [
        save(OUTPUT_ADDRESS),
        read_cmd(OUTPUT_ADDRESS),
    ]


def math_program(a, b, subop):
    return result_program([
        write(0x00, a),
        write(0x01, b),
        math_cmd(subop, 0x00, 0x01),
    ])


def logic_program(a, b, subop):
    return result_program([
        write(0x00, a),
        write(0x01, b),
        logic_cmd(subop, 0x00, 0x01),
    ])


def shift_program(value, amount, subop):
    return result_program([
        write(0x00, value),
        write(0x01, amount),
        shift_cmd(subop, 0x00, 0x01),
    ])


def if_program(condition, expected_value):
    """
    Layout, in 4-byte instruction addresses:
      0: set prev/condition
      1: IF false -> instruction 4, true -> instruction 2
      2: true path writes 0x22
      3: JUMP instruction 5
      4: false path writes 0x11
      5: READ output
    """
    true_target = 2 * 4
    false_target = 4 * 4

    return [
        write(0x00, condition),
        if_cmd(false_target, true_target),
        write(OUTPUT_ADDRESS, 0x22),
        jump(5 * 4),
        write(OUTPUT_ADDRESS, 0x11),
        read_cmd(OUTPUT_ADDRESS),
    ]


def jump_program():
    # JUMP skips instruction 1 and lands on instruction 2.
    return [
        jump(2 * 4),
        write(OUTPUT_ADDRESS, 0x11),
        write(OUTPUT_ADDRESS, 0x22),
        read_cmd(OUTPUT_ADDRESS),
    ]


def high_address_jump_program():
    # Instruction 64 starts at byte address 0x100.
    return [
        jump(0x100),
        *[wait_cmd() for _ in range(63)],
        write(OUTPUT_ADDRESS, 0x6B),
        read_cmd(OUTPUT_ADDRESS),
    ]


def wait_program():
    return [
        write(OUTPUT_ADDRESS, 0x5A),
        wait_cmd(),
        read_cmd(OUTPUT_ADDRESS),
    ]


def input_program():
    return [
        input_cmd(),
        save(OUTPUT_ADDRESS),
        read_cmd(OUTPUT_ADDRESS),
    ]


def input_then_math_program():
    return [
        input_cmd(),
        save(0x00),
        write(0x01, 0x05),
        math_cmd(0, 0x00, 0x01),
        save(OUTPUT_ADDRESS),
        read_cmd(OUTPUT_ADDRESS),
    ]


@cocotb.test()
async def cpu_full_command_regression(dut):
    """
    One regression test containing many isolated test cases.

    Each case resets the CPU and clears the external SRAM model.
    A failed case is recorded, and the remaining cases still run.
    """

    memory = [0] * 65536
    events = {
        "writes": [],
        "data_reads": [],
        "program_reads": [],
    }

    dut.clk.value = 0
    dut.rst_n.value = 0
    dut.ena.value = 1
    dut.ui_in.value = 0
    dut.uio_in.value = 0

    cocotb.start_soon(
        Clock(dut.clk, 50, unit="ns").start()
    )
    cocotb.start_soon(
        spi_sram_model(dut, memory, events)
    )

    # Each tuple is: test name, program, expected final output.
    tests = []

    # --------------------------------------------------------
    # READ, WRITE, SAVE, COPY
    # --------------------------------------------------------

    tests.append((
        "WRITE and READ basic value",
        [write(0x00, 0xA5), write(OUTPUT_ADDRESS, 0xA5),
         read_cmd(OUTPUT_ADDRESS)],
        0xA5,
    ))

    tests.append((
        "WRITE zero",
        [write(OUTPUT_ADDRESS, 0x00), read_cmd(OUTPUT_ADDRESS)],
        0x00,
    ))

    tests.append((
        "WRITE maximum byte",
        [write(OUTPUT_ADDRESS, 0xFF), read_cmd(OUTPUT_ADDRESS)],
        0xFF,
    ))

    tests.append((
        "SAVE previous command result",
        [write(0x00, 0x6D), save(OUTPUT_ADDRESS),
         read_cmd(OUTPUT_ADDRESS)],
        0x6D,
    ))

    tests.append((
        "COPY source to destination",
        [write(0x00, 0xC3), copy(0x00, OUTPUT_ADDRESS),
         read_cmd(OUTPUT_ADDRESS)],
        0xC3,
    ))

    tests.append((
        "Data address above 0xFF",
        [write(0x123, 0xB7), copy(0x123, 0x145),
         copy(0x145, OUTPUT_ADDRESS), read_cmd(OUTPUT_ADDRESS)],
        0xB7,
    ))

    # --------------------------------------------------------
    # Data-address boundary checks
    # --------------------------------------------------------

    for address, value in [
        (0x00, 0x12),
        (0x01, 0x34),
        (0x7F, 0x56),
        (0x80, 0x78),
        (0xFE, 0x9A),
        (0xFF, 0xBC),
        (0xFFF, 0xDE),
    ]:
        tests.append((
            f"Data address boundary 0x{address:02X}",
            [write(address, value), write(OUTPUT_ADDRESS, value),
             read_cmd(OUTPUT_ADDRESS)],
            value,
        ))

    # --------------------------------------------------------
    # MATH: every implemented suboperation
    # --------------------------------------------------------

    math_cases = [
        ("ADD", 0x0F, 0x03, 0, 0x12),
        ("SUBTRACT", 0x0F, 0x03, 1, 0x0C),
        ("MULTIPLY", 0x0F, 0x03, 2, 0x2D),
        ("DIVIDE", 0x0F, 0x03, 3, 0x05),
        ("DIVIDE by zero", 0x55, 0x00, 3, 0x00),
        ("ADD overflow wraps to byte", 0xFF, 0x02, 0, 0x01),
        ("SUBTRACT underflow wraps to byte", 0x02, 0x05, 1, 0xFD),
        ("MULTIPLY overflow wraps to byte", 0x20, 0x10, 2, 0x00),
    ]

    for name, a, b, subop, expected in math_cases:
        tests.append((
            f"MATH {name}",
            math_program(a, b, subop),
            expected,
        ))

    # --------------------------------------------------------
    # LOGIC: every implemented suboperation
    # --------------------------------------------------------

    logic_cases = [
        ("logical AND", 0xF0, 0x0F, 0, 0x01),
        ("logical OR", 0x00, 0x20, 1, 0x01),
        ("logical NOT operand 1", 0x00, 0x55, 2, 0x01),
        ("logical NOT operand 2", 0x55, 0x00, 3, 0x01),
        ("bitwise AND", 0xF0, 0x0F, 4, 0x00),
        ("bitwise OR", 0xF0, 0x0F, 5, 0xFF),
        ("bitwise NOT operand 1", 0x0F, 0x00, 6, 0xF0),
        ("bitwise NOT operand 2", 0x00, 0x55, 7, 0xAA),
        ("XOR", 0xF0, 0x0F, 8, 0xFF),
    ]

    for name, a, b, subop, expected in logic_cases:
        tests.append((
            f"LOGIC {name}",
            logic_program(a, b, subop),
            expected,
        ))

    # --------------------------------------------------------
    # SHIFT: every implemented suboperation
    # --------------------------------------------------------

    shift_cases = [
        ("logical left", 0x81, 1, 0, 0x02),
        ("logical right", 0x81, 1, 1, 0x40),
        ("arithmetic left", 0x81, 1, 2, 0x02),
        ("arithmetic right negative value", 0xF0, 2, 3, 0xFC),
        ("rotate left", 0x81, 1, 4, 0x03),
        ("rotate right", 0x81, 1, 5, 0xC0),
        ("rotate left by zero", 0xA5, 0, 4, 0xA5),
        ("rotate right by zero", 0xA5, 0, 5, 0xA5),
        ("rotate left by 9 wraps to 1", 0x81, 9, 4, 0x03),
        ("rotate right by 8 is identity", 0xA5, 8, 5, 0xA5),
    ]

    for name, value, amount, subop, expected in shift_cases:
        tests.append((
            f"SHIFT {name}",
            shift_program(value, amount, subop),
            expected,
        ))

    # --------------------------------------------------------
    # IF: true and false conditions
    # --------------------------------------------------------

    tests.append((
        "IF true when previous result is 1",
        if_program(0x01, 0x22),
        0x22,
    ))

    tests.append((
        "IF true when previous result is 0xFF",
        if_program(0xFF, 0x22),
        0x22,
    ))

    tests.append((
        "IF false when previous result is 0",
        if_program(0x00, 0x11),
        0x11,
    ))

    tests.append((
        "IF false when previous result is 2",
        if_program(0x02, 0x11),
        0x11,
    ))

    # --------------------------------------------------------
    # JUMP and WAIT
    # --------------------------------------------------------

    tests.append((
        "JUMP skips an instruction",
        jump_program(),
        0x22,
    ))

    tests.append((
        "JUMP to program address above 0xFF",
        high_address_jump_program(),
        0x6B,
    ))

    tests.append((
        "WAIT completes and execution resumes",
        wait_program(),
        0x5A,
    ))

    tests.append((
        "INPUT waits for input_received and captures ui_in",
        input_program(),
        0xA7,
        4,
        0xA7,
    ))

    tests.append((
        "INPUT value can be used by MATH",
        input_then_math_program(),
        0xAC,
        4,
        0xA7,
    ))

    # --------------------------------------------------------
    # HALT, WAIT, and output hold
    # --------------------------------------------------------

    # Long enough for several more instructions to be fetched and run
    # after the final READ (each fetch is 4 SPI transactions).
    long_settle = 20000

    tests.append((
        "Output holds while WAIT/JUMP loop runs",
        [write(OUTPUT_ADDRESS, 0x5A), read_cmd(OUTPUT_ADDRESS),
         wait_cmd(), jump(2 * 4)],
        0x5A,
        long_settle,
    ))

    tests.append((
        "HALT (opcode 0) after program keeps last result",
        [write(OUTPUT_ADDRESS, 0x3C), read_cmd(OUTPUT_ADDRESS)],
        0x3C,
        long_settle,
    ))

    tests.append((
        "WAIT opcode 0xB executes without changing the result",
        [write(OUTPUT_ADDRESS, 0x33), read_cmd(OUTPUT_ADDRESS),
         wait_cmd()],
        0x33,
        long_settle,
    ))

    # --------------------------------------------------------
    # Run every test independently; never stop at first failure.
    # --------------------------------------------------------

    results = []

    for index, test in enumerate(tests, start=1):
        name, program, expected = test[:3]
        settle_cycles = test[3] if len(test) > 3 and isinstance(test[3], int) else 4
        input_value = test[4] if len(test) > 4 else None

        dut._log.info(
            f"========== TEST {index}/{len(tests)}: {name} =========="
        )

        try:
            actual = await run_program_and_check(
                dut=dut,
                memory=memory,
                events=events,
                instructions=program,
                expected=expected,
                output_address=OUTPUT_ADDRESS,
                settle_cycles=settle_cycles,
                input_value=input_value,
            )

            results.append((name, True, ""))
            dut._log.info(
                f"PASS: {name} -> 0x{actual:02X}"
            )

        except AssertionError as error:
            results.append((name, False, str(error)))
            dut._log.error(
                f"FAIL: {name}: {error}"
            )

        except Exception as error:
            results.append((
                name,
                False,
                f"Unexpected {type(error).__name__}: {error}",
            ))
            dut._log.exception(
                f"ERROR: {name}"
            )

    # --------------------------------------------------------
    # Final report
    # --------------------------------------------------------

    passed = sum(1 for _, ok, _ in results if ok)
    failed = len(results) - passed

    dut._log.info("")
    dut._log.info("==============================================")
    dut._log.info("             CPU REGRESSION SUMMARY")
    dut._log.info("==============================================")
    dut._log.info(f"Total tests: {len(results)}")
    dut._log.info(f"Passed:      {passed}")
    dut._log.info(f"Failed:      {failed}")

    if failed:
        dut._log.error("FAILED TESTS:")
        for name, ok, message in results:
            if not ok:
                dut._log.error(f"  - {name}: {message}")
    else:
        dut._log.info("ALL CPU REGRESSION TESTS PASSED")

    dut._log.info("==============================================")

    # Fail the overall cocotb test only after every case has run.
    assert failed == 0, (
        f"{failed} of {len(results)} regression cases failed. "
        f"See the per-test report above."
    )