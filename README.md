# Pipelined RISC-V Processor on an FPGA

A 5-stage pipelined RISC-V processor in Verilog, running on a Digilent Nexys 4 (Artix-7) FPGA board. A hazard unit with forwarding and a 16-entry branch predictor make it 2.49× faster than the basic pipeline it started from, and a multi-cycle unit adds multiply and divide.

Team project for CG3207 at the National University of Singapore.



https://github.com/user-attachments/assets/e505cfe2-7e82-4735-87ba-b5aeb0a5366b



<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/pipeline-dark.svg">
    <img src="docs/pipeline.svg" width="100%" alt="Block diagram of the five pipeline stages. Fetch holds the PC, instruction memory and branch predictor. Decode holds the decoder, immediate extender and register file. Execute holds forwarding, the ALU, the multiply/divide unit and branch checking. Memory holds data memory and I/O. A hazard unit controls forwarding, stalls and flushes.">
  </picture>
</p>

## Results

Counting the primes up to 1000 with `sw/Sieve_Demo.asm`. Cycles are read from the processor's memory-mapped cycle counter; lower is better.

| Configuration | Cycles | Speedup |
| --- | ---: | ---: |
| Basic pipeline: nops between dependent instructions and after branches | 37,699 | 1.00× |
| + hazard unit (forwarding and stalls), no nops | 21,948 | 1.72× |
| + branch predictor | 15,110 | **2.49×** |

All three rows run on the same hardware. The first runs a copy of the program with nops in place of the hazard unit, as a pipeline without one would need, and DIP switch 15 turns the predictor off. The predictor alone removes 31% of the cycles, and `make sim` prints all three numbers.

The whole design, peripherals included, uses 3,091 LUTs (4.9%), 1,322 registers (1.0%), 4 block RAM tiles and no DSP slices on the XC7A100T.

## Design

### Pipeline and hazards

- Five stages: fetch, decode, execute, memory and writeback.
- Results are forwarded from the memory and writeback stages into execute, and from writeback into decode.
- A load followed by an instruction that uses its result stalls for one cycle.
- Branches and jumps are resolved in execute. A misprediction flushes the two instructions behind the branch and redirects fetch.

### Branch predictor

- A 16-entry, direct-mapped branch target buffer. Each entry stores a tag, the branch target and a 2-bit saturating counter.
- It is read in fetch using the current PC, and checked and updated in execute.
- Only taken branches get an entry. A branch that misses the buffer is predicted not taken, which is already correct for branches that are never taken.
- DIP switch 15 turns the predictor off, so the same program can be timed with and without it.

### Multiply and divide

- A radix-4 Booth multiplier and a restoring divider handle `mul`, `div` and `divu`.
- The pipeline stalls while the unit is busy.

### Instruction set

The RV32I integer, branch and jump instructions, with word loads and stores (`lw`, `sw`), plus `mul`, `div` and `divu`. Byte and halfword loads and stores, `fence` and system instructions are not implemented.

### Memory map

| Region | Address |
| --- | --- |
| Instruction memory | `0x0040_0000` |
| Data memory | `0x1001_0000` |
| UART | `0xFFFF_0000` to `0xFFFF_000C` |
| OLED display | `0xFFFF_0020` to `0xFFFF_002C` |
| Accelerometer | `0xFFFF_0040`, `0xFFFF_0044` |
| LEDs, switches, buttons | `0xFFFF_0060`, `0xFFFF_0064`, `0xFFFF_0068` |
| 7-segment display | `0xFFFF_0080` |
| Cycle counter | `0xFFFF_00A0` |

## CPU Grand Prix demo

`sw/GrandPrix.asm` races the three configurations from the results table on the board, using data you create by shaking it.

- Three benchmarks: bubble sort of 48 numbers, CRC-32 of 48 words and a prime sieve up to 500.
- Each benchmark is built twice, with and without nops, and both builds must produce the same checksum.
- The OLED display replays the race, and the 7-segment display shows cycle counts and the speedup.

Details are in [docs/grand-prix.md](docs/grand-prix.md).

## Running it

### Simulation (no Vivado needed)

```sh
brew install icarus-verilog     # macOS. On Ubuntu: sudo apt install iverilog
make sim
```

The testbench (`sim/test_Wrapper_Sieve.v`) checks the prime counts, the display output and the cycle counts with the predictor off and on. It should end with `Passed: 23, Failed: 0`. Icarus also warns that the memory images are smaller than the memories, which is expected. The testbench runs in Vivado's simulator too.

### On the board (Vivado)

1. Create an RTL project for part `xc7a100tcsg324-1` (Nexys 4 or Nexys 4 DDR).
2. Add `rtl/*.v`, `fpga/*.vhd` and `mem/*.mem` as design sources and `fpga/TOP_Nexys4.xdc` as constraints.
3. Set `TOP` (in `fpga/TOP_Nexys.vhd`) as the top module. `CLK_DIV_BITS` in that file sets the CPU clock to 100 MHz / 2^CLK_DIV_BITS. The default of 5 gives about 3.1 MHz.
4. Generate the bitstream and program the board.

The included memory images run the Sieve demo. To run the Grand Prix, assemble `sw/GrandPrix.asm` in RARS with the default memory configuration, dump `.text` and `.data` as hexadecimal text to `mem/AA_IROM.mem` and `mem/AA_DMEM.mem`, and rebuild.

## Repository layout

```
rtl/    processor and memory system (Verilog)
fpga/   board top level, peripheral controllers and pin constraints
sim/    self-checking testbench
sw/     demo programs (RISC-V assembly for RARS)
mem/    memory images for the Sieve demo
docs/   diagrams and demo notes
```

## Limitations and next steps

- Add byte and halfword loads and stores, then run the official RISC-V architecture tests (riscv-arch-test) in Verilator.
- The CPU clock comes from a logic clock divider and has no timing constraint yet, so its maximum frequency has not been measured.
- Add an instruction cache and measure its effect on cycle counts.

## Credits

- Team project for CG3207, National University of Singapore, Fall 2026.
- The starter framework is © Rajesh Panicker (`MCycle.v` and `Shifter.v` with Shahzor Ahmad). This assignment is published with the instructor's permission.
- Peripheral controllers: `ADXL362Ctrl.vhd` and `SPI_If.vhd` © Digilent; `uart.vhd` © Peter A. Bennett (LGPL); `pmodoledrgb_bitmap.vhd` © Y. Bornat, Bordeaux INP.
