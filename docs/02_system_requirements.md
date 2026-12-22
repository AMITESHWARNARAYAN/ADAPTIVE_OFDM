# System Requirements & Mathematical Formulation

**Project:** Adaptive RTL-Based OFDM Transceiver  
**Document:** System Requirements and Optimization Specification  
**Status:** Approved Architectural Baseline  

---

## 1. Problem Formulation and Optimization Objective

The primary objective of the adaptive OFDM transceiver is to minimize energy consumed per useful transmitted bit while strictly satisfying communication quality of service (QoS) and timing constraints across time-varying wireless channels.

### 1.1 Mathematical Optimization Formulation
Let $\mathbf{c} \in \mathcal{C}$ denote a joint transceiver configuration vector defined as:
$$\mathbf{c} = (M, B, \kappa)$$
where:
- $M \in \{4, 16, 64\}$ denotes the modulation constellation order (QPSK, 16-QAM, 64-QAM).
- $B \in \{8, 10, 12, 14, 16\}$ denotes the numerical bit precision (word-length) of the fixed-point datapath.
- $\kappa \in \{\text{SDF\_PIPE}, \text{FOLDED}\}$ represents the FFT hardware processing configuration.

Let $\gamma$ denote the instantaneous received channel Signal-to-Noise Ratio (SNR).

The optimization problem is formulated as:
$$\min_{\mathbf{c} \in \mathcal{C}} E_{\text{bit}}(\mathbf{c}, \gamma) = \frac{P_{\text{total}}(\mathbf{c}) \cdot T_{\text{symbol}}}{N_{\text{bits}}(\mathbf{c})}$$
subject to:
1. **Bit Error Rate Constraint:**
   $$\text{BER}(\mathbf{c}, \gamma) \le \text{BER}_{\text{target}}$$
2. **Throughput Constraint:**
   $$R(\mathbf{c}) \ge R_{\text{min}}$$
3. **Processing Latency Constraint:**
   $$L(\mathbf{c}) \le L_{\text{max}}$$

where:
- $N_{\text{bits}}(\mathbf{c}) = N_{\text{data}} \cdot \log_2 M$ is the number of useful information bits transmitted per OFDM symbol ($N_{\text{data}} = 48$).
- $T_{\text{symbol}} = (N + N_{\text{CP}}) \cdot T_{\text{clk}} = 80 \cdot T_{\text{clk}}$ is the time required to transmit/process one OFDM symbol.
- $P_{\text{total}}(\mathbf{c}) = P_{\text{dyn}}(\mathbf{c}) + P_{\text{stat}}(\mathbf{c})$ is the total transceiver power consumption.
- Dynamic power $P_{\text{dyn}} \approx \alpha(B, \kappa) \cdot C_{\text{eff}} \cdot V_{dd}^2 \cdot f_{\text{clk}}$.
- Latency $L(\mathbf{c})$ is the cycle latency from input sample valid to recovered bit valid.

---

## 2. Engineering Trade-off Analysis

The four optimization metrics—**Energy per bit ($E_{\text{bit}}$)**, **Throughput ($R$)**, **Latency ($L$)**, and **Error Rate ($\text{BER}$)**—cannot be simultaneously minimized:

1. **Modulation vs. Noise vs. Power:**
   - Increasing modulation order from QPSK ($M=4$) to 64-QAM ($M=64$) increases spectral efficiency by $3\times$ (from $96$ to $288$ bits per OFDM symbol).
   - However, 64-QAM has a Euclidean minimum distance $d_{\text{min}}$ that is $\sqrt{21} \approx 4.58\times$ smaller than QPSK for normalized symbol energy.
   - To prevent an error floor under 64-QAM, arithmetic quantization noise variance $\sigma_q^2(B)$ must be kept extremely small, which necessitates high datapath word-lengths ($B \ge 14\text{ bits}$).
   - Running at 16-bit word-length drives multiplier switching energy up by $(16/8)^2 = 4\times$ compared to 8-bit precision.

2. **Precision vs. Channel Noise:**
   - At low SNR ($\gamma < 10\text{ dB}$), thermal channel noise dominates over quantization noise by orders of magnitude ($\sigma_{\text{channel}}^2 \gg \sigma_q^2(B=8)$).
   - In this regime, using 16-bit precision wastes dynamic power with zero improvement in BER.
   - Scaling down to $B=8$ or $B=10$ bits yields substantial energy savings while satisfying $\text{BER} \le \text{BER}_{\text{target}}$.

3. **FFT Topology: Pipelined Streaming (SDF) vs. Folded Memory-Based:**
   - **Radix-$2^2$ SDF:** Constant throughput ($1$ sample/cycle), latency $\approx 64$ clock cycles, but requires $\log_2 N = 6$ butterfly stages.
   - **Folded Memory-Based:** Minimal area (1 butterfly unit and RAM), but requires $32 \times 6 = 192$ cycles per symbol. If clock frequency is increased by $3\times$ to sustain the same sample rate, dynamic power increases linearly, neutralizing the area advantage.

### Defensible Selection Strategy
The controller executes a **two-tier constrained Pareto optimization**:
- **Step 1 (Feasibility Filter):** At the estimated SNR $\hat{\gamma}$, eliminate all configurations $\mathbf{c}$ where $\text{BER}(\mathbf{c}, \hat{\gamma}) > \text{BER}_{\text{target}}$ or $R(\mathbf{c}) < R_{\text{min}}$.
- **Step 2 (Energy Minimization):** From the remaining feasible set $\mathcal{C}_{\text{feasible}}$, select the configuration $\mathbf{c}^*$ that minimizes $E_{\text{bit}}(\mathbf{c})$.
- **Step 3 (Hysteresis & Stability):** A hysteresis margin $\Delta \gamma_{\text{hyst}} = 1.0\text{ dB}$ is applied to threshold switching to prevent rapid toggling near boundary states.

---

## 3. System Parameter Specifications

| Parameter | Specification | Technical Justification |
|---|---|---|
| **FFT Size ($N$)** | 64 points | Standard wireless baseband size (IEEE 802.11a/g); enables low latency, high subcarrier orthogonality, and rapid simulation turn-around. |
| **Active Subcarriers** | 52 subcarriers | Composed of 48 data subcarriers and 4 pilot subcarriers ($\pm 7, \pm 21$). |
| **DC Subcarrier** | 1 subcarrier (index 0) | Null subcarrier to eliminate DC offset and LO leakage. |
| **Guard Subcarriers** | 11 subcarriers | Spectral confinement and anti-aliasing guard bands (subcarriers 27 to 37 null). |
| **Cyclic Prefix ($N_{\text{CP}}$)** | 16 samples | $N_{\text{CP}} / N = 1/4$, guaranteeing zero ISI/ICI for multipath delay spreads up to $16 \cdot T_{\text{clk}}$ (e.g., $320\text{ ns}$ at $50\text{ MHz}$). |
| **Total Symbol Duration** | 80 samples | $64 + 16 = 80$ sample periods per OFDM symbol. |
| **Supported Modulations** | QPSK, 16-QAM, 64-QAM | Dynamically selectable: 2, 4, and 6 bits/subcarrier. |
| **Datapath Word-Lengths** | 8, 10, 12, 14, 16 bits | Two's complement signed fixed-point representation $Q_{1.(B-1)}$. |
| **Target Clock Frequency** | $50\text{ MHz}$ to $100\text{ MHz}$ | Standard FPGA target (Artix-7 / Spartan-7) and OpenLane SKY130 standard cell timing. |
| **Throughput Range** | $60\text{ Mbps}$ to $180\text{ Mbps}$ at $50\text{ MHz}$ | $N_{\text{data}} \cdot \log_2 M / (80 \cdot 20\text{ ns})$. QPSK: $60\text{ Mbps}$; 16-QAM: $120\text{ Mbps}$; 64-QAM: $180\text{ Mbps}$. |
| **Target BER ($\text{BER}_{\text{target}}$)** | $10^{-3}$ (uncoded raw) | Standard threshold for baseband transceivers prior to Forward Error Correction (FEC). |
| **Channel Scenarios** | AWGN, Rayleigh Fading | Rayleigh multipath profile with exponential power delay profile (PDP) and configurable SNR ($0$ to $35\text{ dB}$). |

---

## 4. Hardware Interface Specifications

All transceiver submodules utilize standard latency-insensitive synchronous handshake interfaces:

### 4.1 AXI4-Stream-Style Data Interface
- `clk`: System clock (rising-edge triggered).
- `rst_n`: Synchronous active-low reset.
- `in_data`: Input data vector.
- `in_valid`: Handshake flag indicating valid upstream data.
- `in_ready`: Handshake backpressure flag indicating downstream module can accept data.
- `in_last`: Symbol / frame boundary delimiter.
- `out_data`: Output data vector.
- `out_valid`: Handshake output valid.
- `out_ready`: Handshake input ready from downstream sink.
- `out_last`: Output frame / symbol boundary flag.

### 4.2 Configuration and Control Interface
- `mod_sel[1:0]`: Modulation selection (`2'b00`: QPSK, `2'b01`: 16-QAM, `2'b10`: 64-QAM).
- `prec_sel[2:0]`: Word-length selection (`3'b000`: 8-bit, `3'b001`: 10-bit, `3'b010`: 12-bit, `3'b011`: 14-bit, `3'b100`: 16-bit).
- `fft_cfg_sel`: FFT configuration selector (pipelined streaming vs. folded/truncated mode).
- `config_valid`: Strobe indicating new configuration is requested.
- `config_ready`: Acknowledgment from datapath that configuration has been safely latched at a frame boundary.
- `frame_boundary`: Single-cycle strobe asserting at the exact boundary between OFDM frames.

---

## 5. Verification Acceptance Criteria

1. **Software Reference Model (Python):**
   - End-to-end bit-accurate generation of transmit frames, IFFT, channel corruption, FFT, LS estimation, equalization, and demapping.
   - Monte-Carlo simulation reproducing theoretical BER vs. SNR curves within $\pm 0.2\text{ dB}$ for AWGN and Rayleigh channels.
   - Comprehensive fixed-point emulation characterizing $E_{\text{bit}}$ and BER degradation for all 15 permutations of $(M, B)$.
2. **SystemVerilog RTL Implementation:**
   - Synthesizable, lint-clean SystemVerilog matching the software fixed-point model bit-for-bit or within specified rounding bounds.
   - Verified in Icarus Verilog 12.0 testbenches with self-checking assertions and zero error flags.
3. **Synthesis & Hardware Evaluation:**
   - Yosys FPGA synthesis targeting Xilinx Series-7 (`synth_xilinx -family xc7`) reporting LUT, FF, DSP48, and BRAM utilization.
   - OpenLane / SKY130 standard cell synthesis flow reporting silicon area ($\mu\text{m}^2$) and estimated cell power.
