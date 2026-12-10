@echo off
REM build_bitstream.bat - HORNET + yazilim AES -> output\hornet_aes_sw.bit (Nexys 4 DDR)
setlocal
cd /d "%~dp0"
if not exist build\aes_sca.elf call run_all.bat nopause
if not exist build\aes_sca.elf ( echo build\aes_sca.elf yok - derleme basarisiz. & goto :end )
set "VIVADO="
for /d %%D in ("C:\AMDDesignTools\*") do if exist "%%D\Vivado\bin\vivado.bat" set "VIVADO=%%D\Vivado\bin\vivado.bat"
if not defined VIVADO for /d %%D in ("C:\Xilinx\Vivado\*") do if exist "%%D\bin\vivado.bat" set "VIVADO=%%D\bin\vivado.bat"
if not defined VIVADO for /f "delims=" %%V in ('where vivado.bat 2^>nul') do set "VIVADO=%%V"
if not defined VIVADO ( echo Vivado bulunamadi. & goto :end )
if not exist reports mkdir reports
call "%VIVADO%" -mode batch -notrace -source fpga\build_bitstream.tcl -log reports\vivado_fpga_build.log -journal reports\vivado_fpga_build.jou
if errorlevel 1 ( echo *** HATA - reports\vivado_fpga_build.log ) else ( echo *** TAMAM - output\hornet_aes_sw.bit )
:end
if /i not "%~1"=="nopause" pause
endlocal
