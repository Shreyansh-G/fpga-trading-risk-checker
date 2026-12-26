@echo off
rem Usage: simulation\run.bat [rtl or exercises] [module]
setlocal
cd /d "%~dp0.."
where iverilog >nul 2>nul
if errorlevel 1 goto :missing
set "SRC=%~1"
if "%SRC%"=="" set "SRC=rtl"
if "%~2"=="" goto :all
call :one %~2
if errorlevel 1 goto :failed
goto :passed

:all
for %%M in (order_validator position_tracker risk_controller trading_top) do (
  call :one %%M
  if errorlevel 1 goto :failed
)

:passed
echo ALL PASSED
exit /b 0

:missing
echo iverilog was not found. Install Icarus Verilog and tick "Add to PATH", then restart VS Code.
exit /b 1

:failed
echo STOPPED: a test failed or did not compile
exit /b 1

:one
echo === %1 (%SRC%)
set "FILES=%SRC%/%1.sv"
if "%1"=="trading_top" set "FILES=%SRC%/order_validator.sv %SRC%/position_tracker.sv %SRC%/risk_controller.sv %SRC%/trading_top.sv"
iverilog -g2012 -o simulation/%1.vvp testbench/tb_%1.sv %FILES%
if errorlevel 1 exit /b 1
vvp -n simulation/%1.vvp
exit /b %errorlevel%
