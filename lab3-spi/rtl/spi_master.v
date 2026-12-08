`timescale 1ns / 1ps

// SPI master: control FSM, SCK generator and the transmit/receive shift registers.
//
// One `start` pulse sends `tx_data` on MOSI and receives a word of the same width from MISO,
// MSB first, in any of the four SPI modes:
//
//   mode  CPOL CPHA  SCK idle  MOSI changes on      MISO sampled on
//    0     0    0     low      trailing (falling)   leading (rising)
//    1     0    1     low      leading  (rising)    trailing (falling)
//    2     1    0     high     trailing (rising)    leading (falling)
//    3     1    1     high     leading  (falling)   trailing (rising)
//
// SCK runs at f_clk / (2 * CLK_DIV). SS_n goes low half an SCK period before the first edge and
// returns high half a period after the last one, then stays high for another half period before
// the next transfer may start.
module spi_master #(
    parameter integer DATA_WIDTH = 8,          // bits per transfer
    parameter integer CLK_DIV    = 4           // system clocks per half SCK period, >= 1
) (
    input  wire                  clk,          // system clock
    input  wire                  rst_n,        // asynchronous reset, active low
    // user side
    // The mode must be stable for at least one clock before `start`: SCK moves to the new idle
    // level one clock after `cpol` changes, and that must happen before SS_n falls.
    input  wire                  cpol,         // SCK idle level, latched when a transfer starts
    input  wire                  cpha,         // 0: sample on the leading edge, 1: on the trailing one
    input  wire                  start,        // begin a transfer (ignored while busy)
    input  wire [DATA_WIDTH-1:0] tx_data,      // word to send, latched with `start`
    output reg  [DATA_WIDTH-1:0] rx_data,      // last word received, valid from `done`
    output reg                   busy,         // transfer in progress
    output reg                   done,         // one-clock pulse: transfer finished
    // SPI bus
    output reg                   sck,          // serial clock
    output reg                   ss_n,         // slave select, active low
    output wire                  mosi,         // master out, slave in
    input  wire                  miso          // master in, slave out
);

    localparam integer EDGES  = 2 * DATA_WIDTH;                 // SCK edges per transfer
    localparam integer DIV_W  = (CLK_DIV > 1) ? $clog2(CLK_DIV) : 1;
    localparam integer EDGE_W = $clog2(EDGES + 1);

    // FSM states. In S_TRANSFER an SCK edge comes at the end of every half period, so its first
    // half period is the SS_n setup time.
    localparam [1:0] S_IDLE     = 2'd0,        // bus idle, waiting for `start`
                     S_TRANSFER = 2'd1,        // SS_n low, SCK toggling, bits moving both ways
                     S_HOLD     = 2'd2,        // last edge done, SS_n still low for half a period
                     S_GAP      = 2'd3;        // SS_n high for half a period before the next start

    reg [1:0]        state;
    reg [DIV_W-1:0]  div_cnt;                  // counts system clocks within half an SCK period
    reg [EDGE_W-1:0] edge_cnt;                 // SCK edges generated so far in this transfer
    reg              cpol_q, cpha_q;           // SPI mode of the current transfer

    wire [DATA_WIDTH-1:0] rx_shift;            // receiver register contents

    // Half-period timer: one tick every CLK_DIV system clocks while the FSM is active.
    wire half_tick = (div_cnt == CLK_DIV - 1);

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n)
            div_cnt <= {DIV_W{1'b0}};
        else if (state == S_IDLE || half_tick)
            div_cnt <= {DIV_W{1'b0}};
        else
            div_cnt <= div_cnt + 1'b1;
    end

    // Edge classification. Even-numbered edges (0, 2, ...) are leading edges: SCK leaves its idle
    // level. CPHA selects which kind samples MISO and which shifts MOSI.
    wire sck_edge   = (state == S_TRANSFER) && half_tick;
    wire leading    = ~edge_cnt[0];
    wire last_edge  = (edge_cnt == EDGES - 1);
    wire first_edge = (edge_cnt == 0);
    wire sample     = sck_edge && (cpha_q ? !leading : leading);
    // CPHA = 0: the first bit is already on MOSI when SS_n falls, the rest follow trailing edges.
    // CPHA = 1: every leading edge presents a bit; the first one is on MOSI already, so no shift.
    wire shift      = sck_edge && (cpha_q ? (leading && !first_edge) : (!leading && !last_edge));
    wire load       = (state == S_IDLE) && start;

    spi_tx #(.DATA_WIDTH(DATA_WIDTH)) u_tx (
        .clk(clk), .rst_n(rst_n), .load(load), .shift(shift), .data(tx_data), .mosi(mosi)
    );

    spi_rx #(.DATA_WIDTH(DATA_WIDTH)) u_rx (
        .clk(clk), .rst_n(rst_n), .sample(sample), .miso(miso), .data(rx_shift)
    );

    // Control FSM
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state    <= S_IDLE;
            edge_cnt <= {EDGE_W{1'b0}};
            cpol_q   <= 1'b0;
            cpha_q   <= 1'b0;
            sck      <= 1'b0;
            ss_n     <= 1'b1;
            busy     <= 1'b0;
            done     <= 1'b0;
            rx_data  <= {DATA_WIDTH{1'b0}};
        end else begin
            done <= 1'b0;
            case (state)
                S_IDLE: begin
                    sck <= cpol;                           // idle level follows the mode input
                    if (start) begin
                        cpol_q   <= cpol;
                        cpha_q   <= cpha;
                        ss_n     <= 1'b0;
                        busy     <= 1'b1;
                        edge_cnt <= {EDGE_W{1'b0}};
                        state    <= S_TRANSFER;
                    end
                end
                S_TRANSFER:
                    if (half_tick) begin
                        sck      <= ~sck;
                        edge_cnt <= edge_cnt + 1'b1;
                        if (last_edge)
                            state <= S_HOLD;
                    end
                S_HOLD:
                    if (half_tick) begin
                        ss_n    <= 1'b1;
                        rx_data <= rx_shift;
                        done    <= 1'b1;
                        state   <= S_GAP;
                    end
                S_GAP:
                    if (half_tick) begin
                        busy  <= 1'b0;
                        state <= S_IDLE;
                    end
                default:
                    state <= S_IDLE;
            endcase
        end
    end

endmodule
