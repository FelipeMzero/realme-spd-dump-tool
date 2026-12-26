@echo off
cd /d "%~dp0"
echo === Somente leitura: listar particoes e fazer backup da miscdata ===
echo Feche o UnlockTool / Android Multi Tool antes de continuar.
echo Desligue o celular, segure VOL - e conecte o cabo USB (USB 2.0 traseira).
echo.
spd_dump.exe --wait 180 exec_addr 0x65015f08 fdl fdl1-dl.bin 0x65000800 fdl fdl2-dl.bin 0x9efffe00 exec p path "%USERPROFILE%\Desktop" r miscdata reset
echo.
echo Se deu certo, miscdata.bin foi salvo na Area de Trabalho.
pause
