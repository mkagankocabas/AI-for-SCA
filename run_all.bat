@echo off
REM ===========================================================================
REM run_all.bat - HORNET yazilim-AES: DERLE (xPack GCC) -> SIM (Vivado xsim)
REM   Python GEREKMEZ. Sentez/lisans GEREKMEZ. Tek tik.
REM ===========================================================================
setlocal enabledelayedexpansion
cd /d "%~dp0"
if not exist reports mkdir reports
if not exist build mkdir build

echo.
echo ===========================================================================
echo  1/2  FIRMWARE DERLEME  (RISC-V GCC, Python gerekmez)
echo ===========================================================================
set "GCC="
for /d %%D in ("C:\AMDDesignTools\*") do if exist "%%D\gnu\riscv\nt\bin\riscv64-unknown-elf-gcc.exe" set "GCC=%%D\gnu\riscv\nt\bin\riscv64-unknown-elf-gcc.exe"
if not defined GCC for /d %%D in ("C:\Xilinx\Vitis\*") do if exist "%%D\gnu\riscv\nt\bin\riscv64-unknown-elf-gcc.exe" set "GCC=%%D\gnu\riscv\nt\bin\riscv64-unknown-elf-gcc.exe"
for /d %%D in ("%APPDATA%\xPacks\@xpack-dev-tools\riscv-none-elf-gcc\*") do if exist "%%D\.content\bin\riscv-none-elf-gcc.exe" set "GCC=%%D\.content\bin\riscv-none-elf-gcc.exe"
if not defined GCC for /d %%D in ("%LOCALAPPDATA%\xPacks\@xpack-dev-tools\riscv-none-elf-gcc\*") do if exist "%%D\.content\bin\riscv-none-elf-gcc.exe" set "GCC=%%D\.content\bin\riscv-none-elf-gcc.exe"
if not defined GCC for /f "delims=" %%G in ('where riscv-none-elf-gcc.exe 2^>nul') do if not defined GCC set "GCC=%%G"
if not defined GCC for /f "delims=" %%G in ('where riscv64-unknown-elf-gcc.exe 2^>nul') do if not defined GCC set "GCC=%%G"
if not defined GCC for /f "delims=" %%G in ('where riscv32-unknown-elf-gcc.exe 2^>nul') do if not defined GCC set "GCC=%%G"
if not defined GCC for /d %%D in ("%LOCALAPPDATA%\Arduino15\packages\*\tools\riscv*\*") do if exist "%%D\bin\riscv-none-elf-gcc.exe" set "GCC=%%D\bin\riscv-none-elf-gcc.exe"
if not defined GCC ( echo HATA: RISC-V GCC bulunamadi ^(xPack riscv-none-elf-gcc^). PATH'e ekleyin. & goto :end )
echo GCC: !GCC!
for %%I in ("!GCC!") do set "GBIN=%%~dpI"
for %%I in ("!GCC!") do set "GNAME=%%~nxI"
set "GPFX=!GNAME:gcc.exe=!"

"!GCC!" -march=rv32im_zicsr_zifencei -mabi=ilp32 -O2 -g -Wall -mstrict-align -ffunction-sections -fdata-sections -Isw\drivers sw\examples\aes-uart-fpga\aes_sca_main.c sw\common\crt0.S sw\common\syscalls.c sw\drivers\uart.c sw\drivers\gpio.c sw\drivers\timer.c sw\drivers\irq.c -nostartfiles -T sw\common\link.ld -Wl,--gc-sections -Wl,--defsym=__imem_size=0x10000 -Wl,--defsym=__dmem_size=0x10000 -Wl,--defsym=__stack_size=0x1000 -Wl,--defsym=__imem_origin=0x0 -Wl,--defsym=__dmem_skip=0x0 -Wl,-Map=build\aes_sca.map -Wl,--no-warn-rwx-segments -lm -o build\aes_sca.elf > reports\build_log.txt 2>&1
if not exist build\aes_sca.elf ( echo. & echo *** DERLEME BASARISIZ: & type reports\build_log.txt & goto :end )
echo ELF: build\aes_sca.elf
"!GBIN!!GPFX!objdump.exe" -d -S build\aes_sca.elf > build\aes_sca.dump 2>nul
"!GBIN!!GPFX!size.exe" build\aes_sca.elf >> reports\build_log.txt 2>nul
echo (ELF boyutlari reports\build_log.txt sonunda)

echo.
echo ===========================================================================
echo  2/2  VIVADO SIMULASYON + HEX + KARSILASTIRMA  (sim.tcl)
echo ===========================================================================
set "VIVADO="
for /d %%D in ("C:\AMDDesignTools\*") do if exist "%%D\Vivado\bin\vivado.bat" set "VIVADO=%%D\Vivado\bin\vivado.bat"
if not defined VIVADO for /d %%D in ("C:\Xilinx\Vivado\*") do if exist "%%D\bin\vivado.bat" set "VIVADO=%%D\bin\vivado.bat"
if not defined VIVADO for /d %%D in ("C:\Xilinx\*") do if exist "%%D\Vivado\bin\vivado.bat" set "VIVADO=%%D\Vivado\bin\vivado.bat"
if not defined VIVADO for /f "delims=" %%V in ('where vivado.bat 2^>nul') do if not defined VIVADO set "VIVADO=%%V"
if not defined VIVADO ( echo HATA: Vivado bulunamadi. & goto :end )
echo Vivado: !VIVADO!
call "!VIVADO!" -mode batch -notrace -source sim.tcl -log reports\vivado_sim.log -journal reports\vivado_sim.jou
if errorlevel 1 ( echo. & echo *** VIVADO HATASI - ayrinti: reports\vivado_sim.log )

echo.
echo =============================== SONUC ====================================
if exist reports\RESULT.txt ( type reports\RESULT.txt ) else ( echo RESULT.txt yok - reports\vivado_sim.log'a bakin. )
echo ===========================================================================

:end
echo.
if /i not "%~1"=="nopause" pause
endlocal
