#include <stdint.h>

#include "HalUart.h"
#include "stdio.h"

static void Hw_init(void);

void main(void) {
  Hw_init();
  putstr("Hello World!\n");

  uint32_t i = 100;
  while (i--) {
    uint8_t character = Hal_uart_get_char();
    Hal_uart_put_char(character);
  }
}

static void Hw_init(void) { Hal_uart_init(); }