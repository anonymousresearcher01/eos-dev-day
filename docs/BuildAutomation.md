# Build Automation
**문제 상황**: ARM 기반 보드에서 실행 가능한 바이너리인 `axf` 파일까지 빌드하는 과정에서 새로운 어셈블리 파일이 생기거나 또는 링킹을 하려는 오브젝트 파일이 추가로 필요한 상황에서 매번 `arm-none-eabi-as` 와 `arm-none-eabi-ld` 로 컴파일하고 링킹하는 과정은 번거롭다.

**해결**: 따라서, 빌드 자동화를 도입해야 한다. 본 실습에서는 `Makefile` 기반의 빌드 자동화 스크립트를 만든다. (이는 Python 이나 Java 로 작성해도 관계 없다.)

## Makefile 제작
최상위 워킹 디렉토리에 `Makefile` 파일을 아래와 같이 제작한다.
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
	$(AS) -march=$(ARCH) -mcpu=$(MCPU) -g -o $@ $<
```

위 Makefile 의 기본 실행 순차는 다음과 같다: (i) `make run` (또는 `make debug`) 실행 시, `$(navilos)` 가 필요한 것을 확인한 후, (ii) `$(navilos)` 는 `$(ASM_OBJS)` 를 필요로 하는데 이는 `build/%.o` 를 통해서, 각 `ASM_OBJS` 목록에 들어있는 파일들을 만들기 위해서, 컴파일 수행. (iii) 그 후, `$(navilos)` 생성을 위해, 링킹 수행, (iv) 최종적으로 QEMU 실행.

빌드만 진행하는 것은 `make all` 명령어를 수행하면 된다.
```bash
(mdh) dhmin@dhminserver:/mnt/sda/eos-dev-day$ make all
mkdir -p build
arm-none-eabi-as -march=armv7-a  -mcpu=cortex-a8 -g -o build/Entry.o boot/Entry.S
boot/Entry.S: Assembler messages:
boot/Entry.S: Warning: end of file in comment; newline inserted
arm-none-eabi-ld -n -T ./navilos.ld -o build/navilos.axf  build/Entry.o
arm-none-eabi-objcopy -O binary build/navilos.axf build/navilos.bin
```

QEMU 로 실행까지 하면서 gdb 와 연결을 하려면 `make debug` 명령어를 수행하면 된다.
```bash
(mdh) dhmin@dhminserver:/mnt/sda/eos-dev-day$ make debug
qemu-system-arm -M realview-pb-a8 -kernel build/navilos.axf -S -gdb tcp::1234,ipv4 -nographic
pulseaudio: set_sink_input_volume() failed
pulseaudio: Reason: Invalid argument
pulseaudio: set_sink_input_mute() failed
pulseaudio: Reason: Invalid argument
```