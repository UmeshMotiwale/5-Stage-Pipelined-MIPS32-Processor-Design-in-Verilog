# 5-Stage Pipelined MIPS32 Processor Design in Verilog

A 5-stage pipelined RISC processor implementing a MIPS32-based instruction
subset, designed and built from the ground up in Verilog HDL. The project
starts from a simplified instruction set and datapath, and works up to a
fully pipelined implementation with hazard detection and data forwarding —
covering the core challenges involved in taking a single-cycle CPU design
to a pipelined one: structural, data, and control hazards.

## Files
| File | Purpose |
|---|---|
| `pipeline_mips32.v` | Opcode defines, Register File, ALU |
| `control_units.v` | Control Unit, Hazard Detection Unit, Forwarding Unit |
| `pipeline_top.v` | Top-level datapath — IF, ID, EX, MEM, WB stages + pipeline registers |
| `testbench.v` | Sample program + simulation driver |
| `pipeline_wave.vcd` | Waveform dump (generated after simulation, viewable in GTKWave/EDA Playground) |

## Pipeline stages
1. **IF** — PC-indexed instruction memory fetch, `PC+4` computed.
2. **ID** — Instruction decode, register file read, control signal generation,
   sign-extension of immediates, **branch resolved early in ID** (BEQZ/BNEQZ) to
   cut branch penalty to a single flushed instruction.
3. **EX** — ALU operation, with a **forwarding mux** selecting between the
   register-file value, the EX/MEM result, or the MEM/WB result.
4. **MEM** — Data memory read/write for LW/SW.
5. **WB** — Write-back mux (ALU result vs. loaded memory word) into the
   register file.

## Hazards handled
- **Structural hazards** — avoided by construction (separate instruction/data
  memories, dedicated pipeline registers between every stage).
- **Data hazards (RAW)** — resolved by a **forwarding unit** that forwards
  EX/MEM and MEM/WB results directly into the ALU inputs of the EX stage.
- **Load-use hazard** — the one case forwarding alone can't fix (data isn't
  ready until MEM). A **hazard detection unit** stalls the IF and ID stages for
  one cycle and inserts a bubble into ID/EX.
- **Control hazard (branches)** — branch condition/target computed in ID
  instead of waiting for EX/MEM, so only **one instruction is flushed** on a
  taken branch (IF/ID register is cleared).

## Instruction set implemented
`ADD SUB AND OR MUL SLT` (R-type), `ADDI SUBI SLTI` (I-type ALU),
`LW SW` (memory), `BEQZ BNEQZ` (branch), `HLT`.

## Sample test program (in `testbench.v`)
```
ADDI R1, R0, 5
ADDI R2, R0, 10
ADD  R3, R1, R2      ; RAW hazard -> forwarded from EX/MEM
SW   R3, 0(R0)
LW   R4, 0(R0)
SUB  R5, R4, R1      ; load-use hazard -> 1 stall cycle inserted
BEQZ R0, DONE        ; always taken, 1 instruction flushed
ADDI R9, R0, 99      ; flushed, never committed
DONE: ADDI R6, R0, 1
HLT
```
## How to simulate
```bash
iverilog -g2012 -o sim testbench.v
vvp sim                 # prints cycle trace + final register dump
gtkwave pipeline_wave.vcd   # optional waveform viewing
```
