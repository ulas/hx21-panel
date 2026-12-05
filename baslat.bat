@echo off
chcp 65001 >nul
cd /d "%~dp0"

if not exist "git-yonet.ps1" (
    echo [HATA] git-yonet.ps1 dosyasi bu klasorde bulunamadi!
    echo Lutfen baslat.bat ve git-yonet.ps1 dosyalarinin ayni klasorde oldugundan emin olun.
    pause
    exit /b
)

powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0git-yonet.ps1"