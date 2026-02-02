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