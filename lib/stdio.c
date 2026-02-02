#include "stdio.h"

#include "HalUart.h"

#define PRINTF_BUF_LEN 1024

static char printf_buf[PRINTF_BUF_LEN];  // 1KB

uint32_t putstr(const char* s) {
  uint32_t character = 0;

  while (*s) {
    Hal_uart_put_char(*s++);
    character++;
  }

  return character;
}
uint32_t debug_printf(const char* format, ...) {
  va_list args;
  va_start(args, format);
  vsprintf(printf_buf, format, args);
  va_end(args);

  return putstr(printf_buf);
}
uint32_t vsprintf(char* buf, const char* format, va_list arg) {
  uint32_t c = 0;

  char ch;
  char* str;
  uint32_t uint;
  uint32_t hex;

  for (uint32_t i = 0; format[i]; i++) {
    if (format[i] == '%') {
      i++;
      switch (format[i]) {
        case 'c':
          ch = (char)va_arg(arg, int32_t);
          buf[c++] = ch;
          break;
        case 's':
          str = (char*)va_arg(arg, char*);
          if (str == NULL) {
            str = "(null)";
          }
          while (*str) {
            buf[c++] = (*str++);
          }
          break;
        case 'u':
          uint = (uint32_t)va_arg(arg, uint32_t);
          c += utoa(&buf[c], uint, utoa_dec);
          break;
        case 'x':
          hex = (uint32_t)va_arg(arg, uint32_t);
          c += utoa(&buf[c], hex, utoa_hex);
          break;
      }
    } else {
      buf[c++] = format[i];
    }
  }

  if (c >= PRINTF_BUF_LEN) {
    buf[0] = '\0';
    return 0;
  }

  buf[c] = '\0';
  return c;
}
uint32_t utoa(char* buf, uint32_t val, utoa_t base) {
  const char asciibase = 'a';  // 16진수에서 10 이상 값이 나왔을 때 a b c d 같은
                               // 문자를 만들기 위한 기준 문자.

  uint32_t c = 0;
  int32_t idx = 0;
  char tmp[11];  // 숫자를 거꾸로 저장할 임시 버퍼로, 32 Bit 기준의 데이터는 10
                 // 진수로 10자리라서 11 개의 버퍼로 충분.

  do {  // do-while 을 쓰는 이유는 0이 입력되어도 처리되어야 하기 때문.
    uint32_t t = val % (uint32_t)base;  // 가장 마지막 자리의 수 파악.
    if (t >= 10) {  // t 가 10 이상이라면 16 진수라는 의미이므로, 문자 a, b, c
                    // 등으로 바꿔야 함.
      t += asciibase - '0' - 10;  // 10 만큼 빼고 남은 값 만큼, a, b, c 들 중의
                                  // 문자 중 어디에 대응되는지 체크
    }
    tmp[idx] = (t + '0');  // 다시 ASCII 코드로 바꿔서 저장.
    val /= base;           // 다음 몫에 해당되는 부분으로 넘아가서 반복 수행.
    idx++;
  } while (val);

  // reverse
  idx--;
  while (idx >= 0) {
    buf[c++] = tmp[idx];
    idx--;
  }

  return c;  // buf 에 저장한 문자열 길이 반환
}