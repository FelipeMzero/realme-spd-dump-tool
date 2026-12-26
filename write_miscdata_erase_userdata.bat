@echo off
cd /d "%~dp0"
set "TARGET=data\miscdata.bin"

if not exist "%TARGET%" (
    echo ERRO: Arquivo "%TARGET%" nao encontrado.
    pause
    exit /b 1
)

for %%F in ("%TARGET%") do set "FILESIZE=%%~zF"
echo =====================================================================
echo  AVISO: ESTE SCRIPT VAI GRAVAR miscdata E APAGAR userdata!
echo  Arquivo: %CD%\%TARGET%
echo  Tamanho: %FILESIZE% bytes (esperado: 1048576 bytes / 1 MB)
echo  Backup original: %USERPROFILE%\Desktop\miscdata.bin
echo =====================================================================
if not "%FILESIZE%"=="1048576" (
    echo.
    echo [ATENCAO] O arquivo NAO tem 1048576 bytes exatos!
    echo           Verifique antes de continuar para evitar corromper a particao.
    echo.
)
echo Feche o UnlockTool / Android Multi Tool antes de continuar.
echo Desligue o celular, segure VOL - e conecte o cabo USB apos confirmar.
echo.
pause
echo.
spd_dump.exe --wait 180 exec_addr 0x65015f08 fdl fdl1-dl.bin 0x65000800 fdl fdl2-dl.bin 0x9efffe00 exec w miscdata "%TARGET%" e userdata reset
echo.
pause
