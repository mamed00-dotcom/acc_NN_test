cat << 'EOF' > README.md
# VHDL Neural Network Dense Layer Accelerator

## 1. Project Overview

This repository contains a **hardware implementation of a dense (fully-connected) neural network layer** written in **VHDL**, designed for FPGA deployment using **Intel/Altera Quartus II** and verified with **ModelSim**.

The design implements the fundamental neural network inference operation:

Y = W · X + B

where:
- W is the weight matrix
- X is the input feature vector
- B is the bias vector
- Y is the output vector

This operation is the computational core of:
- Multilayer Perceptrons (MLPs)
- Convolutional Neural Networks (after flattening)
- Recurrent and Transformer-based models (linear layers)

This project focuses on **hardware inference**, not training.

---

## 2. Why This Is a Neural Network Project

In software frameworks (PyTorch, TensorFlow), dense layers are executed on CPUs/GPUs using vectorized arithmetic.  
In this project, the **same mathematical operation is implemented directly in RTL hardware**.

Each output neuron computes:

y_i = Σ (W[i,k] · X[k]) + b_i

Optionally followed by ReLU activation:

y_i = max(0, y_i)

This design:
- Implements matrix–vector multiplication
- Uses multiply–accumulate (MAC) datapaths
- Applies bias and activation
- Uses fixed-point arithmetic for FPGA efficiency

This is exactly how real neural accelerators operate internally.

---

## 3. Fixed-Point Arithmetic Model

Floating-point arithmetic is expensive on FPGAs.  
This design uses **signed fixed-point arithmetic**.

### Parameters
- DW        : data width (e.g. 16 bits)
- FRAC_BITS : fractional bits (e.g. 7 or 15)
- ACCW      : accumulator width (e.g. 40 bits)

### Representation
stored_value = real_value × 2^FRAC_BITS

Example (FRAC_BITS = 7):
- 1.0  → 128
- 0.5  → 64
- -0.5 → -64

Products are accumulated in a wide accumulator, then rounded, shifted, saturated, and optionally passed through ReLU.

All fixed-point handling is implemented in `fixed_pkg.vhd`.

---

## 4. Repository Structure

src/
  fixed_pkg.vhd        -- Fixed-point utilities and finalization logic
  bram_dp.vhd          -- Generic dual-port block RAM
  mac_lane.vhd         -- Multiply–Accumulate (MAC) unit
  dense_engine.vhd     -- Dense layer compute engine
  nn_top.vhd           -- Optional synthesis top-level

tb/
  tb_dense_engine.vhd  -- Self-checking testbench

simulation/
  modelsim.ini
  run.do               -- ModelSim compile & run script

quartus_project/
  vhdl_nn_accelerator.qpf
  vhdl_nn_accelerator.qsf

results/
  waveform.png
  simulation_log.txt

---

## 5. Module Descriptions

### 5.1 fixed_pkg.vhd

Utility package providing:
- Address width helper (aw_min1)
- Saturation logic
- Rounding before truncation
- finalize_acc():
  - Bias addition
  - Fixed-point rounding
  - Right shift
  - Saturation
  - Optional ReLU

This package defines the numerical behavior of the NN layer.

---

### 5.2 bram_dp.vhd

Generic dual-port block RAM.

Used to store:
- Weight matrix W
- Input vector X
- Bias vector B
- Output vector Y

Each RAM has:
- Port A: host/testbench access
- Port B: compute engine access

---

### 5.3 mac_lane.vhd

Multiply–Accumulate datapath.

Operation:
acc <= acc + (a_in * b_in)

Features:
- Signed fixed-point multiplication
- Wide accumulator for precision
- Controlled by clear and enable signals

This block represents the fundamental arithmetic unit of NN hardware.

---

### 5.4 dense_engine.vhd

Core dense-layer engine.

#### Generics
- N_IN      : number of inputs
- N_OUT     : number of outputs
- DW        : data width
- ACCW      : accumulator width
- FRAC_BITS : fractional bits
- HAVE_BIAS : enable bias
- HAVE_RELU : enable ReLU

#### Internal Memories
- W_mem : N_IN × N_OUT
- X_mem : N_IN
- B_mem : N_OUT
- Y_mem : N_OUT

---

## 6. Memory Layout

Weights W are stored in row-major order:

address = o * N_IN + k

Input vector X:
address = k

Bias vector B:
address = o

Output vector Y:
address = o

---

## 7. Control FSM

The dense engine is controlled by a finite state machine:

S_IDLE  : wait for start  
S_PREP  : clear accumulator, set addresses  
S_ACCUM : MAC over all inputs  
S_FLUSH : final MAC cycle  
S_POST  : finalize result and write Y[o]  
S_NEXT  : increment output index  
S_DONE  : signal completion  

High-level behavior:

for each output neuron o:
  acc = 0
  for each input k:
    acc += W[o,k] * X[k]
  Y[o] = acc + B[o]

---

## 8. Performance Model

Approximate cycles:

cycles ≈ N_OUT × (N_IN + 3)

Performance can be improved by:
- Parallel MAC lanes
- Higher clock frequency
- Pipelined dataflow

---

## 9. Testbench

The testbench:
1. Applies reset
2. Writes X, W, B into memory
3. Pulses start
4. Waits for done
5. Reads Y and prints results

Example output:

Y(0) = 76  
Y(1) = 551  
Y(2) = -176  

With FRAC_BITS = 7:
- 0.59
- 4.30
- -1.38

These match a software NN reference.

---

## 10. Simulation

Run in ModelSim:

vdel -all -lib work
vlib work
vmap work work

vcom -93 src/fixed_pkg.vhd
vcom -93 src/bram_dp.vhd
vcom -93 src/mac_lane.vhd
vcom -93 src/dense_engine.vhd
vcom -93 tb/tb_dense_engine.vhd

vsim work.tb_dense_engine
add wave -r /*
run -all

---

## 11. Quartus Usage

1. Open the Quartus project (.qpf)
2. Add all source files from src/
3. Set nn_top as top-level entity
4. Select FPGA device
5. Compile

The design is fully synthesizable.

---

## 12. Summary

This project implements a **true neural network dense-layer accelerator** in VHDL:

- Real NN math
- Real hardware architecture
- Fixed-point arithmetic
- BRAM-based storage
- FSM-controlled execution
- Verified in simulation

It demonstrates how neural networks are executed in hardware at the RTL level.

EOF
