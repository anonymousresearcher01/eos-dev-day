
# 임베디드 펌웨어 부팅
일반적으로 부팅 (Booting) 이란 컴퓨터 전원을 켠 후 운영체제(OS)와 필수 소프트웨어를 메모리에 불러와 컴퓨터를 사용 가능한 상태로 만드는 시작 과정이다.

본 실습에서 아래 과정을 거쳐서 ARM 보드 펌웨어를 부팅한다.
- i) 파워 공급
- ii) 리셋 익셉션 핸들러 처리
- iii) C 언어 프로그램 진입

따라서, ii) 와 iii) 를 위해서, 본 실습에서는 메모리 설계 및 익셉션 벡터 테이블 및 익셉션 핸들링을 만든 후, 빌드 자동화를 위해 Makefile 또한 수정을 진행한다.

## 1. 메모리 설계
일반적으로 임베디드 보드의 메모리가 굉장히 한정되어 있고, 이 희소한 메모리 자원을 잘 사용하기 위해서 복잡한 메모리 구조가 들어오기 마련이다. 반면, 우리의 실습에서는 QEMU 에뮬레이터를 가지고 실습을 하기 때문에 기본적으로 **128 MB** 정도로 임베디드 환경 대비 다소 넉넉한 메모리를 가지고 구조를 설계한다. 이 공간에 펌웨어 동작이 정의된 `ELF 형식의 실행 파일`을 메모리에 로드해야 한다. ([ELF 관련문서 참조](ELF.md)) 이 실행 파일은 여러 ELF 섹션으로 이루어져 있는데, 이 섹션 별로 어떻게 메모리에 로딩될지를 정하는게 메모리 설계 시 처음으로 고려할 사항이다.

본 실습에서는 아래와 같은 메모리 설계를 목표로 한다.

```
0x00000000
[ vector_start: TEXT/RODATA 1MB ]

0x00100000
[ USR/SYS STACK 1MB ]

0x00300000
[ SVC STACK 1MB ]

0x00400000
[ IRQ STACK 1MB ]

0x00500000
[ FIQ STACK 1MB ]

0x00600000
[ ABT STACK 1MB ]

0x00700000
[ UND STACK 1MB ]

0x00800000
[ TASK STACK 영역 ]

0x04800000
[ GLOBAL DATA ]
[ DATA ]
[ BSS ]

0x04900000
[ DALLOC HEAP ]
```

우선 **text** 섹션은 거대 OS 를 로드하는 것이 아니니, 펌웨어 환경과 본 실습에서는 수 KB 정도면 일반적으로 충분하니 보수적으로 **1 MiB** 를 할당한다. 본 실습에서는 **rdata** 섹션도 여기에 들어간다. 왜냐하면 링커 스크립트 (ld 파일) 에서 그렇게 정의했기 때문이다. (실무적으로는 별도의 메모리 공간을 가질 수 있도록 관리하는 것 처럼 보이나, 지금은 실습 과정이니까 최대한 간결하게 진행한다.)

다음, 각 ARM 동작 모드 별 스택은 **USR/SYS** 총 **2 MiB**, 그리고 **SVC**, **IRQ**, **FIQ**, **ABT**, **UND** 모드 별로 **1 MiB** 씩 할당한다. 그리고 RTOS 에서 동작할 **Task** 스택 영역도 뒤 이어서 **64 MiB** 를 할당해둔다.

마지막으로, 프로그램의 전역 변수 (**data**, **bss**) 저장을 위해 **1 MiB** 를 추가할 것이다. 이때, 링커 스크립트에 아래와 같이 `. = 0x04800000;` 를 추가해둔다.

```ld
...
. = 0x04800000;
	
	.data :
	{
		*(.data)
	}
...
```

그 후 남은 공간은 **동적 할당** 메모리 영역으로 **55 MiB** 를 사용할 예정이다.

## 2. 익셉션 벡터 테이블 제작

이제 익셉션 벡터 테이블을 정의해야 한다. `Entry.S` 파일을 다음과 같이 수정한다.

```armasm
    .text
    @ 코드가 위치할 text 섹션

    .code 32
    @ ARM 32비트 명령어 모드

    .global vector_start
    .global vector_end
    @ 외부에서 참조 가능한 심볼로 노출

vector_start:
    LDR PC, reset_handler_addr
    LDR PC, undef_handler_addr
    LDR PC, svc_handler_addr
    LDR PC, pftch_abt_handler_addr
    LDR PC, data_abt_handler_addr
    B   .
    @ 무한루프
    LDR PC, irq_handler_addr
    LDR PC, fiq_handler_addr

    reset_handler_addr:     .word reset_handler
    undef_handler_addr:     .word dummy_handler
    svc_handler_addr:       .word dummy_handler
    pftch_abt_handler_addr: .word dummy_handler
    data_abt_handler_addr:  .word dummy_handler
    irq_handler_addr:       .word dummy_handler
    fiq_handler_addr:       .word dummy_handler
vector_end:
.end
```

위 코드에서 vector_start 의 `reset_handler_addr`, `undef_handler_addr`, `svc_handler_addr`, `pftch_abt_handler_addr`, `data_abt_handler_addr`, `irq_handler_addr`, `fiq_handler_addr` 는 전부 변수이다.
여기까지 각 벡터에 익셉션 핸들러로 점프하는 코드가 제작되었다.

## 3. 익셉션 핸들러 제작

여기서는 우선 메모리 맵 (Memory Map) 을 설정해주는 작업을 한다. 일반적으로 링크 스크립트를 통해 메모리 맵을 작업하나, 본 실습에서는 큰 메모리 구획의 개념적 배치는 `MemoryMap.h` 에 따로 정의해두고, `Entry.S` 를 통해 그 설계를 실제로 ARM 보드에 반영하는 구조로 되어있다.

### 메모리 맵 (Memory Map) 작성

우선, [ARM 101](ARM_101.md) 에서 다뤘던 ARM 동작 모드와 모드 별 레지스터를 다시 확인하는 것이 필요하다. 총 37 개의 레지스터가 ARM 의 동작 모드에서 사용되는데, 각 모드 별 사용하는 레지스터는 아래와 같이 정리된다.

    - USR & SYS ⇒ R0 ~ R15 레지스터 + CPSR = 17개
    - SVC ⇒ R13_svc + R14_svc + SPSR_svc = 3개
    - ABT ⇒ R13_abt + R14_abt + SPSR_abt = 3개
    - UND ⇒ R13_und + R14_und + SPSR_und = 3개
    - IRQ ⇒ R13_irq + R14_irq + SPSR_irq = 3개
    - FIQ ⇒ R8_fiq ~ R12_fiq + R13_fiq + R14_fiq + SPSR_fiq = 8개

메모리 맵을 작성하기 위해 우선 최상위 워킹 디렉토리에 `include` 디렉토리를 만들고 그 안에 `MemoryMap.h` 을 생성해서 아래 내용을 입력한다. 향후에 Entry.S 어셈블리 파일에서 이 메모리 맵 정보를 사용할 계획이다.

```h
#define INST_ADDR_START     0
#define USRSYS_STACK_START  0x00100000
#define SVC_STACK_START     0x00300000
#define IRQ_STACK_START     0x00400000
#define FIQ_STACK_START     0x00500000
#define ABT_STACK_START     0x00600000
#define UND_STACK_START     0x00700000
#define TASK_STACK_START    0x00800000
#define GLOBAL_ADDR_START   0x04800000
#define DALLOC_ADDR_START   0x04900000

#define INST_MEM_SIZE       (USRSYS_STACK_START - INST_ADDR_START)
#define USRSYS_STACK_SIZE   (SVC_STACK_START - USRSYS_STACK_START)
#define SVC_STACK_SIZE      (IRQ_STACK_START - SVC_STACK_START)
#define IRQ_STACK_SIZE      (FIQ_STACK_START - IRQ_STACK_START)
#define FIQ_STACK_SIZE      (ABT_STACK_START - FIQ_STACK_START)
#define ABT_STACK_SIZE      (UND_STACK_START - ABT_STACK_START)
#define UND_STACK_SIZE      (TASK_STACK_START - UND_STACK_START)
#define TASK_STACK_SIZE     (GLOBAL_ADDR_START - TASK_STACK_START)
#define DALLOC_MEM_SIZE     (55 * 1024 * 1024)

#define USRSYS_STACK_TOP    (USRSYS_STACK_START + USRSYS_STACK_SIZE - 4)
#define SVC_STACK_TOP       (SVC_STACK_START + SVC_STACK_SIZE - 4)
#define IRQ_STACK_TOP       (IRQ_STACK_START + IRQ_STACK_SIZE - 4)
#define FIQ_STACK_TOP       (FIQ_STACK_START + FIQ_STACK_SIZE - 4)
#define ABT_STACK_TOP       (ABT_STACK_START + ABT_STACK_SIZE - 4)
#define UND_STACK_TOP       (UND_STACK_START + UND_STACK_SIZE - 4)
```

위에서 설계했던 메모리 구조를 그대로 담은 코드이다. 하나 주목할 부분은 `USRSYS_STACK_TOP` 과 같이 메모리 꼭대기 주소를 계산한 변수가 정의되었다는 점이다.
이는 나중에 각 ARM 모드 별 `SP` 에 들어갈 주소 값인데, 스택이 높은 주소에서 낮은 주소로 자라는 특징을 고려하고 있기 때문이다.
예를 들어, 현재 워드 크기의 데이터를 0x0000 9088 주소에 썼다면, 그 다음 데이터는 0x0000 908C 주소에 값을 쓰도록 되어 있다.

그래서 `USRSYS_STACK_TOP` = `USRSYS_STACK_START` (시작 주소) + `USRSYS_STACK_SIZE` (스택 크기) 로 되는 까닭이 거기에 있다.
마지막엔 4 Byte 만큼 값을 빼는데 그 이유는 일종의 패딩 역할로 각 영역 마다 비워두게 하기 위함이지 반드시 필요한 부분은 아니다. 


### ARM 동작 모드 전환 값 정의

`include` 디렉토리에 `ARMv7AR.h` 헤더 파일 하나 더 만들어서 아래 내용을 입력한다.

```h
/* PSR Mode Bit Values */
#define ARM_MODE_BIT_USR 0x10
#define ARM_MODE_BIT_FIQ 0x11
#define ARM_MODE_BIT_IRQ 0x12
#define ARM_MODE_BIT_SVC 0x13
#define ARM_MODE_BIT_ABT 0x17
#define ARM_MODE_BIT_UND 0x1B
#define ARM_MODE_BIT_SYS 0x1F
#define ARM_MODE_BIT_MON 0x16
```

이 `0x10` 이나 `0x11` 등의 값은 [ARM 101](ARM_101.md) 에서 소개된 CPSR 의 하위 5 Bit 필드 (**M[4:0]**) 값이다. 이 값을 CPSR 의 M 필드에 지정해줘야 ARM 에서 동작 모드를 바꿀 수 있다.
이 파일 또한 향후에 Entry.S 어셈블리 파일에서 이 파일 내용을 가져와 사용할 계획이다.

## 4. Entry.S 에 반영하기
다음으로, 제작된 두 개의 헤더 파일들을 어셈블리어 코드에 포함시키는 작업을 수행한다. 그래야 초기 부팅 이후, 리셋 핸들러에서 위 코드에서 정의한 내용을 바탕으로 메모리 셋업을 할 수 있기 때문이다. `Entry.S` 파일을 아래와 같이 수정한다.

```armasm
#include "ARMv7AR.h"
#include "MemoryMap.h"

.text
    @ 코드가 위치할 text 섹션

    .code 32
    @ ARM 32비트 명령어 모드

    .global vector_start
    .global vector_end
    @ 외부에서 참조 가능한 심볼로 노출

vector_start:
    LDR PC, reset_handler_addr
    LDR PC, undef_handler_addr
    LDR PC, svc_handler_addr
    LDR PC, pftch_abt_handler_addr
    LDR PC, data_abt_handler_addr
    B   .
    @ 무한루프
    LDR PC, irq_handler_addr
    LDR PC, fiq_handler_addr

    reset_handler_addr:     .word reset_handler
    undef_handler_addr:     .word dummy_handler
    svc_handler_addr:       .word dummy_handler
    pftch_abt_handler_addr: .word dummy_handler
    data_abt_handler_addr:  .word dummy_handler
    irq_handler_addr:       .word dummy_handler
    fiq_handler_addr:       .word dummy_handler
vector_end:

reset_handler:
        MRS r0, cpsr
        BIC r1, r0, #0x1F
        ORR r1, r1, #ARM_MODE_BIT_SVC
        MSR cpsr, r1
        LDR sp, =SVC_STACK_TOP

        MRS r0, cpsr
        BIC r1, r0, #0x1F
        ORR r1, r1, #ARM_MODE_BIT_IRQ
        MSR cpsr, r1
        LDR sp, =IRQ_STACK_TOP

        MRS r0, cpsr
        BIC r1, r0, #0x1F
        ORR r1, r1, #ARM_MODE_BIT_FIQ
        MSR cpsr, r1
        LDR sp, =FIQ_STACK_TOP

        MRS r0, cpsr
        BIC r1, r0, #0x1F
        ORR r1, r1, #ARM_MODE_BIT_ABT
        MSR cpsr, r1
        LDR sp, =ABT_STACK_TOP

        MRS r0, cpsr
        BIC r1, r0, #0x1F
        ORR r1, r1, #ARM_MODE_BIT_UND
        MSR cpsr, r1
        LDR sp, =UND_STACK_TOP

        MRS r0, cpsr
        BIC r1, r0, #0x1F
        ORR r1, r1, #ARM_MODE_BIT_SYS
        MSR cpsr, r1
        LDR sp, =USRSYS_STACK_TOP

dummy_handler:
    B .
.end
```

가장 맨 위 `#include` 구문을 보면 C/C++ 언어에서와 마찬가지로, 그대로 헤더 파일을 포함하면 된다.
그리고 `reset_handler` 부분이 새롭게 강화된 모습을 볼 수 있다.
이 코드는 동작 모드 별로 한 번씩 순회하면서 각 메모리 영역의 스택 꼭대기 메모리 주소를 `SP (R13)` 레지스터에 할당하는 과정을 담고 있다.

구체적으로 처음 5 개 코드 라인을 살펴보면 다음과 같다.

```armasm
MRS r0, cpsr 
BIC r1, r0, #0x1F
ORR r1, r1, #ARM_MODE_BIT_SVC
MSR cpsr, r1
LDR sp, =SVC_STACK_TOP
```

- 우선, `MRS (= Move Register from Status register)` 명령어로, CPSR 값을 R0 로 복사한다.
    - 원래 ARM 에서 CPSR 이나 SPSR 에 값을 쓸때, `MRS` 명령어 사용함.
- 그렇게 복사된 R0 값을 하위 5 Bit (=0x1F (=11111)) 에 대해서만 0 으로 `Bit Clear (BIC)` 수행하고 R1 으로 복사한다.
- 현재 R1 은 하위 5 Bit 이 0 으로 초기화 되어 있는 상태인데, 이 값이랑 `ARM_MODE_BIT_SVC (=0x13)` 값과 `OR` 연산 후, R1 에 저장한다.
    - 이는 ARM 동작 모드를 `ARM_MODE_BIT_SVC` 로 모드 지정하려고 하는 작업임.
- `ARM_MODE_BIT_SVC` 로 지정된 R1 을 CPSR 로 `MSR (= Move Status Register from Register)` 복사한다.
- 이 상태에서 SP 를 `SVC_STACK_TOP` 로 로드하면 sp_svc 레지스터에 `SVC_STACK_TOP` 값이 로드된다.

이 과정을 각 ARM 동작 모드에 대해서 반복한다면, 각 동작 모드 별 메모리 스택 설정이 완료된다.

## 5. Makefile 변경

새롭게 정의한 심볼들 (e.g., `ARM_MODE_BIT_SVC`) 을 어셈블러에게 알려줘야 오브젝트 파일을 만들 수 있다. 또한 컴파일러 전처리기 (preprocessor) 에 의해서 처리될 수 있는 `#define` 구문으로 정의된 심볼도 가져오기 위해, arm-none-eabi-gcc 를 사용해서 오브젝트 파일을 만들도록 해야 한다. 따라서, 지난 빌드 자동화를 위해 만들어두었던 `Makefile` 을 아래와 같이 수정한다.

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

# ASM_SRCS 와 ASM_OBJS 는 각각 어셈블리 소스 파일 목록과 오브젝트 파일 목록이다.
ASM_SRCS = $(wildcard boot/*.S) # boot 디렉토리의 모든 S 확장자를 갖는 파일을 목록화
ASM_OBJS = $(patsubst boot/%.S, build/%.o, $(ASM_SRCS)) # pattern substitute 로 원본 패턴 (boot/%.S) 을 치환할 패턴 (build/%.o) 으로 바꾸는데, 대상 문자열 ($(ASM_SRCS)) 에 대해서 수행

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

$(navilos): $(ASM_OBJS) $(LINKER_SCRIPT) # navilos.axf 를 만들기 위해서, 필요한 두 소스: $(ASM_OBJS) $(LINKER_SCRIPT)
	$(LD) -n -T $(LINKER_SCRIPT) -o $(navilos) $(ASM_OBJS)
	$(OC) -O binary $(navilos) $(navilos_bin)
	
build/%.o: boot/%.S
	mkdir -p $(shell dirname $@)
	$(CC) -mcpu=$(MCPU) $(INC_DIRS) $(CFLAGS) -o $@ $<
```

특히 마지막 부분에 `INC_DIRS` 경로를 알려주는 것 뿐만 아니라, `AS` 를 `CC` 로 바꿔서 arm-none-eabi-gcc 로 전처리기까지 처리하도록 하고, 오브젝트 파일로 만들기 위해서 `-c` 옵션을 갖고 있는 `CFLAGS` 를 추가했다.


# 임베디드 펌웨어 부팅 실습 및 검증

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
(gdb) file build/navilos.axf 
Reading symbols from build/navilos.axf...
(gdb) target remote :1234
Remote debugging using :1234
vector_start () at boot/Entry.S:15
15          LDR PC, reset_handler_addr
(gdb) s
vector_end () at boot/Entry.S:34
34              MRS r0, cpsr
(gdb) s
35              BIC r1, r0, #0x1F
(gdb) s
36              ORR r1, r1, #ARM_MODE_BIT_SVC
(gdb) s
37              MSR cpsr, r1
(gdb) s
38              LDR sp, =SVC_STACK_TOP
(gdb) s
vector_end () at boot/Entry.S:40
40              MRS r0, cpsr
(gdb) i r
r0             0x400001d3          1073742291
r1             0x400001d3          1073742291
r2             0x0                 0
r3             0x0                 0
r4             0x0                 0
r5             0x0                 0
r6             0x0                 0
r7             0x0                 0
r8             0x0                 0
r9             0x0                 0
r10            0x0                 0
r11            0x0                 0
r12            0x0                 0
sp             0x3ffffc            0x3ffffc
lr             0x0                 0
pc             0x50                0x50 <vector_end+20>
cpsr           0x400001d3          1073742291
fpscr          0x0                 0
fpsid          0x410330c0          1090728128
fpexc          0x0                 0
MAIR0          0x0                 0
```

위 진행 흐름에서 ARM 동작 모드 중, SVC 의 스택 메모리를 0x300000 부터 0x3FFFFF 까지 가리키도록 설정 해두었는데, SP 레지스터 값이 `0x3ffffc` 인 것을 통해 확인할 수 있다. 여기서 0x3FFFFF 값이 아닌 이유는 마지막 4 Byte 를 스택의 꼭대기에서 제외시켰기 때문이다. 또한, 현재 ARM 동작 모드가 SVC 모드라는 것은 CPSR 값을 보면 되는데 마지막 부분 `0xd3` 을 보면 된다. 이 진수 값이 2진수로 바꾸면 `1101 0011` 이다. 하위 5 Bit (M 필드) 값은 `1 0011` 이다. 즉, 16진수로 `0x13` 인 것을 알 수 있고 이는 우리가 사전에 `ARMv7AR.h` 에 정의해둔 값과 일치하는 것도 검증할 수 있다.

이러한 메모리 맵 설정의 마지막 단계는 USR/SYS 에 대한 영역을 셋업하는데 그 이유는 리셋 벡터가 종료된 후에 자연스럽게 CPSR 이 USR/SYS 모드를 가지고 있어 ARM 동작 모드가 USR/SYS 로 남아있게끔 하기 위함이다. RTOS 의 기본 동작 모드가 SYS 이기 때문이다.