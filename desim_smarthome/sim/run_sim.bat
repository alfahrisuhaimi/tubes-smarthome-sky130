@echo off
taskkill /F /IM vsimk.exe /IM vish.exe /IM vsim.exe >nul 2>&1
ping -n 2 127.0.0.1 >nul
set PATH=C:\altera_lite\25.1std\questa_fse\win64;%PATH%
vsim -pli C:\Users\alfah\Downloads\DESim\questa.vpi -Lf 220model -Lf altera_mf_ver -Lf verilog -t 1ns -c -do "run -all" tb
