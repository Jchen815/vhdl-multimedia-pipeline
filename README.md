# 128-bit multimedia processor pipeline

**ESE 345 · Part 2 · Team project**

This four-stage VHDL processor executes 25-bit instructions on 128-bit data. The project pairs a Python assembler with a self-checking testbench and a cycle-by-cycle simulation trace.

## Datapath

    Instruction fetch → Decode and register read → Execute → Write-back
                                                   │
                                           Multimedia ALU

[The ALU](multimedia_alu.vhd) defines the instruction formats and implements the combinational execution logic. [The pipeline](multimedia_pipeline.vhd) connects the stages. Instructions include immediate loads, packed arithmetic, bit counts and rotations.

## Assemble the example

Run from the repository root with Python 3.

~~~sh
python assembler.py program.asm -o assembled.txt
~~~

Compare the output with [program.txt](program.txt), which contains 50 binary words of 25 bits each. For example, the first instruction in [program.asm](program.asm) loads 3 into lane 2 of register 13.

## Simulate with GHDL

Run in a separate build directory to keep the supplied trace intact.

~~~sh
mkdir build
cd build
ghdl -a --std=08 ../multimedia_alu.vhd ../multimedia_pipeline.vhd ../tb_multimedia_pipeline.vhd
ghdl -e --std=08 tb_multimedia_pipeline
ghdl -r --std=08 tb_multimedia_pipeline --assert-level=error --wave=pipeline.ghw
~~~

The [testbench](tb_multimedia_pipeline.vhd) uses embedded test vectors. Editing the assembly file alone does not change those vectors. Assertions check pipeline fill, register writes, operation coverage, NOP behavior and the completion pulse.

## Read the trace

The supplied [simulation trace](pipeline_results.txt) contains 120 cycles. Follow the four stage-valid columns to see the pipeline fill and drain. When wb_write is high, compare wb_destination and wb_value_hex with the expected register update. At cycle 120, done is high and all four stages are empty.
