// Self-checking testbench for spi_master.
//
// The testbench plays the environment of the master:
//   - generates the 50 MHz system clock and the reset;
//   - feeds words to the transmitter through tx_data/start;
//   - models the other device on the bus: a behavioural SPI slave that captures MOSI and answers
//     on MISO, written independently of the RTL, so it checks the receiver too.
// Every transfer is checked in both directions, and the slave also checks the bus timing: 16 SCK
// edges per word, half an SCK period between edges, the SS_n setup time and the SCK idle level.
// All four SPI modes run with directed words and with pseudo-random words.
`timescale 1ns / 1ps

module tb_spi_master;

    localparam integer DATA_WIDTH       = 8;
    parameter  integer CLK_DIV          = 4;                  // SCK = 50 MHz / 8 = 6.25 MHz by default
    localparam real    CLK_PERIOD_NS    = 20.0;               // 50 MHz system clock
    localparam real    HALF_SCK_NS      = CLK_DIV * CLK_PERIOD_NS;
    localparam integer EDGES            = 2 * DATA_WIDTH;
    localparam integer RANDOM_TRANSFERS = 32;                 // per mode, after the directed words
    localparam integer DIRECTED         = 5;
    localparam integer SEED             = 12;                 // variant number

    // DUT signals
    reg                   clk = 1'b0;
    reg                   rst_n = 1'b0;
    reg                   cpol = 1'b0;
    reg                   cpha = 1'b0;
    reg                   start = 1'b0;
    reg  [DATA_WIDTH-1:0] tx_data = {DATA_WIDTH{1'b0}};
    wire [DATA_WIDTH-1:0] rx_data;
    wire                  busy, done, sck, ss_n, mosi, miso;

    spi_master #(.DATA_WIDTH(DATA_WIDTH), .CLK_DIV(CLK_DIV)) dut (
        .clk(clk), .rst_n(rst_n), .cpol(cpol), .cpha(cpha), .start(start), .tx_data(tx_data),
        .rx_data(rx_data), .busy(busy), .done(done), .sck(sck), .ss_n(ss_n), .mosi(mosi), .miso(miso)
    );

    always #(CLK_PERIOD_NS / 2) clk = ~clk;

    // ---------------------------------------------------------------- behavioural SPI slave
    reg  [DATA_WIDTH-1:0] slave_reply;      // word the slave sends during the next transfer
    reg  [DATA_WIDTH-1:0] slave_out;        // slave transmit shift register
    reg  [DATA_WIDTH-1:0] slave_received;   // bits the slave captured from MOSI
    reg                   miso_bit;
    integer               slave_edges;      // SCK edges seen while selected
    integer               timing_errors;    // bus timing violations seen by the slave
    realtime              last_event;       // time of the SS_n fall or of the previous SCK edge

    assign miso = ss_n ? 1'bz : miso_bit;   // the slave releases MISO when not selected

    always @(negedge ss_n) begin
        slave_out      = slave_reply;
        slave_received = {DATA_WIDTH{1'b0}};
        slave_edges    = 0;
        last_event     = $realtime;
        if (!cpha) begin                     // CPHA = 0: first bit valid before the first edge
            miso_bit  = slave_out[DATA_WIDTH-1];
            slave_out = slave_out << 1;
        end
    end

    always @(sck) begin
        if (!ss_n) begin
            if ($realtime - last_event != HALF_SCK_NS) begin
                timing_errors = timing_errors + 1;
                $display("  timing error: %0.1f ns since the previous bus event, expected %0.1f ns",
                         $realtime - last_event, HALF_SCK_NS);
            end
            last_event  = $realtime;
            slave_edges = slave_edges + 1;
            // A leading edge leaves the idle level. CPHA = 0 samples on it, CPHA = 1 shifts on it.
            if ((sck != cpol) != cpha) begin
                slave_received = {slave_received[DATA_WIDTH-2:0], mosi};
            end else begin
                miso_bit  = slave_out[DATA_WIDTH-1];
                slave_out = slave_out << 1;
            end
        end
    end

    // ---------------------------------------------------------------- stimulus and checks
    integer transfers = 0;
    integer errors    = 0;
    integer seed      = SEED;

    task transfer(input [DATA_WIDTH-1:0] master_word, input [DATA_WIDTH-1:0] slave_word,
                  input show);
        reg ok;
        begin
            slave_reply = slave_word;
            @(negedge clk);
            tx_data = master_word;
            start   = 1'b1;
            @(negedge clk);
            start   = 1'b0;
            @(posedge done);
            @(negedge clk);
            ok = (rx_data == slave_word) && (slave_received == master_word) && (slave_edges == EDGES)
                 && (sck == cpol);
            transfers = transfers + 1;
            if (!ok)
                errors = errors + 1;
            if (show || !ok)
                $display("  mode %0d  MOSI %h -> slave got %h | MISO %h -> master got %h | edges %0d  %s",
                         {cpol, cpha}, master_word, slave_received, slave_word, rx_data, slave_edges,
                         ok ? "OK" : "FAIL");
            wait (!busy);
        end
    endtask

    task run_mode(input mode_cpol, input mode_cpha);
        reg [DATA_WIDTH-1:0] directed_master [0:DIRECTED-1];
        reg [DATA_WIDTH-1:0] directed_slave  [0:DIRECTED-1];
        integer index, errors_before;
        begin
            directed_master[0] = 8'hA5; directed_slave[0] = 8'h5A;
            directed_master[1] = 8'h3C; directed_slave[1] = 8'hC3;
            directed_master[2] = 8'h12; directed_slave[2] = 8'h21;
            directed_master[3] = 8'h00; directed_slave[3] = 8'hFF;
            directed_master[4] = 8'hFF; directed_slave[4] = 8'h00;
            cpol = mode_cpol;
            cpha = mode_cpha;
            repeat (2) @(negedge clk);              // let SCK settle to the new idle level
            errors_before = errors + timing_errors;
            $display("SPI mode %0d (CPOL=%0d, CPHA=%0d):", {mode_cpol, mode_cpha}, mode_cpol, mode_cpha);
            for (index = 0; index < DIRECTED; index = index + 1)
                transfer(directed_master[index], directed_slave[index], 1'b1);
            for (index = 0; index < RANDOM_TRANSFERS; index = index + 1)
                transfer($random(seed), $random(seed), 1'b0);
            $display("  %0d transfers (%0d directed, %0d random), errors: %0d", DIRECTED + RANDOM_TRANSFERS,
                     DIRECTED, RANDOM_TRANSFERS, errors + timing_errors - errors_before);
        end
    endtask

    initial begin
        $dumpfile("spi_master.vcd");
        $dumpvars(0, tb_spi_master);
        timing_errors = 0;
        $display("tb_spi_master: f_clk = %0.0f MHz, CLK_DIV = %0d, SCK = %0.2f MHz",
                 1000.0 / CLK_PERIOD_NS, CLK_DIV, 1000.0 / (2 * HALF_SCK_NS));
        #(5 * CLK_PERIOD_NS) rst_n = 1'b1;
        run_mode(1'b0, 1'b0);
        run_mode(1'b0, 1'b1);
        run_mode(1'b1, 1'b0);
        run_mode(1'b1, 1'b1);
        if (errors == 0 && timing_errors == 0)
            $display("TEST PASSED: %0d transfers, 0 data errors, 0 timing errors", transfers);
        else
            $display("TEST FAILED: %0d transfers, %0d data errors, %0d timing errors", transfers, errors,
                     timing_errors);
        $finish;
    end

endmodule
