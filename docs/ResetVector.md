# Reset Vector
ARM 코어 기반 임베디드 환경에 전원이 채워지면 가장 우선 보드의 컨트롤러 내부 ARM 코어가 `Reset Vector` 를 읽는다.
이 reset vector 는 메모리 주소 `0x00000000` 을 가리킨다. 즉, ARM 코어는 가장 먼저 이 메모리 주소 0x00000000 에 저장된 명령어를 읽는다.
따라서 임베디드 개발자는 가장 먼저 이 리셋 벡터에 초기 명령어 (부팅을 위한) 를 넣어주어야 한다.

## 부팅 관련 소스코드 모의 제작
앞으로의 실습에서는 `boot` 라는 디렉토리를 만들고 여기에 부팅하는게 필요한 소스코드를 모아둘 예정이다. 
본 실습의 목표는 동작가능한 부팅 소스를 컴파일한 실행 파일을 Reset Vector 에서 읽어서 ARM 임베디드가 처리하는 것을 확인한다.
본 실습을 통해 아직은 아무런 의미가 없는 코드지만 코드를 작성해서 빌드하고 ARM 실행 파일일 만들어서 QEMU 로 실행하고, gdb 로 디버깅하는 일련의 과정을 배운다.

### 1단계: 부팅 어셈블리 코드 작성
우선, boot 디렉토리에 `Entry.S` 최초 어셈블리 파일을 아래와 같이 만든다.

```armasm
    .text
    @ 코드가 위치할 text 섹션

    .code 32
    @ ARM 32비트 명령어 모드

    .global vector_start
    .global vector_end
    @ 외부에서 참조 가능한 심볼로 노출

vector_start:
    MOV R0, R1
    @ R1 값을 R0 으로 복사

vector_end:
    .space 1024, 0
    @ 1024 바이트를 0으로 초기화
```
이 파일을 가지고 ARM 임베디드 보드에서 부팅 시 읽고 수행한다고 하면, 0x00000000 에 32 Bit (=4 Byte) 크기의 MOV R0, R1 명령어가 위치되고, `0x00000004` 부터 1024 Byte 크기만큼 메모리가 0 으로 초기화 되어있는 메모리 상태를 기대할 수 있다.

### 2단계: 작성한 어셈블리 코드 컴파일

아래 명령어로 컴파일하면 오브젝트 파일 (`Entry.o`)이 만들어진다.
```bash
(mdh) dhmin@dhminserver:/mnt/sda/eos-dev-day/boot$ arm-none-eabi-as -march=armv7-a -mcpu=cortex-a8 -o Entry.o ./Entry.S
(mdh) dhmin@dhminserver:/mnt/sda/eos-dev-day/boot$ ls
Entry.o  Entry.S
```
이 오브젝트 파일에는 실제 기계어 코드와 데이터, 코드 안에 정의된 이름들, 다른 파일에 있는 이름을 필요로 한다는 정보가 존재한다.
여기서 두 번째, 세 번째가 `심볼 (Symbol)` 이라고 하는데 예를 들면, `vector_start` 라는 라벨을 만들면 오브젝트 파일 안에는 vector_start 라는 심볼과 그 심볼이 가리키는 주소가 기록된다.

### 3단계: 컴파일된 오브젝트 파일로 바이너리 추출 (검증 용도)
이러한 **심볼 정보를 제외**하고 (제외하지 않으면 심볼이 차지하는 메모리 공간 때문에 우리가 예상한 메모리 주소가 일치하지 않음.), 아래 명령어 사용해서 코드와 데이터만 뽑아서 바이너리를 만들고, 바이너리를 메모리 덤프한다.

```bash
(mdh) dhmin@dhminserver:/mnt/sda/eos-dev-day/boot$ arm-none-eabi-objcopy -O binary Entry.o Entry.bin
(mdh) dhmin@dhminserver:/mnt/sda/eos-dev-day/boot$ hexdump Entry.bin 
0000000 0001 e1a0 0000 0000 0000 0000 0000 0000
0000010 0000 0000 0000 0000 0000 0000 0000 0000
*
0000404
```

실제 바이너리 정보를 첫 줄 부터 확인해보면, 메모리 주소 `0000000` 부분은 파일의 시작 오프셋인데, 첫 4 byte (ARM 이 4 byte 단위로 메모리 주소 관리함) 값이 `0001 e1a0` 이다. 이 0001 e1a0 값은 기계어로 MOV R0, R1 명령어 를 의미한다.
그 뒤로 0이 쭉 채워지고 (`*`은 계속 반복 되는 값을 표시하지 않고 앞의 값 (0) 이 반복된다는 것을 의미한다) 그리고 마지막 `0000404` 주소에서 마무리가 된 것을 확인했다. 이는 404 (Hex) 값을 Decimal 로 바꾸면 `1028` 인 것을 알 수 있다. 정리하자면 초기 작성한 `Entry.S` 파일에 작성된 것 처럼, MOV 명령어 수행 후, 1024 byte 만큼 0 으로 채우라는 바이너리가 그대로 생성된 것을 알 수 있다.

### 4단계: 리눅스 환경에서 동작할 수 있도록 ELF 실행 파일 만들기
QEMU 가 펌웨어 파일을 읽어서 부팅하려면 입력으로 지정한 펌웨어 바이너리 파일이 `ELF 파일` (**ELF.md 파일 참고**)형식이어야 한다. 
ELF 파일을 만들려면 링커 (Linker) 가 필요한데 이 링커란 여러 오브젝트 파일을 묶어서 하나의 ELF 실행 파일로 만들어주는 프로그램이다. 
우리의 목적에 맞도록 링커가 동작되도록 하기 위해, `링커 스크립트 (Linker script)` 를 만들어야 한다.
이 링커 스크립트에는 링커에 정보를 전달해주는 역할을 한다.

아래의 코드처럼 최상위 워킹 디렉토리에 가서 가장 간단한 형태의 작성한 초기 링커 스크립트 (`navilos.ld`) 를 만든다.
참고로 ld 파일은 링커 스크립트 언어 (Domain-specific Language) 로 작성된 파일이다.

```bash
(mdh) dhmin@dhminserver:/mnt/sda/eos-dev-day$ pwd
/mnt/sda/eos-dev-day
```

```ld
ENTRY(vector_start)
SECTIONS
{
	. = 0x0;
	
	
	.text :
	{
		*(vector_start)
		*(.text .rodata)
	}
	.data :
	{
		*(.data)
	}
	.bss :
	{
		*(.bss)
	}
}
```

위 코드에서 `. = 0x0;` 의 의미는 첫 번째 섹션이 메모리 주소 0x00000000에 위치한다는 것을 알려준다. 이를 통해 알 수 있는 위 코드의 특징은 `*(vector_start)` 가 먼저 작성된 것을 통해 메모리 주소 0x00000000 에 Reset Vector 가 위치될 것이라는 점이다.

다음으로 최상위 워킹 디렉토리에서 아래 명령어로 실행 파일을 만든다.
```bash
(mdh) dhmin@dhminserver:/mnt/sda/eos-dev-day$ arm-none-eabi-ld -n -T ./navilos.ld -nostdlib -o navilos.axf boot/Entry.o
```
이 코드는 `navilos.axf` 파일을 만들게 되는데 이게 ARM 보드에서의 전용 실행 파일이다. (여기서 axf 는 elf 의 변형임.)

### 5단계: QEMU 가지고 ARM 보드에서 제작한 부팅 실행 파일 동작시키기

QEMU 를 가지고 axf 파일을 돌려 보기 위해서 아래 명령어를 사용한다.
이때, `-S` 옵션은 QEMU 동작하자마자 멈추라는 옵션이다.
`-gdb tcp::1234,ipv4` 옵션은 `gdb` 를 통해 디버깅하기 위해 gdb 와 연결하기 위한 옵션이다. gdb 로 보지 않고서야 QEMU 로 실행해봤자 터미널 화면에 나오는 것은 아무것도 없기 때문에 우리는 gdb 를 이용해서 검증한다.

```bash
(mdh) dhmin@dhminserver:/mnt/sda/eos-dev-day$ qemu-system-arm -M realview-pb-a8 -kernel navilos.axf -S -gdb tcp::1234,ipv4 -nographic
pulseaudio: set_sink_input_volume() failed
pulseaudio: Reason: Invalid argument
pulseaudio: set_sink_input_mute() failed
pulseaudio: Reason: Invalid argument
```

다른 프로세스를 열어서 아래 명령어로 gdb 에 진입해본다.

```bash
(mdh) dhmin@dhminserver:/mnt/sda/eos-dev-day$ gdb-multiarch navilos.axf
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
Type "apropos word" to search for commands related to "word"...
Reading symbols from navilos.axf...
(No debugging symbols found in navilos.axf)
(gdb)
```

여기서, `target remote:1234` 로 QEMU 랑 연결하고, `x/4bx 0` (메모리 출력 명령으로 4 는 개수, b 는 Byte 단위, x 는 16 진수 출력) 로 메모리 주소를 1 Byte 씩 Hex 로 출력해보면 다음과 같은 결과를 볼 수 있다.

```bash
(gdb) target remote:1234
Remote debugging using :1234
0x00000000 in vector_start ()

(gdb) x/4bx 0
0x0 <vector_start>:     0x01    0x00    0xa0    0xe1
```

4 Byte (ARM 은 32 Bit 명령어 기준임) 로 묶어보면 `0xe1a00001` 이 되는데 (ARM 은 Little Endian) 이 값은 아까 3단계에서 메모리 덤프한 내용이랑 정확히 일치한다.

### 6단계 QEMU 빠져나오기
프로세스 확인 후, 프로세스 kill 수행하면 된다.
```bash
(mdh) dhmin@dhminserver:/mnt/sda/eos-dev-day$ ps -af
UID          PID    PPID  C STIME TTY          TIME CMD
dhmin       1862    1430  0 12:50 tty1     00:00:00 -bash
dhmin       5774    3179  1 17:27 pts/4    00:00:07 qemu-system-arm -M realview-pb-a8 -kernel navilos.a
dhmin       6135    5756  0 17:37 pts/5    00:00:00 ps -af

(mdh) dhmin@dhminserver:/mnt/sda/eos-dev-day$ kill -9 5774
```