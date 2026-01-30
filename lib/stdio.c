#include "stdio.h"

#include "HalUart.h"
uint32_t putstr(const char* s) {
  uint32_t character = 0;

  while (*s) {
    Hal_uart_put_char(*s++);
    character++;
  }

  return character;
}