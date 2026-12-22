# Architecture Specification: Adaptive RTL-Based OFDM Transceiver

**Project:** Adaptive RTL-Based OFDM Transceiver  
**Document:** RTL Architecture and Hardware Subsystem Specification  
**Status:** Approved Architectural Baseline  

---

## 1. Top-Level Transceiver Block Diagram

The proposed adaptive transceiver integrates an adaptive transmitter (TX), an adaptive receiver (RX), a hardware-aware adaptive controller, and bidirectional handshaking interfaces.

```mermaid
flowchart LR
    subgraph TX ["Adaptive Transmitter (TX)"]
        BG["Bit Generator<br/>(PRBS LFSR)"] --> QM["QAM Mapper<br/>(QPSK/16/64)"]
        QM --> SM["Subcarrier Mapper<br/>(Data + Pilots + Guards)"]
        SM --> IFFT["64-Point IFFT Core<br/>(Dynamic Word-Length)"]
        IFFT --> CPI["Cyclic Prefix Insert<br/>(16-sample CP)"]
    end

    CPI -->|"Time-Domain Tx Samples"| CH["Channel Model / Loopback<br/>(AWGN / Rayleigh + SNR)"]

    subgraph RX ["Adaptive Receiver (RX)"]
        CH -->|"Rx Baseband Samples"| CPR["Cyclic Prefix Remove<br/>(Window Sync)"]
        CPR --> FFT["64-Point FFT Core<br/>(Dynamic Word-Length)"]
        FFT --> CE["Channel Estimator<br/>(Pilot LS Estimation)"]
        CE --> EQ["Channel Equalizer<br/>(ZF / MMSE Equalizer)"]
        EQ --> QD["QAM Demapper<br/>(Hard Decision Slicer)"]
        QD --> BC["Bit Comparator &<br/>BER Monitor"]
    end

    subgraph CTRL ["Hardware-Aware Adaptive Controller"]
        SE["SNR Estimator<br/>(EVM / Pilot Variance)"]
        FSM["Controller FSM<br/>(IDLE, MEASURE, EVAL, DECIDE, CONFIG)"]
        LUT["Configuration LUT &<br/>Threshold Engine"]
        SE --> FSM
        FSM --> LUT
    end

    EQ -.->|"Equalized Pilot EVM"| SE
    LUT ==>|"mod_sel [1:0]"| QM
    LUT ==>|"mod_sel [1:0]"| QD
    LUT ==>|"prec_sel [2:0]"| IFFT
    LUT ==>|"prec_sel [2:0]"| FFT
    LUT ==>|"prec_sel [2:0]"| EQ
```

---

## 2. Transmitter Subsystem Architecture

### 2.1 Pseudo-Random Bit Sequence (PRBS) Generator (`tx/bit_generator.sv`)
- **Polynomial:** Generates deterministic high-entropy binary sequences using a Galois Linear Feedback Shift Register (LFSR) with characteristic polynomial $P(x) = x^{15} + x^{14} + 1$.
- **Rate Flexibility:** Produces a variable number of bits per clock cycle depending on `mod_sel`:
  - QPSK: 2 bits/cycle ($96$ bits/symbol).
  - 16-QAM: 4 bits/cycle ($192$ bits/symbol).
  - 64-QAM: 6 bits/cycle ($288$ bits/symbol).
- **Control:** Generates `tx_sof` (Start of Frame) and `tx_eol` (End of Line/Symbol) delimiters.

### 2.2 Adaptive QAM Mapper (`tx/qam_mapper.sv`)
Maps serial bit streams into complex constellation symbols $C = I + jQ$ using two's complement fixed-point representation $Q_{1.15}$:
- **QPSK ($M=4$):** Constellation alphabet $\{-A, +A\}$ where $A = 1/\sqrt{2} \approx 0.7071$.
- **16-QAM ($M=16$):** Constellation alphabet $\{-3A, -A, +A, +3A\}$ normalized by $1/\sqrt{10} \approx 0.3162$.
- **64-QAM ($M=64$):** Constellation alphabet $\{-7A, -5A, \dots, +7A\}$ normalized by $1/\sqrt{42} \approx 0.1543$.
- **Gray Encoding:** Enforces that adjacent constellation points differ by exactly 1 bit, minimizing bit error rate per symbol error.

### 2.3 Subcarrier Mapper (`tx/subcarrier_mapper.sv`)
Distributes complex data symbols, BPSK pilot symbols, and zero-padding into the 64 subcarrier bins of the IFFT input vector:
- **Index 0:** DC null subcarrier ($0 + j0$).
- **Indices 1 to 26:** Positive data subcarriers, with pilot tones inserted at $+7$ and $+21$.
- **Indices 27 to 37 (11 subcarriers):** High-frequency guard null subcarriers ($0 + j0$).
- **Indices 38 to 63:** Negative data subcarriers (mapped to two's complement FFT bins $N-26$ to $N-1$), with pilot tones at $-7$ (bin 57) and $-21$ (bin 43).

### 2.4 64-Point IFFT Processor (`compute/ifft_64.sv`)
Computes the Inverse Fast Fourier Transform utilizing the duality relationship:
$$\text{IDFT}\{X[k]\} = \frac{1}{N} \left[ \text{DFT}\{X^*[k]\} \right]^*$$
By conjugating the complex inputs (inverting the imaginary component), passing through the forward FFT engine, conjugating the output, and applying right-shift scaling by $\log_2(64) = 6$ bits, IFFT and FFT share the identical arithmetic butterfly pipeline.

### 2.5 Cyclic Prefix Inserter (`tx/cyclic_prefix_insert.sv`)
- **Buffer Architecture:** Dual-port circular RAM / FIFO of depth 64.
- **Operation:**
  1. As samples $0$ to $63$ exit the IFFT, they are simultaneously written into the circular RAM.
  2. Once sample $48$ is reached (address $64 - N_{\text{CP}} = 48$), the reader begins reading samples $48 \dots 63$ and streaming them to the output as the 16-sample Cyclic Prefix.
  3. The reader then loops to read samples $0 \dots 63$ as the OFDM payload body.
- **Output:** Total symbol duration of 80 complex samples per OFDM symbol.

---

## 3. Receiver Subsystem Architecture

### 3.1 Cyclic Prefix Remover (`rx/cyclic_prefix_remove.sv`)
- **Frame Synchronization:** Detects the start of the OFDM symbol boundary.
- **Discards:** Counts and discards the first $N_{\text{CP}} = 16$ samples corrupted by multipath delay spread.
- **Passes:** Forwards the subsequent $N = 64$ samples with an aligned `valid` strobe to the receiver FFT processor.

### 3.2 64-Point Adaptive FFT Engine (`compute/fft_64.sv`)
- **Architecture:** Radix-2 / Radix-$2^2$ pipelined streaming butterfly datapath.
- **Adaptive Precision Control:** Accepts `prec_sel[2:0]`. When operating in lower precision modes ($B < 16$), dynamic operand masking isolates the lower $(16 - B)$ bits of input data and intermediate butterfly registers to ground, suppressing gate switching and dynamic capacitance charging.
- **Stage Scaling:** Includes a conditional 1-bit right-shift arithmetic scaler at each stage to eliminate overflow while preserving high dynamic range.

### 3.3 Channel Estimator (`rx/channel_estimator.sv`)
- **Pilot Extraction:** Extracts the 4 received pilot subcarrier symbols $Y[k]$ at $k \in \{-21, -7, +7, +21\}$.
- **Least Squares (LS) Channel Frequency Response:**
  $$\hat{H}_p[k] = \frac{Y[k]}{X_p[k]} = Y[k] \cdot X_p^*[k] \quad (\text{since } |X_p[k]| = 1 \text{ for BPSK pilots})$$
- **Linear Frequency Interpolation:** Interpolates channel estimates across all 48 data subcarriers:
  $$\hat{H}[k] = \hat{H}_p[k_1] + \frac{k - k_1}{k_2 - k_1} \left( \hat{H}_p[k_2] - \hat{H}_p[k_1] \right)$$

### 3.4 Adaptive Channel Equalizer (`rx/channel_equalizer.sv`)
- **Zero-Forcing (ZF) Complex Equalization:**
  $$\hat{X}[k] = \frac{Y[k]}{\hat{H}[k]} = \frac{Y[k] \cdot \hat{H}^*[k]}{|\hat{H}[k]|^2}$$
- **Synthesizable Implementation:** Implemented via a fixed-point complex multiplier and a pipelined CORDIC reciprocal or inverse-magnitude lookup table.

### 3.5 Adaptive QAM Demapper (`rx/qam_demapper.sv`)
- Slices the equalized complex symbols $\hat{X}[k] = \hat{I} + j\hat{Q}$ into hard-decision binary bits based on the active `mod_sel`.
- Employs sign-bit threshold slicing for QPSK, 3-threshold slicing for 16-QAM, and 7-threshold slicing for 64-QAM.

---

## 4. Hardware-Aware Adaptive Controller Subsystem

```mermaid
stateDiagram-v2
    [*] --> IDLE
    IDLE --> MEASURE : Frame Start / Sync Detected
    MEASURE --> EVALUATE : Pilots Processed & SNR Calculated
    EVALUATE --> DECIDE : Lookup Optimal Configuration
    DECIDE --> CONFIGURE : Frame Boundary Strobe
    CONFIGURE --> RUN : Config Latched (mod_sel, prec_sel)
    RUN --> MONITOR : Data Payload Streaming
    MONITOR --> MEASURE : Next Preamble / Symbol
```

### 4.1 SNR Estimator (`controller/snr_estimator.sv`)
Estimates received channel SNR in fixed-point representation ($Q_{8.4}\text{ dB}$) from pilot subcarrier Error Vector Magnitude (EVM):
$$\hat{\sigma}_w^2 = \frac{1}{4} \sum_{p=1}^4 |Y_p - \hat{H}_p X_p|^2, \quad \hat{P}_s = \frac{1}{4} \sum_{p=1}^4 |\hat{H}_p X_p|^2, \quad \widehat{\text{SNR}} = \frac{\hat{P}_s}{\hat{\sigma}_w^2}$$

### 4.2 Configuration Engine and Lookup Logic (`controller/configuration_lut.sv`)
Pre-characterized Pareto-optimal configuration mapping implemented in pure synthesizable combinational logic:
```systemverilog
always_comb begin
    if (snr_q4 < SNR_TH_QPSK) begin
        next_mod_sel  = MOD_QPSK;
        next_prec_sel = PREC_8BIT;
    end else if (snr_q4 < SNR_TH_16QAM_LOW) begin
        next_mod_sel  = MOD_QPSK;
        next_prec_sel = PREC_10BIT;
    end else if (snr_q4 < SNR_TH_16QAM_HIGH) begin
        next_mod_sel  = MOD_16QAM;
        next_prec_sel = PREC_12BIT;
    end else if (snr_q4 < SNR_TH_64QAM_LOW) begin
        next_mod_sel  = MOD_16QAM;
        next_prec_sel = PREC_14BIT;
    end else begin
        next_mod_sel  = MOD_64QAM;
        next_prec_sel = PREC_16BIT;
    end
end
```

### 4.3 Safe Switching Protocol
Configuration registers (`mod_sel_reg`, `prec_sel_reg`) are double-buffered. An update request is only latched into the active datapath when `frame_boundary` is asserted by the cyclic prefix module, guaranteeing that in-flight OFDM symbols never experience mixed-precision or mid-frame constellation changes.
