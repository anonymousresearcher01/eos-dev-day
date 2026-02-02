# Universal Asynchronous Receiver/Transmitter (UART)
본 실습에서는 ARM 기반 RealViewPB 에 내장된 UART 하드웨어 모듈을 사용하는 방법을 다룬다.
구체적으로 UART 를 이용한 데이터 입/출력에 대한 **Example** 로 다루고 C 언어의 `printf` 함수와 유사한 데이터 출력 인터페이스를 구하는 것을 **Exercise** 로 진행한다.

## 1. UART 레지스터 파악
UART 는 어떠한 데이터 값이든 하드웨어와 소프트웨어가 주고 받을 수 있는 모듈이기에, 일반적으로 UART 를 콘솔 입/출력용으로 사용할 수 있다. 즉, CLI 를 사용해서 임베디드 펌웨어를 디버깅하는데 널리 활용된다. 

우선 이를 위해, 먼저 할 일은 제공되는 UART 하드웨어 모듈의 레지스터를 확인하는 것이다. RealViewPB 의 데이터시트에 명세된 바와 같이 (아래 그림 참조), `PL011 PimeCell UART` 가 SoC 형태로 부착되어 있다는 정보를 확인할 수 있다.

- p.67 (Chapter: Hardware Description)
<img src="../assets/uart_hd.png" width="500">

- p.187 (Chapter: Programmer’s Reference)
<img src="../assets/uart_pr.png" width="500">

아래 그림은 구체적으로 이 PL011 PimeCell UART 가 어떤 레지스터들을 갖고 있는지를 봐야 하는데 이것 역시 `PrimeCell UART (PL011) Technical Reference Manual` 데이터 시트를 통해 알 수 있다. 아래 그림은 레지스터 목록 (매뉴얼의 3-3 파트) 의 일부이다.
<img src="../assets/uart_register_list.png" width="500">

### UART 레지스터의 UARTDR 설명
여기서는 대표적으로 **Data Register** 를 의미하는 `UARTDR` (3-5, 3-6 파트) 에 대해서 살펴본다.
아래 그림들은 UARTDR 에 대한 구체적 설명을 나타낸다.

<img src="../assets/uartdr_1.png" width="300">
<img src="../assets/uartdr_2.png" width="300">

위 정보를 토대로 알 수 있는 점은 아래와 같다.
- UARTDR 레지스터의 `0번 부터 7번까지의 비트 필드는 입/출력 데이터가 저장`되는 곳이다. 이는 한 번의 UART 커맨드 통신에 8 Bit 씩 통신할 수 있는 하드웨어라는 의미이다. 
- `전송될 데이터 (data to be transmitted)` 에 대해서는, FIFO 버퍼가 enabled 상태일때, 데이터가 곧 바로 transmit FIFO 버퍼에 써지지만, 그렇지 않다면 transmit FIFO 버퍼 끝에 있는 word 크기의 transmitter holding register 에 저장된다.
- `전송될 데이터 (data to be transmitted)` 에 대해서는, FIFO 버퍼가 enabled 상태일때, 데이터가 곧 바로 transmit FIFO 버퍼에 써지지만, 그렇지 않다면 transmit FIFO 버퍼 끝에 있는 word 크기의 transmitter holding register 에 저장된다.
- 나머지 `8번 부터 11번 까지는 종류별 에러를 표기`하기 위해 구분되어 있다. 이 부분은 특정 에러를 마주하게 되면 해당되는 Bit 를 Set (1 로 변경) 하는 방식으로 쓰인다고 기술되어 있다.


## 2. UART 레지스터 구조를 위한 코드
살펴본 UARTDR 의 구조를 C 언어 구조체로 옮기기 위해서 우선 최상위 워킹 디렉토리에 `hal` 이라는 이름의 디렉토리를 우선 만든다. 이 디렉토리의 역할은 `hardware abstraction layer (하드웨어 추상화 계층)` 로 하드웨어와 소프트웨어 사이에 있는 추상화 계층이다.

이는 나중에 다른 플랫폼 보드에 대해서도 같은 인터페이스를 유저에게 제공하기 위한 목적으로 hal 을 만든 것이며, 실제로 RealViewPB 가 아닌 다른 플랫폼 보드가 오면 그 보드에 맞는 UART 로직을 공용 인터페이스에 연결하면 된다. 

<img src="../assets/hal.png" width="500">

이후, `hal/rvpb` 디렉토리도 만들어서 그 안에 `Uart.h` 헤더 파일을 만들고 아래 내용을 입력한다.

```c
#ifndef HAL_RVPB_UART_H_
#define HAL_RVPB_UART_H_

#include "stdint.h"

typedef union UARTDR_t {
  uint32_t all;
  struct {
    uint32_t DATA : 8;  // 7:0
    uint32_t FE : 1;    // 8
    uint32_t PE : 1;    // 9
    uint32_t BE : 1;    // 10
    uint32_t OE : 1;    // 11
    uint32_t reserved : 20;
  } bits;
} UARTDR_t;
...
(중략)
...

typedef struct PL011_t {
  UARTDR_t uartdr;        // 0x000
  UARTRSR_t uartrsr;      // 0x004
  uint32_t reserved0[4];  // 0x008-0x014
  UARTFR_t uartfr;        // 0x018
  uint32_t reserved1;     // 0x01C
  UARTILPR_t uartilpr;    // 0x020
  UARTIBRD_t uartibrd;    // 0x024
  UARTFBRD_t uartfbrd;    // 0x028
  UARTLCR_H_t uartlcr_h;  // 0x02C
  UARTCR_t uartcr;        // 0x030
  UARTIFLS_t uartifls;    // 0x034
  UARTIMSC_t uartimsc;    // 0x038
  UARTRIS_t uartris;      // 0x03C
  UARTMIS_t uartmis;      // 0x040
  UARTICR_t uarticr;      // 0x044
  UARTDMACR_t uartdmacr;  // 0x048
} PL011_t;

#define UART_BASE_ADDRESS0 \
  0x10009000  // UART0 의 Memory Base Address = 0x10009000
#define UART_INTERRUPT0 44

#endif /* HAL_RVPB_UART_H_ */
```

그 후, 구조화 된 레지스터 구초체를 가지고 선언한 변수를 모아두기 위해, `hal/rvpb/Regs.c` 도 생성하고 아래 코드를 입력한다.

```c
#include <stdint.h>

#include "Uart.h"

volatile PL011_t* Uart = (PL011_t*)UART_BASE_ADDRESS0;
// volatile 은 컴파일러 최적화 과정에서 Uart 변수에 대한 최적화는 피하고,
// 메모리 연산으로 실행하도록 강제함.
// 이는 레지스터에 있는 값을 접근하는게 아니라 전부 메모리를 참조하는 연산이므로
// 레지스터를 가지고 접근하는 연산을 수행할 때 최적화되어 일부의 연산이 사라지는
// 것을 방지하도록 하기 위함.
```

## 3. UART 접근을 위한 공용 인터페이스 제작
다른 임베디드 플랫폼 보드에서도 UART 가 있지만 각자마다 다른 레지스터와 다른 쓰임새를 갖고 있기에 전용의 새로운 변수를 만들어야 한다. 그럼에도 불구하고 펌웨어 응용 개발의 입장에서는 공용 인터페이스를 통해서 같은 방식으로 사용할 수 있는 것이 Generalization (일반화, 범용성) 관점에서 그리고 개발 용이성 관점에서 권장되는 방식이다. 

### UART 공용 인터페이스 선언
우선, 첫 작업으로 UART 공용 HAL 인터페이스를 정의해야 한다. 파일명은 `HalUart.h` 로 해두고, `hal/` 디렉토리에 위치시키고 아래의 내용을 입력한다.

```c
#ifndef HAL_HALUART_H_
#define HAL_HALUART_H_

#include <stdint.h>
void Hal_uart_init(void);
void Hal_uart_put_char(uint8_t ch);

#endif /* HAL_HALUART_H_ */
```
우선, UART 초기화를 위한 함수 (`Hal_uart_init()`) 와 UART 를 통해 1 Byte 캐릭터 문자 하나를 터미널에 출력하는 함수 (`Hal_uart_put_char()`) 를 우선 지원할 예정이다.

이렇게 만들어둔 `HalUart.h` 파일을 플랫폼 보드 별로 실제 HAL 구현체 코드에 #include 해와서 구현하면 된다. (이는 OOP 에서 추상 팩토리 디자인 패턴의 개념과 유사하며, Filesystem 계층에서의 vfs 개념과 유사하다). 
여러 하드웨어를 지원하면 할수록, 하나의 헤더 파일이 있고 여러 C 소스 코드가 존재하는 상황이 되는데 펌웨어 바이너리를 만들 때 여러 C 소스파일 중 하나의 타겟에 맞는 하드웨어의 C 소스 코드만 선택적으로 컴파일해서 사용하면 된다.

### UART 공용 인터페이스 정의
다음으로 공용 인터페이스를 구현하기 위해서, `hal/rvpb/Uart.c` 를 생성하고 아래 코드를 입력한다.
```c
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
  Uart->uartdr.all = (ch & 0xFF);  // Tx (from board) 8-bit data
}
```
위 코드에서 `PrimeCell UART (PL011) Technical Reference Manual` 의 3-6 파트의 노트를 보면 `UART 의 Control Register` 를 프로그래밍하기 전에 반드시 UART 를 비활성화 (Disable) 하라는 조건이 나온다. 여기서 Control Register 는 3-15 파트에 가보면, `UART 의 Control Register (UARTCR)` 이 소개된다. `UARTCR` 이 초기화 시 `RXE` 와 `TXE` 를 제외하고 0 으로 초기화되어 있다고 나와 있다. 따라서 여기서 손수 `RXE` 와 `TXE` 에 해당하는 Bit 를 1 로 Set 할 필요는 없다.

`Hal_uart_put_char()` 에서는 `Tx 버퍼`가 비어질 때 까지 대기 후, 비어진 것이 확인되면, `UARTDR` 레지스터로부터 데이터를 읽어서 Tx 버퍼로 쓰기를 진행한다. 그러면, 하드웨어적으로 UART 하드웨어 시리얼 통신 (Serial Communication) 을 수행한다.

## 4. UART `한 개의 문자 출력` 검증을 위한 Main() 수정
만들어진 UART 관련 코드를 호출시키기 위해서, `Main.c` 파일을 아래와 같이 작성한다.
```c
#include <stdint.h>

#include "HalUart.h"

static void Hw_init(void);

void main(void) {
  Hw_init();
  Hal_uart_put_char('N');
}

static void Hw_init(void) { Hal_uart_init(); }
```

이 `main()` 코드는 단순히, `N` 문자를 UART 로 보내지면서 출력되도록 의도한 코드이다.

## 5. Makefile 수정
Makefile 또한 다음의 내용을 갖도록 한다.
```makefile
ARCH = armv7-a # RealViewPB 아키텍쳐 정보

TARGET = rvpb

# CC, AS, LD, OC 는 컴파일 과정에서 필요한 **컴파일러 툴체인 (tool chain)** 을 명시
# 컴파일러 툴체인은 컴파일 과정에서 사용할 수 있는 유틸리티 기능을 모아놓은 프로그램이다.
CC = arm-none-eabi-gcc
AS = arm-none-eabi-as
LD = arm-none-eabi-ld
# LD = arm-none-eabi-gcc
OC = arm-none-eabi-objcopy

LINKER_SCRIPT = ./navilos.ld # 링커 스크립트 명시
MAP_FILE = build/navilos.map

# ASM_SRCS 와 ASM_OBJS 는 각각 어셈블리 소스 파일 목록과 오브젝트 파일 목록이다.
ASM_SRCS = $(wildcard boot/*.S) # boot 디렉토리의 모든 S 확장자를 갖는 파일을 목록화
ASM_OBJS = $(patsubst boot/%.S, build/%.os, $(ASM_SRCS)) # pattern substitute 로 원본 패턴 (boot/%.S) 을 치환할 패턴 (build/%.o) 으로 바꾸는데, 대상 문자열 ($(ASM_SRCS)) 에 대해서 수행

VPATH = boot \
        hal/$(TARGET) 

C_SRCS  = $(wildcard boot/*.c) \
          $(wildcard hal/$(TARGET)/*.c)
C_OBJS  = $(patsubst %.c, build/%.o, $(C_SRCS))


INC_DIRS  = -I include 			\
            -I hal	   			\
            -I hal/$(TARGET)	

CFLAGS = -c -g -std=c11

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
	$(LD) -n -T $(LINKER_SCRIPT) -o $(navilos) $(ASM_OBJS) $(C_OBJS) -Map=$(MAP_FILE) 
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
```

## 6. QEMU 로 검증
QEMU 로 실행해보면서 N 이 출력되는지 확인한다.

```bash
(mdh) dhmin@dhminserver:/mnt/sda/eos-dev-day$ make run
mkdir -p build/boot
arm-none-eabi-gcc -march=armv7-a  -I include -I hal -I hal/rvpb  -c -g -std=c11 -o build/boot/Main.o boot/Main.c
arm-none-eabi-ld -n -T ./navilos.ld  -o build/navilos.axf  build/Entry.os   build/boot/Main.o  build/hal/rvpb/Regs.o  build/hal/rvpb/Uart.o -Map=build/navilos.map 
arm-none-eabi-objcopy -O binary build/navilos.axf build/navilos.bin
qemu-system-arm -M realview-pb-a8 -kernel build/navilos.axf -nographic
pulseaudio: set_sink_input_volume() failed
pulseaudio: Reason: Invalid argument
pulseaudio: set_sink_input_mute() failed
pulseaudio: Reason: Invalid argument
N
```

## 7. UART `여러 개의 문자 출력` 검증을 위한 함수 추가 및 Main() 수정
이제 한 개의 문자를 UART 로 전달하는 함수를 활용핵서 `Hello World` 를 입력하는 실습을 진행한다. 실습을 위한 구현 전략은 문자를 한 개 출력하는 것은 UART 하드웨어에 직접 접근해야 구현 가능했던 반면, `문자열`을 출력하는 기능은 UART 하드웨어에 직접 접근하는 방식을 반복적으로 다시 사용하는 (소프트웨어적으로) 것이다.

우선, `lib` 디렉토리를 생성하고 그 안에, `stdio.h` 와 `stdio.c` 를 만든다.

```h
// stdio.h
#ifndef LIB_STDIO_H
#define LIB_STDIO_H
#include <stdint.h>
uint32_t putstr(const char* s);
#endif /* LIB_STDIO_H_ */
```

```c
// stdio.c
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
```

다음으로 `Main.c` 를 아래와 같이 수정한다.
```c
#include <stdint.h>

#include "HalUart.h"
#include "stdio.h"

static void Hw_init(void);

void main(void) {
  Hw_init();
  putstr("Hello World!\n");
}

static void Hw_init(void) { Hal_uart_init(); }
```

## 8. Makefile 재수정
`lib` 디렉토리도 추가헸으니 이 디렉토리에 존재하는 파일들도 빌드에 포함시키기 위해 아래와 같이, Makefile 을 수정한다. 구체적으로 lib 경로 추가와 빌드 생성 루틴을 추가했다.

```makefile
ARCH = armv7-a # RealViewPB 아키텍쳐 정보

TARGET = rvpb

# CC, AS, LD, OC 는 컴파일 과정에서 필요한 **컴파일러 툴체인 (tool chain)** 을 명시
# 컴파일러 툴체인은 컴파일 과정에서 사용할 수 있는 유틸리티 기능을 모아놓은 프로그램이다.
CC = arm-none-eabi-gcc
AS = arm-none-eabi-as
LD = arm-none-eabi-ld
# LD = arm-none-eabi-gcc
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
	$(LD) -n -T $(LINKER_SCRIPT) -o $(navilos) $(ASM_OBJS) $(C_OBJS) -Map=$(MAP_FILE) 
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

## 9. QEMU 로 재검증
```bash
dhmin@dhminserver:/mnt/sda/eos-dev-day$ make run
qemu-system-arm -M realview-pb-a8 -kernel build/navilos.axf -nographic
pulseaudio: set_sink_input_volume() failed
pulseaudio: Reason: Invalid argument
pulseaudio: set_sink_input_mute() failed
pulseaudio: Reason: Invalid argument
Hello World!
```

## 10. UART `입력` 검증을 위한 Main() 수정
UART 입력의 경우도 출력과 유사하게, `Rx 버퍼`에 데이터가 들어올 때까지 대기 후, `UARTDR` 레지스터에서 데이터를 읽으면 된다. 아래와 같이, `HalUart.h` 에 `Hal_uart_get_char()` 인터페이스를 정의하고, `Uart.c` 에 함수 구현체를 만들어본다.

```h
// HalUart.h
#ifndef HAL_HALUART_H_
#define HAL_HALUART_H_

#include <stdint.h>
void Hal_uart_init(void);
void Hal_uart_put_char(uint8_t ch);
uint8_t Hal_uart_get_char(void);
#endif /* HAL_HALUART_H_ */
```

```c
// Uart.c
...
(중략)
...
uint8_t Hal_uart_get_char(void) {
  uint32_t uartData;
  while (Uart->uartfr.bits.RXFE); // Wait until Rx buffer is not empty

  uartData = Uart->uartdr.all;

  return (uint8_t)(uartData & 0xFF);
}
```

다음으로, `Main.c` 도 아래와 같이 수정한다.

```c
...
void main(void) {
  Hw_init();
  putstr("Hello World!\n");

  uint32_t i = 100;
  while (i--) {
    uint8_t character = Hal_uart_get_char();
    Hal_uart_put_char(character);
  }
}
```
# DMin's Exercises
## Exercise 1: 메모리 접근 시 발생하는 Data Path
`PrimeCell UART (PL011) Technical Reference Manual` 의 1-4, 1-5, 1-6 이나 3-7 파트를 보면 Platform BaseBoard-A8 (PB-A8) 에 대한 시스템 아키텍쳐가 설명되어 있다. 

<img src="../assets/pb-a8.png" width="500">

이러한 시스템 아키텍쳐를 갖는 RealViewPB 보드에서 CPU 가 칩 내부에 있는 레지스터나 메모리에 접근하는 경로는 어떻게 되는가?
## Exercise 2: UART 레지스터 접근 시 발생하는 Data Path
CPU 가 UART 하드웨어 버퍼나 레지스터에 존재하는 데이터를 접근하는 경로는 어떻게 되는가?

## Answer for Exercise 1
CPU 에서 레지스터나 메모리를 거치는 경로는 아래와 같다. 

    1. CPU 내부 프로세서에서 직접 접근 가능한 캐시나 RAM
    2. 또는, CPU -> AXI Interconnect -> DDR/SDRAM Controller -> DDR/SDRAM

## Answer for Exercise 2
CPU 에서 UART 내부 버퍼나 레지스터에 데이터를 접근하는 경로는 아래와 같다. (매뉴얼 3-23 (Southbridge) 파트 보면 UART 는 APB 거치는 것을 확인할 수 있다.)

    CPU -> AXI Interconnect -> AXI-to-APB Bridge -> Advanced Peripheral Bus (APB) Interconnect -> UART -> UART FIFO Buffer or UART 레지스터

# DMin Projects
## Project 1: UART 데이터 접근 지연을 줄일 수 있는 최적화
## Project 2: 우선순위가 다른 데이터 전송을 위한 선택적 UART 데이터 전달 기능