module uart_loopback (
    input  wire UART_RX,
    output wire UART_TX
);

    assign UART_TX = UART_RX;

endmodule