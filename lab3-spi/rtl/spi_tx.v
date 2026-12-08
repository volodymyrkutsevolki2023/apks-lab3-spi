`timescale 1ns / 1ps

// SPI transmitter: the MOSI shift register of the master.
//
// The byte is loaded in parallel when a transfer starts and leaves MSB first. MOSI always shows
// the top bit of the register, and every `shift` pulse moves the next bit up. When the pulses come
// is decided by the master's control FSM (spi_master), which knows the SPI mode.
module spi_tx #(
    parameter integer DATA_WIDTH = 8           // bits per transfer
) (
    input  wire                  clk,          // system clock
    input  wire                  rst_n,        // asynchronous reset, active low
    input  wire                  load,         // copy `data` into the shift register
    input  wire                  shift,        // present the next bit on MOSI
    input  wire [DATA_WIDTH-1:0] data,         // byte to send, sampled on `load`
    output wire                  mosi          // serial output, MSB first
);

    reg [DATA_WIDTH-1:0] shift_reg;            // bits not yet sent, current bit on top

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n)
            shift_reg <= {DATA_WIDTH{1'b0}};
        else if (load)
            shift_reg <= data;
        else if (shift)
            shift_reg <= {shift_reg[DATA_WIDTH-2:0], 1'b0};
    end

    assign mosi = shift_reg[DATA_WIDTH-1];

endmodule
