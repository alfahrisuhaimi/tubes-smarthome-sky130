@echo off
set PATH=C:\altera_lite\25.1std\questa_fse\win64

if exist work rmdir /S /Q work
vlib work
vlog -sv smarthome_core.sv top_de1soc.sv tb.sv