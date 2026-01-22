# 부팅 후 메인으로 진입하기

본 실습에서는 보드가 부팅 후, C 언어의 시작 점인 `main()` 으로 이동하도록 설정한다.

## 메인 함수 진입을 위한 Entry.S 변경
`Entry.S` 파일에 main() 으로 흐름을 분기시키기 위해, 아래와 같이 `BL main` 을 추가한다.

```armasm
...
        MRS r0, cpsr
        BIC r1, r0, #0x1F
        ORR r1, r1, #ARM_MODE_BIT_SYS
        MSR cpsr, r1
        LDR sp, =USRSYS_STACK_TOP
        
        BL main

dummy_handler:
    B .
.end
```

## 간단한 메인 함수 제작

그리고 `boot/Main.c` 을 만들어서 아래 내용을 입력한다.

```c
#include "stdint.h"

void main(void)
{
    uint32_t* dummyAddr = (uint32_t*)(1024*1024*100);
    *dummyAddr = sizeof(long);
}
```

위 C 언어 코드는 어떤 의미가 있는 것은 아니고 단순히 특정 메모리 주소에 `sizeof(long)` 값을 쓰는 코드다.


## Makefile 변경
이제 Makefile 의 내용을 수정해서 C 언어 소스 파일도 컴파일 할 수 있도록 아래와 같이 변경한다.

```Makefile
ARCH = armv7-a # RealViewPB 아키텍쳐 정보
MCPU = cortex-a8 # CPU 정보

# CC, AS, LD, OC 는 컴파일 과정에서 필요한 **컴파일러 툴체인 (tool chain)** 을 명시
# 컴파일러 툴체인은 컴파일 과정에서 사용할 수 있는 유틸리티 기능을 모아놓은 프로그램이다.
CC = arm-none-eabi-gcc
AS = arm-none-eabi-as
LD = arm-none-eabi-ld
OC = arm-none-eabi-objcopy

LINKER_SCRIPT = ./navilos.ld # 링커 스크립트 명시

MAP_FILE = build/navilos.map

# ASM_SRCS 와 ASM_OBJS 는 각각 어셈블리 소스 파일 목록과 오브젝트 파일 목록이다.
ASM_SRCS = $(wildcard boot/*.S) # boot 디렉토리의 모든 S 확장자를 갖는 파일을 목록화
ASM_OBJS = $(patsubst boot/%.S, build/%.os, $(ASM_SRCS)) # pattern substitute 로 원본 패턴 (boot/%.S) 을 치환할 패턴 (build/%.o) 으로 바꾸는데, 대상 문자열 ($(ASM_SRCS)) 에 대해서 수행

C_SRCS = $(wildcard boot/*.c)
C_OBJS = $(patsubst boot/%.c, build/%.o, $(C_SRCS))

INC_DIRS  = -I include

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

build/%.os: $(ASM_SRCS)
	mkdir -p $(shell dirname $@)
	$(CC) -march=$(ARCH) $(INC_DIRS) $(CFLAGS) -o $@ $<
	
build/%.o: $(C_SRCS)
	mkdir -p $(shell dirname $@)
	$(CC) -march=$(ARCH) $(INC_DIRS) $(CFLAGS) -o $@ $<
```

우선 `MAP_FILE = build/navilos.map` 을 통해, 링커가 생성하는 `map` 파일을 Makefile 에서 참조할 수 있도록 지정해놓고, `C_SRCS` 와 `C_OBJS` 변수도 만들어둔다. 그 후, navilos 라는 실행 파일을 만들 때, `C_OBJS` 를 링킹할 수 있도록 인자를 설정해준다음, 최종적으로 C 언어 파일을 컴파일해서 오브젝트 파일을 생성하는 매크로도 작성한다.

## main() 진입 여부 검증 

다시 빌드를 수행하고, gdb 를 통해 최종 검증한다.

```bash
(mdh) dhmin@dhminserver:/mnt/sda/eos-dev-day$ make gdb
gdb-multiarch
GNU gdb (Ubuntu 10.2-0ubuntu1~20.04~1) 10.2
Copyright (C) 2021 Free Software Foundation, Inc.
License GPLv3+: GNU GPL version 3 or later <http://gnu.org/licenses/gpl.html>
This is free software: you are free to change and redistribute it.
There is NO WARRANTY, to the extent permitted by law.
Type "show copying" and "show warranty" for details.
This GDB was configured as "x86_64-linux-gnu".
Type "show configuration" for configuration details.
For bug reporting instructions, please see:
<https://www.gnu.org/software/gdb/bugs/>.
Find the GDB manual and other documentation resources online at:
    <http://www.gnu.org/software/gdb/documentation/>.

For help, type "help".
Type "apropos word" to search for commands related to "word".
(gdb) target remote :1234
Remote debugging using :1234
warning: No executable has been specified and target does not support
determining executable automatically.  Try using the "file" command.
0x00000000 in ?? ()
(gdb) c
Continuing.
^C
Program received signal SIGINT, Interrupt.
0x000000b8 in ?? ()
(gdb) x/8wx 0x6400000
0x6400000:      0x00000004      0x00000000      0x00000000      0x00000000
0x6400010:      0x00000000      0x00000000      0x00000000      0x00000000
(gdb) 
```

마지막 `x/8wx 0x6400000` 부분은 입력된 메모리 주소부터 8개를 4 Byte 씩 16진수로 값을 출력하라는 명령이다. 이 `0x6400000` 의 의미는 `1024 * 1024 * 100` 의 메모리 주소 (=104857600) 에 대한 16진수 값이다. 내용물이 sizeof(long) 을 의미하는 4 Byte 값 (0x00000004) 이 `0x6400000` 주소에 잘 저장되어있는 것으로 보아 C 코드의 메인에 잘 진입했음도 간접적으로 알 수 있다.

본 실습을 통해 메모리 셋업을 포함한 펌웨어 초기화 코드를 구현해보고 ARM 프로세서의 최초 진입 코드도 만들어 본 실습으로 중요한 과정을 배울 수 있었다.