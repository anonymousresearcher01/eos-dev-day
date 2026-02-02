# UART 를 이용한 printf 제작
본 실습은 UART 의 데이터 송/수신 능력을 바탕으로 C 언어에서 사용하는 `printf()` 함수를 모방한 `debug_printf()` 를 제작하는 것이다. 본 실습에서 구현하고자 하는 `debug_printf()` 는 여러 개의 가변 인자들을 받아서 `vsprintf()` 를 내부적으로 호출하여 처리하는 로직을 갖는다.
특별히, `vsprintf()` 함수에서는 **%c, %u, %x, %s** 처럼 부가 옵션이 없는 서식 형식만 지원하는 것으로 한다.

## 1. `debug_printf()` 인터페이스 구현
`lib/stdio.h` 에 `debug_printf()` 의 선언을 한다. 뿐만 아니라 `debug_printf()` 에서 내부적으로 사용할 `vsprintf()` 와 `utoa()` 함수 그리고 `utoa_t` 구조체를 선언해둔다.

```h
#ifndef LIB_STDIO_H
#define LIB_STDIO_H
#include <stdint.h>

#include "stdarg.h"
typedef enum utoa_t {
  utoa_dec = 10,
  utoa_hex = 16,
} utoa_t;

uint32_t putstr(const char* s);
uint32_t debug_printf(const char* format, ...);
uint32_t vsprintf(char* buf, const char* format, va_list arg);
uint32_t utoa(char* buf, uint32_t val, utoa_t base);

#endif /* LIB_STDIO_H_ */
```

## 2. `debug_printf()` 구현체 작성
우선, 가변인자 처리를 위해 컴파일러 빌트인 함수를 제공하는 기능을 `include/stdarg.h` 파일에 작성한다. 참고로, 아래 코드는 GCC 표준 라이브러리 패키지에서 복사해 온 일부 코드이다. 

```h
#ifndef INCLUDE_STDARG_H
#define INCLUDE_STDARG_H
typedef __builtin_va_list va_list;

#define va_start(v, l) __builtin_va_list(v, l);
#define va_end(v) __builtin_va_end(v);
#define va_arg(v, l) __builtin_va_arg(v, l);
#endif /* INCLUDE_STDARG_H_ */
```


다음, `lib/stdio.c` 에 `debug_printf()` 정의를 아래와 같이 작성한다.
```c
#define PRINTF_BUF_LEN 1024
static char printf_buf[PRINTF_BUF_LEN];  // 1KB
...
(중략)
...
uint32_t debug_printf(const char* format, ...) {
  va_list args;
  va_start(args, format);
  vsprintf(printf_buf, format, args);
  va_end(args);

  return putstr(printf_buf);
}
```

실제 문자열을 처리하는 구체적 로직은 `vsprintf()` 내부에서 이루어지고, 여기서는 가변 인자를 처리하기 위한 명령어가 작성되어 있다.

## 3. `vsprintf()` 제작.
```c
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
```

이 함수는 가변 인자 정보를 담고 있는 `va_list` 타입의 파라미터 (**arg**) 를 받아서 처리한다. 구체적 처리 사례는 위에서 언급했듯, **%c, %u, %x, %s** 에만 한정되어 있다. 
이 함수는 Call-by-reference 을 따라, 첫 번째 파라미터인 `buf` 에 출력할 문자열이 담겨서 리턴하고 있다. 
- `%c`: ASCII 문자 한 개를 그대로 출력하기 위해서, va_list 에서 파라미터 한 개를 읽고 buf 에 추가하는 과정을 담고 있다.
- `%s`: %c 의 반복 확장으로 NULL 이 나오게 되는 예외 상황까지 고려되어 있다.
- `%u, %x`: 부호없는 10진수와 16진수 출력을 위해, `utoa()` 함수를 공통으로 사용하고 있다. 


## 4. `utoa()` 함수 작성
`utoa()` 함수는 문자열을 리턴해야 하기 때문에 마찬가지로 첫 번째 파라미터를 리턴 포인터로 사용한다. 두 번째는 파라미터로는 문자열로 바꿀 원본 숫자 데이터이고, 세 번째 데이터는 10진수인지 16진수인지를 표시하는 정보가 담겨있다.

```c
uint32_t utoa(char* buf, uint32_t val, utoa_t base) {
  uint32_t c = 0;
  int32_t idx = 0;
  char tmp[11];  // 숫자를 거꾸로 저장할 임시 버퍼로, 32 Bit 기준의 데이터는 10
                 // 진수로 10자리라서 11 개의 버퍼로 충분.

  do {  // do-while 을 쓰는 이유는 0이 입력되어도 처리되어야 하기 때문.
    uint32_t t = val % (uint32_t)base;  // 가장 마지막 자리의 수 파악.
    if (t >= 10) {  // t 가 10 이상이라면 16 진수라는 의미이므로, 문자 a, b, c
                    // 등으로 바꿔야 함.
      t += ('A' - 10) - '0';  // 10 만큼 빼고 남은 값 만큼, a, b, c 들 중의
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
```

위 함수에서 우선 **do-while** 구문을 살펴보면, 원본 값을 **base** 로 나누었을 때의 나머지가 10 이상이라면 16 진수에 해당되므로, **10**, **11**, **12**, **13**, **14**, **15** 에 각각 해당되는 **A**, **B**, **C**, **D**, **E**, **F** 로 바꿔주는 과정이 있다 (`t += asciibase - '0' - 10;`).

한 가지 주목할 부분은 **do-while** 을 사용한 이유인데, 이는 `debug_printf("%u", 0);` 과 같은 명령이 오더라도 0 을 한 번 출력해주기 위함이다.

## 5. `Main()` 수정
```c
#include <stdint.h>

#include "HalUart.h"
#include "stdio.h"

static void Hw_init(void);
static void Printf_test(void);

void main(void) {
  Hw_init();
  uint32_t i = 100;

  while (i--) {
    Hal_uart_put_char('N');
  }
  Hal_uart_put_char('\n');
  putstr("Hello World!\n");

  Printf_test();
  i = 100;
  while (i--) {
    uint8_t ch = Hal_uart_get_char();
    Hal_uart_put_char(ch);
  }
}

static void Hw_init(void) { Hal_uart_init(); }
static void Printf_test(void) {
  char* str = "printf pointer test";
  char* nullptr = 0;
  uint32_t i = 5;

  debug_printf("%s\n", "Hello printf");
  debug_printf("output string pointer: %s\n", str);
  debug_printf("%s is null pointer, %u number\n", nullptr, 10);
  debug_printf("%u = 5\n", i);
  debug_printf("dec=%u hex=%x\n", 0xff, 0xff);
}
```

## 6. `Makefile` 수정
`utoa()` 함수에서 나머지 (%) 와 나눗셈 (/) 연산자를 사용했고 ARM 에는 기본적으로 이 산술 연산을 지원하는 하드웨어가 없다. 따라서, 우리는 GCC 가 소프트웨어로 구현한 라이브러리 함수로 링킹하도록 Makefile 을 수정한다.또한, 표준 라이브러리를 사용하지 않도록 `LDFLAG` 를 추가 및 사용한다.

```makefile
ARCH = armv7-a # RealViewPB 아키텍쳐 정보

TARGET = rvpb

# CC, AS, LD, OC 는 컴파일 과정에서 필요한 **컴파일러 툴체인 (tool chain)** 을 명시
# 컴파일러 툴체인은 컴파일 과정에서 사용할 수 있는 유틸리티 기능을 모아놓은 프로그램이다.
CC = arm-none-eabi-gcc
AS = arm-none-eabi-as
# LD = arm-none-eabi-ld
LD = arm-none-eabi-gcc
OC = arm-none-eabi-objcopy

LINKER_SCRIPT = ./navilos.ld # 링커 스크립트 명시
MAP_FILE = build/navilos.map

# ASM_SRCS 와 ASM_OBJS 는 각각 어셈블리 소스 파일 목록과 오브젝트 파일 목록이다.
ASM_SRCS = $(wildcard boot/*.S) # boot 디렉토리의 모든 S 확장자를 갖는 파일을 목록화
ASM_OBJS = $(patsubst boot/%.S, build/%.os, $(ASM_SRCS)) # pattern substitute 로 원본 패턴 (boot/%.S) 을 치환할 패턴 (build/%.o) 으로 바꾸는데, 대상 문자열 ($(ASM_SRCS)) 에 대해서 수행

VPATH = boot \
        hal/$(TARGET) \
		lib

C_SRCS  = $(wildcard boot/*.c) \
          $(wildcard hal/$(TARGET)/*.c) \
		  $(wildcard lib/*.c)
C_OBJS  = $(patsubst %.c, build/%.o, $(C_SRCS))


INC_DIRS  = -I include 			\
            -I hal	   			\
            -I hal/$(TARGET)	\
			-I lib

CFLAGS = -c -g -std=c11
LDFLAGS = -nostartfiles -nostdlib -nodefaultlibs -static -lgcc

navilos = build/navilos.axf
navilos_bin = build/navilos.bin

.PHONY: all clean run debug gdb

all: $(navilos)

clean:
	@rm -fr build
	
run: $(navilos) # run 수행을 위해서 우선 $(navilos) 를 필요로 함.
	qemu-system-arm -M realview-pb-a8 -kernel $(navilos) -nographic
	
debug: $(navilos) # debug 수행을 위해서 우선 $(navilos) 를 필요로 함.
	qemu-system-arm -M realview-pb-a8 -kernel $(navilos) -S -gdb tcp::1234,ipv4 -nographic
	
gdb:
	gdb-multiarch

kill:
	kill -9 `ps aux | grep 'qemu' | awk 'NR==1{print $$2}'`

$(navilos): $(ASM_OBJS) $(C_OBJS) $(LINKER_SCRIPT)
	$(LD) -n -T $(LINKER_SCRIPT) -o $(navilos) $(ASM_OBJS) $(C_OBJS) -Wl,-Map=$(MAP_FILE) $(LDFLAGS)
	$(OC) -O binary $(navilos) $(navilos_bin)

build/%.os: %.S
	mkdir -p $(shell dirname $@)
	$(CC) -march=$(ARCH) $(INC_DIRS) $(CFLAGS) -o $@ $<

build/boot/%.o: boot/%.c
	mkdir -p $(shell dirname $@)
	$(CC) -march=$(ARCH) $(INC_DIRS) $(CFLAGS) -o $@ $<

build/hal/$(TARGET)/%.o: hal/$(TARGET)/%.c
	mkdir -p $(shell dirname $@)
	$(CC) -march=$(ARCH) $(INC_DIRS) $(CFLAGS) -o $@ $<

build/lib/%.o: lib/%.c
	mkdir -p $(shell dirname $@)
	$(CC) -march=$(ARCH) $(INC_DIRS) $(CFLAGS) -o $@ $<
```
## 7. 결과 검증
```bash
(mdh) dhmin@dhminserver:/mnt/sda/eos-dev-day$ make run
mkdir -p build
arm-none-eabi-gcc -march=armv7-a  -I include -I hal -I hal/rvpb -I lib -c -g -std=c11 -o build/Entry.os boot/Entry.S
mkdir -p build/boot
arm-none-eabi-gcc -march=armv7-a  -I include -I hal -I hal/rvpb -I lib -c -g -std=c11 -o build/boot/Main.o boot/Main.c
mkdir -p build/hal/rvpb
arm-none-eabi-gcc -march=armv7-a  -I include -I hal -I hal/rvpb -I lib -c -g -std=c11 -o build/hal/rvpb/Regs.o hal/rvpb/Regs.c
mkdir -p build/hal/rvpb
arm-none-eabi-gcc -march=armv7-a  -I include -I hal -I hal/rvpb -I lib -c -g -std=c11 -o build/hal/rvpb/Uart.o hal/rvpb/Uart.c
mkdir -p build/lib
arm-none-eabi-gcc -march=armv7-a  -I include -I hal -I hal/rvpb -I lib -c -g -std=c11 -o build/lib/stdio.o lib/stdio.c
arm-none-eabi-gcc -n -T ./navilos.ld  -o build/navilos.axf  build/Entry.os   build/boot/Main.o  build/hal/rvpb/Regs.o  build/hal/rvpb/Uart.o  build/lib/stdio.o -Wl,-Map=build/navilos.map -nostartfiles -nostdlib -nodefaultlibs -static -lgcc
arm-none-eabi-objcopy -O binary build/navilos.axf build/navilos.bin
qemu-system-arm -M realview-pb-a8 -kernel build/navilos.axf -nographic
pulseaudio: set_sink_input_volume() failed
pulseaudio: Reason: Invalid argument
pulseaudio: set_sink_input_mute() failed
pulseaudio: Reason: Invalid argument
NNNNNNNNNNNNNNNNNNNNNNNNNNNNNNNNNNNNNNNNNNNNNNNNNNNNNNNNNNNNNNNNNNNNNNNNNNNNNNNNNNNNNNNNNNNNNNNNNNNN
Hello World!
Hello printf
output string pointer: printf pointer test
(null) is null pointer, 10 number
5 = 5
dec=255 hex=ff
```