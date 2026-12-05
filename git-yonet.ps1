# PowerShell GitHub Yonetim Betigi (hx21-panel)
[Console]::OutputEncoding = [System.Text.Encoding]::UTF8

function Show-Menu {
    Clear-Host
    Write-Host "==========================================" -ForegroundColor Cyan
    Write-Host "      GITHUB DEPO YONETIM ARACI" -ForegroundColor Yellow
    Write-Host "==========================================" -ForegroundColor Cyan
    Write-Host "1. Degisiklikleri GitHub'a Gonder (Add + Commit + Push)"
    Write-Host "2. GitHub'daki Guncellemeleri Bilgisayara Cek (Pull)"
    Write-Host "3. Satir Sonlarini LF Olarak Sabitle (.gitattributes + input)"
    Write-Host "4. GitHub'daki Her Seyi Sil ve Yerel Klasoru Zorla Yaz (Force Push)"
    Write-Host "5. Depo Durumunu Kontrol Et (git status)"
    Write-Host "0. Cikis"
    Write-Host "==========================================" -ForegroundColor Cyan
}

do {
    Show-Menu
    $secim = Read-Host "Seciminizi yapin (0-5)"

    switch ($secim) {
        '1' {
            Write-Host "`n--- Degisiklikler Hazirlaniyor ---" -ForegroundColor Green
            git status -s
            $mesaj = Read-Host "`nCommit mesaji girin (Bos birakirsaniz 'Guncelleme' yazilir)"
            if ([string]::IsNullOrWhiteSpace($mesaj)) {
                $mesaj = "Guncelleme - $(Get-Date -Format 'yyyy-MM-dd HH:mm')"
            }
            git add .
            git commit -m "$mesaj"
            git push
            Write-Host "`nIslem tamamlandi!" -ForegroundColor Green
            Pause
        }
        '2' {
            Write-Host "`n--- GitHub'dan Veriler Cekiliyor ---" -ForegroundColor Green
            git pull
            Pause
        }
        '3' {
            Write-Host "`n--- Linux Uyumlu LF Satir Sonu Ayarlaniyor ---" -ForegroundColor Green
            git config --global core.autocrlf input
            "* text=auto eol=lf" | Out-File -FilePath ".gitattributes" -Encoding ascii
            git add .gitattributes
            git commit -m "Satir sonlari LF olarak sabitlendi"
            git push
            Write-Host "`nLF ayari tamamlandi ve GitHub'a islendi." -ForegroundColor Green
            Pause
        }
        '4' {
            Write-Host "`nUYARI: Bu islem GitHub'daki mevcut kodlari silip yerel klasoru uzerine yazar!" -ForegroundColor Red
            $onay = Read-Host "Devam etmek icin 'EVET' yazin"
            if ($onay -eq 'EVET') {
                git add .
                git commit -m "Temiz baslangic (Force Push)"
                git push -u origin main --force
                Write-Host "`nZorunlu gonderim tamamlandi." -ForegroundColor Green
            } else {
                Write-Host "Islem iptal edildi." -ForegroundColor Yellow
            }
            Pause
        }
        '5' {
            Write-Host "`n--- Depo Durumu ---" -ForegroundColor Cyan
            git status
            Pause
        }
        '0' {
            Write-Host "Cikis yapiliyor..." -ForegroundColor Yellow
        }
        default {
            Write-Host "Gecersiz secim! Lutfen 0-5 arasi bir rakam girin." -ForegroundColor Red
            Pause
        }
    }
} while ($secim -ne '0')