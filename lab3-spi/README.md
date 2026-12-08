# Lab 3: SPI master on an FPGA (Verilog)

SPI master with separate transmit and receive shift registers, a control FSM that generates SCK and
SS_n, and support for all four SPI modes (CPOL/CPHA). Words are 8 bits, MSB first.

| Path | Contents |
| --- | --- |
| `rtl/spi_master.v` | Control FSM, half-period timer, SCK/SS_n generation; instantiates Tx and Rx |
| `rtl/spi_tx.v` | Transmitter: MOSI shift register |
| `rtl/spi_rx.v` | Receiver: MISO shift register |
| `tb/tb_spi_master.v` | Self-checking testbench with a behavioural SPI slave |
| `sim/` | Simulation script and GTKWave views (`wave_mode0..3.gtkw`, `wave_overview.gtkw`) |
| `syn/` | Yosys + nextpnr flow for Lattice iCE40 HX8K |
| `docs/` | Waveform screenshots |

## Interface

| Port | Direction | Meaning |
| --- | --- | --- |
| `clk`, `rst_n` | in | System clock, asynchronous active-low reset |
| `cpol`, `cpha` | in | SPI mode, latched on `start`; must be stable one clock before `start` |
| `start`, `tx_data` | in | Start a transfer of `tx_data` (ignored while `busy`) |
| `rx_data`, `done`, `busy` | out | Received word, one-clock completion pulse, transfer in progress |
| `sck`, `ss_n`, `mosi`, `miso` | bus | SPI bus |

SCK = f_clk / (2 * CLK_DIV). The parameter `CLK_DIV` (>= 1) sets the bus speed.

## Running

The tools come from the [OSS CAD Suite](https://github.com/YosysHQ/oss-cad-suite-build) (Icarus
Verilog, GTKWave, Yosys, nextpnr) and must be on `PATH`.

```sh
sh sim/run_sim.sh            # 148 transfers in all four modes, prints TEST PASSED
sh sim/run_sim.sh 1          # the same at the fastest SCK, f_clk / 2
gtkwave sim/spi_master.vcd sim/wave_mode0.gtkw
sh syn/run_synth.sh          # resources and Fmax on iCE40 HX8K
```

## Results

Simulation (f_clk = 50 MHz, CLK_DIV = 4, SCK = 6.25 MHz): 148 transfers, 0 data errors, 0 timing errors.

Synthesis for iCE40 HX8K (ct256): 37 LUT4, 40 flip-flops, 3 carry cells, 59 of 7680 logic cells;
Fmax after routing 187.58 MHz, so SCK can reach about 93 MHz with CLK_DIV = 1.
