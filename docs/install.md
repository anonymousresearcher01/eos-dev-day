
# 임베디드 운영체제 (Embedded Operating Systems) 개요
`임베디드 운영체제`: 특정 하드웨어들에 내장되어 지는 운영체제로 일반적으로 사용되는 운영체제의 일부 기능들이 구현된 작은 범주의 운영체제이다. 이는 하드웨어 동작을 운용하는 펌웨어 (소프트웨어) 에 포함되어 내장된다.

## Real Time OS (RTOS)
본 프로젝트는 운영체제의 응답 및 동작이 즉각적으로 이루어져 실시간성이 확보되어야 하는 특징을 갖는 `RTOS` 를 기반으로 한다. 본 프로젝트는 [임베디드 OS 개발 프로젝트](https://product.kyobobook.co.kr/detail/S000001033087) 도서의 내용을 기반으로 진행되며, 책의 저자가 작성해둔 [Navilos](https://github.com/navilera/Navilos) 라는 RTOS 를 만드는 과정을 배운다.

그러나 본 프로젝트의 모든 코드와 문서는 도서의 내용에만 의존하지 않고, 새롭게 학습한 내용도 담고 있고, 유효하지 않은 라이브러리나 툴킷의 이슈로 인해 동작하지 모든 코드를 수정 및 보완한 내용도 포함하고 있다.

# 임베디드 운영체제 개발 환경 셋업

## 장비
임베디드 운영체제를 포함한 소프트웨어는 당연하게도 임베디드 하드웨어가 존재해야만 있을 수 있다. 예를 들어, [BeagleBone® Black](https://www.beagleboard.org/boards/beaglebone-black) 또는 [Raspberry Pi](https://www.raspberrypi.com/) 등의 개발 보드를 사는 것도 좋은데 본 프로젝트에서는 굳이 돈을 들여 사지 않고 [QEMU](https://www.qemu.org/) 라는 Emulator 로 대체한다.

## 개발 환경 OS
리눅스 구성을 기본으로 하고 있어서, Ubuntu 설치를 권장하거나 윈도우라면 [WSL](https://learn.microsoft.com/ko-kr/windows/wsl/install) 설치 배포판 사용도 괜찮다.

## 타겟 하드웨어를 위한 컴파일러
호스트 머신에서 작성한 소프트웨어 펌웨어 코드를 타겟하는 하드웨어에서 동작시키기 위해서는 타겟하는 하드웨어를 위한 전용 저수준 바이너리 (실행 파일) 가 필요하다.
이를 위해, 타겟 하드웨어 전용의 컴파일러가 필요하다.
예를 들어, ARM 이면 ARM 전용 컴파일러가 MIPS 면 MIPS 전용, x86 아키텍쳐 기반 프로세서를 탑재한 보드는 x86 컴파일러를 사용해야 한다.

본 프로젝트에서는 호스트 시스템에서 컴파일한 바이너리를 ARM 기반 타겟 임베디드 하드웨어에 배포하고 실행하는 크로스 컴파일 시나리오를 따르고 있고, `GCC` 를 사용한다.

아래와 같이 'gcc-arm-' 으로 시작하는 패키지 중에서 `gcc-arm-none-eabi` 를 설치한다.

```bash
# gcc-arm-none-eabi 패키지 설치
(mdh) dhmin@dhminserver:/mnt/sda/eos-dev-day$ sudo apt install gcc-arm-none-eabi
```

그 후, GCC 의 기본 설정 정보와 버전을 아래와 같이 확인할 수 있다.

```bash
(mdh) dhmin@dhminserver:/mnt/sda/eos-dev-day/docs$ arm-none-eabi-gcc -v
Using built-in specs.
COLLECT_GCC=arm-none-eabi-gcc
COLLECT_LTO_WRAPPER=/usr/lib/gcc/arm-none-eabi/9.2.1/lto-wrapper
...
Thread model: single
gcc version 9.2.1 20191025 (release) [ARM/arm-9-branch revision 277599] (15:9-2019-q4-0ubuntu1) 
```

## QEMU 설치
QEMU 는 여러 환경 (e.g., x86 이나 ARM 등) 을 가상 머신화 하여 프로그램을 실행시킬 수 있는 에뮬레이터이다.

아래와 같이 설치 후 버전 체크를 진행한다.
```bash
# QEMU 설치
(mdh) dhmin@dhminserver:/mnt/sda/eos-dev-day$ sudo apt install qemu-system-arm

# QEMU 버전 체크
(mdh) dhmin@dhminserver:/mnt/sda/eos-dev-day$ qemu-system-arm --version
QEMU emulator version 4.2.1 (Debian 1:4.2-3ubuntu6.30)
Copyright (c) 2003-2019 Fabrice Bellard and the QEMU Project developers
```

### QEMU 가 지원하는 가상 머신 설치
QEMU 에서는 많은 가상 머신 설치를 지원하는데 아래와 같이 어떤 종류의 머신을 지원하는지 확인할 수 있고, 그 중에서 본 프로젝트에서는 `realview-pb-a8 (RealViewPB)`을 설치하는 것을 가정한다.

```bash
(mdh) dhmin@dhminserver:/mnt/sda/eos-dev-day$ qemu-system-arm -M ?
Supported machines are:
akita                Sharp SL-C1000 (Akita) PDA (PXA270)
ast2500-evb          Aspeed AST2500 EVB (ARM1176)
ast2600-evb          Aspeed AST2600 EVB (Cortex A7)
borzoi               Sharp SL-C3100 (Borzoi) PDA (PXA270)
canon-a1100          Canon PowerShot A1100 IS
cheetah              Palm Tungsten|E aka. Cheetah PDA (OMAP310)
...
palmetto-bmc         OpenPOWER Palmetto BMC (ARM926EJ-S)
raspi2               Raspberry Pi
realview-eb          ARM RealView Emulation Baseboard (ARM926EJ-S)
realview-eb-mpcore   ARM RealView Emulation Baseboard (ARM11MPCore)
realview-pb-a8       ARM RealView Platform Baseboard for Cortex-A8
realview-pbx-a9      ARM RealView Platform Baseboard Explore for Cortex-A9
romulus-bmc          OpenPOWER Romulus BMC (ARM1176)
sabrelite            Freescale i.MX6 Quad SABRE Lite Board (Cortex A9)
...
xilinx-zynq-a9       Xilinx Zynq Platform Baseboard for Cortex-A9
z2                   Zipit Z2 (PXA27x)
```

QEMU 로 에뮬레이션하는 가상 머신도 결국 하나의 머신이므로, 우리는 가상적으로라도 RealViewPB 머신 (ARM 기반 임베디드 보드) 를 갖춘 셈이다.

## GDB 설치
QEMU 실행 중 `gdb` 를 사용해서 디버깅하는데 사용할 예정이니 아래와 같이 설치한다.

```bash
(mdh) dhmin@dhminserver:/mnt/sda/eos-dev-day$ sudo apt install gdb-multiarch
```