@echo off
REM program.bat - output\hornet_aes_sw.bit'i Nexys 4 DDR'a yukler
setlocal
cd /d "%~dp0"
set "VIVADO="
for /d %%D in ("C:\AMDDesignTools\*") do if exist "%%D\Vivado\bin\vivado.bat" set "VIVADO=%%D\Vivado\bin\vivado.bat"
if not defined VIVADO for /d %%D in ("C:\Xilinx\Vivado\*") do if exist "%%D\bin\vivado.bat" set "VIVADO=%%D\bin\vivado.bat"
if not defined VIVADO for /f "delims=" %%V in ('where vivado.bat 2^>nul') do set "VIVADO=%%V"
if not defined VIVADO ( echo Vivado bulunamadi. & pause & exit /b 1 )
if not exist reports mkdir reports
call "%VIVADO%" -mode batch -notrace -source fpga\program_board.tcl -log reports\vivado_prog.log -journal reports\vivado_prog.jou
if /i not "%~1"=="nopause" pause
endlocal
