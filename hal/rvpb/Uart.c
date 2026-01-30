#include "Uart.h"

#include "HalUart.h"

extern volatile PL011_t* Uart;  // hal/rvpb/Regs.c 에 정의된 Uart 변수를 가져옴.

void Hal_uart_init(void) {
  // Enable UART
  Uart->uartcr.bits.UARTEN = 0;  // UART 하드웨어 전체 Off
  Uart->uartcr.bits.TXE = 1;     // UART 출력 켜는 셋팅
  Uart->uartcr.bits.RXE = 1;     // UART 입력 켜는 셋팅
  Uart->uartcr.bits.UARTEN = 1;  // UART 하드웨어 전체 On
}

void Hal_uart_put_char(uint8_t ch) {
  while (Uart->uartfr.bits.TXFF);  // Wait until Tx buffer is empty
  Uart->uartdr.all = (ch & 0xFF);  // Tx (from board) 16-bit data
}

uint8_t Hal_uart_get_char(void) {
  uint32_t uartData;
  while (Uart->uartfr.bits.RXFE);

  uartData = Uart->uartdr.all;

  return (uint8_t)(uartData & 0xFF);
}