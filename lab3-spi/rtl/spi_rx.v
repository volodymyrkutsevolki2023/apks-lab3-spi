`timescale 1ns / 1ps

// SPI receiver: the MISO shift register of the master.
//
// Every `sample` pulse shifts the MISO level in from the right, so after DATA_WIDTH pulses the
// register holds the received byte with the first (most significant) bit on top. The master's
// control FSM (spi_master) issues the pulses on the sampling edge of SCK for the current mode.
module spi_rx #(
    parameter integer DATA_WIDTH = 8           // bits per transfer
) (
    input  wire                  clk,          // system clock
    input  wire                  rst_n,        // asynchronous reset, active low
    input  wire                  sample,       // capture MISO now
    input  wire                  miso,         // serial input from the slave
    output reg  [DATA_WIDTH-1:0] data          // bits received so far, MSB first
);

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n)
            data <= {DATA_WIDTH{1'b0}};
        else if (sample)
            data <= {data[DATA_WIDTH-2:0], miso};
    end

endmodule
