@echo off
REM build.bat - proje + simulasyon + sentez + bitstream (output\aes_sca_hw.bit)
setlocal
cd /d "%~dp0"
set "VIVADO="
for /d %%D in ("C:\AMDDesignTools\*") do if exist "%%D\Vivado\bin\vivado.bat" set "VIVADO=%%D\Vivado\bin\vivado.bat"
if not defined VIVADO for /d %%D in ("C:\Xilinx\Vivado\*") do if exist "%%D\bin\vivado.bat" set "VIVADO=%%D\bin\vivado.bat"
if not defined VIVADO for /f "delims=" %%V in ('where vivado.bat 2^>nul') do set "VIVADO=%%V"
if not defined VIVADO ( echo Vivado bulunamadi. & pause & exit /b 1 )
echo Vivado: %VIVADO%
if not exist reports mkdir reports
call "%VIVADO%" -mode batch -notrace -source scripts\build.tcl -log reports\vivado_build.log -journal reports\vivado_build.jou
if errorlevel 1 ( echo. & echo *** HATA - ayrinti: reports\vivado_build.log ) else ( echo. & echo *** TAMAM - bitstream: output\aes_sca_hw.bit )
if /i not "%~1"=="nopause" pause
