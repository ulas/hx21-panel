# ==============================================================================
# GELISMIS GITHUB & GIT DEPO YONETIM ARACI (hx21-panel)
# ==============================================================================
[Console]::OutputEncoding = [System.Text.Encoding]::UTF8
$Host.UI.RawUI.WindowTitle = "GitHub Depo Yonetim Araci"

function Get-RepoInfo {
    $isGit = Test-Path ".git"
    if (-not $isGit) {
        return @{ IsGit = $false; Branch = "YOK"; Remote = "Bagli Degil"; Changes = 0 }
    }
    $branch = (git rev-parse --abbrev-ref HEAD 2>$null)
    if (-not $branch) { $branch = "main" }
    $remote = (git remote get-url origin 2>$null)
    if (-not $remote) { $remote = "Remote Tanimsiz" }
    $changes = (git status --porcelain 2>$null | Measure-Object).Count
    return @{ IsGit = $true; Branch = $branch; Remote = $remote; Changes = $changes }
}

function Show-Header {
    Clear-Host
    $info = Get-RepoInfo
    Write-Host "==================================================================" -ForegroundColor Cyan
    Write-Host "             GELISMIS GITHUB DEPO YONETIM ARACI" -ForegroundColor Yellow
    Write-Host "==================================================================" -ForegroundColor Cyan
    if ($info.IsGit) {
        Write-Host " Klasor : " -NoNewline; Write-Host (Get-Location) -ForegroundColor White
        Write-Host " Depo   : " -NoNewline; Write-Host $info.Remote -ForegroundColor DarkCyan
        Write-Host " Dal    : " -NoNewline; Write-Host $info.Branch -ForegroundColor Green -NoNewline
        Write-Host "  |  Bekleyen Degisiklik: " -NoNewline
        if ($info.Changes -gt 0) {
            Write-Host "$($info.Changes) dosya" -ForegroundColor Yellow
        } else {
            Write-Host "Temiz (0)" -ForegroundColor Gray
        }
    } else {
        Write-Host " UYARI: Bu klasorde henuz Git deposu baslatilmamis!" -ForegroundColor Red
    }
    Write-Host "==================================================================" -ForegroundColor Cyan
    Write-Host " [TEMEL ISLEMLER]" -ForegroundColor DarkYellow
    Write-Host "  1. Hizli Guncelleme Gonder (Add + Commit + Push)"
    Write-Host "  2. Uzak Depodan Cek ve Birlestir (Pull --rebase)"
    Write-Host "  3. Detayli Durum ve Son 10 Commit Gecmisini Gor"
    Write-Host ""
    Write-Host " [DOSYA & TEMIZLIK YONETIMI]" -ForegroundColor DarkYellow
    Write-Host "  4. Dosyayi Bilgisayardan Silmeden GitHub'dan Kaldir (.gitignore)"
    Write-Host "  5. Kaydedilmemis Degisiklikleri Geri Al (Discard Changes)"
    Write-Host "  6. Son Commit'i Geri Al (Soft Reset - Dosyalar Korunur)"
    Write-Host ""
    Write-Host " [DAL (BRANCH), SURUM & YEDEKLEME]" -ForegroundColor DarkYellow
    Write-Host "  7. Dal (Branch) Yonetimi (Olustur / Gecis Yap / Sil)"
    Write-Host "  8. Surum Etiketi (Version Tag) Olustur ve Gonder (v1.0.0 vb.)"
    Write-Host "  9. Projenin Tam Yerel Yedegini Al (.zip Arsivi)"
    Write-Host ""
    Write-Host " [SISTEM & TEHLIKELI ISLEMLER]" -ForegroundColor Red
    Write-Host " 10. Linux LF Satir Sonu Sabitleme (.gitattributes + autocrlf)"
    Write-Host " 11. Sifirla / GitHub Uzerine Zorla Yaz (Force Push / Yeni Repo)"
    Write-Host "  0. Cikis"
    Write-Host "==================================================================" -ForegroundColor Cyan
}

do {
    Show-Header
    $secim = Read-Host " Islem numarasini girin (0-11)"

    switch ($secim) {
        '1' {
            Write-Host "`n--- [1] Degisiklikler Hazirlaniyor ---" -ForegroundColor Green
            git status -s
            $count = (git status --porcelain | Measure-Object).Count
            if ($count -eq 0) {
                Write-Host "Gonderilecek yeni bir degisiklik bulunamadi." -ForegroundColor Yellow
                Pause; break
            }
            $mesaj = Read-Host "`nCommit mesaji (Bos birakilirsa otomatik tarih/saat yazilir)"
            if ([string]::IsNullOrWhiteSpace($mesaj)) {
                $mesaj = "Guncelleme - $(Get-Date -Format 'yyyy-MM-dd HH:mm')"
            }
            git add .
            git commit -m "$mesaj"
            $branch = git rev-parse --abbrev-ref HEAD
            git push -u origin $branch
            Write-Host "`nBasariyla GitHub'a gonderildi!" -ForegroundColor Green
            Pause
        }
        '2' {
            Write-Host "`n--- [2] Uzak Depodan Guncellemeler Cekiliyor ---" -ForegroundColor Green
            $branch = git rev-parse --abbrev-ref HEAD
            git pull origin $branch --rebase
            Pause
        }
        '3' {
            Write-Host "`n--- [3] Depo Durumu ---" -ForegroundColor Cyan
            git status
            Write-Host "`n--- Son 10 Commit Gecmisi ---" -ForegroundColor Cyan
            git log --oneline --graph --decorate -n 10
            Pause
        }
        '4' {
            Write-Host "`n--- [4] Dosya/Klasoru Yerelden Silmeden GitHub'dan Kaldir ---" -ForegroundColor Yellow
            Write-Host "Ornek: git-yonet.ps1 veya gizli-ayarlar.json" -ForegroundColor Gray
            $hedef = Read-Host "GitHub'dan kaldirilacak dosya/klasor adini yazin"
            if (-not [string]::IsNullOrWhiteSpace($hedef)) {
                git rm -r --cached --ignore-unmatch "$hedef"
                if (-not (Test-Path ".gitignore")) { New-Item ".gitignore" -ItemType File | Out-Null }
                $icerik = Get-Content ".gitignore" -ErrorAction SilentlyContinue
                if ($icerik -notcontains $hedef) {
                    "`n$hedef" | Out-File -FilePath ".gitignore" -Append -Encoding utf8
                }
                git add .gitignore
                git commit -m "$hedef repodan kaldirildi ve gitignore eklendi"
                $branch = git rev-parse --abbrev-ref HEAD
                git push origin $branch
                Write-Host "`n'$hedef' bilgisayarinizda korundu ancak GitHub'dan kaldirildi." -ForegroundColor Green
            }
            Pause
        }
        '5' {
            Write-Host "`nUYARI: Henuz commit atmadiginiz TUM degisiklikler silinecek!" -ForegroundColor Red
            $onay = Read-Host "Onaylamak icin 'EVET' yazin"
            if ($onay -eq 'EVET') {
                git checkout -- .
                git clean -fd
                Write-Host "Tum kaydedilmemis degisiklikler temizlendi." -ForegroundColor Green
            } else {
                Write-Host "Iptal edildi." -ForegroundColor Yellow
            }
            Pause
        }
        '6' {
            Write-Host "`n--- [6] Son Commit Geri Aliniyor (Dosyalariniz Silinmez) ---" -ForegroundColor Yellow
            git log -n 1 --oneline
            $onay = Read-Host "Son commit'i geri almak istiyor musunuz? (E/H)"
            if ($onay -eq 'E' -or $onay -eq 'e') {
                git reset --soft HEAD~1
                Write-Host "Son commit geri alindi. Degisiklikleriniz hazirlik alaninda bekliyor." -ForegroundColor Green
            }
            Pause
        }
        '7' {
            Write-Host "`n--- [7] Dal (Branch) Yonetimi ---" -ForegroundColor Cyan
            git branch -a
            Write-Host "`n1. Yeni dal olustur ve gec"
            Write-Host "2. Var olan dala gec"
            Write-Host "3. Yerel dali sil"
            $bSecim = Read-Host "Secim (1-3)"
            if ($bSecim -eq '1') {
                $yeniDal = Read-Host "Yeni dal adi (orn: gelistirme)"
                git checkout -b $yeniDal
            } elseif ($bSecim -eq '2') {
                $hedefDal = Read-Host "Gecilecek dal adi (orn: main)"
                git checkout $hedefDal
            } elseif ($bSecim -eq '3') {
                $silDal = Read-Host "Silinecek dal adi"
                git branch -d $silDal
            }
            Pause
        }
        '8' {
            Write-Host "`n--- [8] Surum Etiketi (Tag) Olustur ---" -ForegroundColor Cyan
            Write-Host "Mevcut etiketler:" -ForegroundColor Gray
            git tag
            $tagAdi = Read-Host "`nYeni surum etiketi girin (orn: v1.0.0)"
            $tagNot = Read-Host "Surum aciklamasi"
            if (-not [string]::IsNullOrWhiteSpace($tagAdi)) {
                git tag -a $tagAdi -m "$tagNot"
                git push origin $tagAdi
                Write-Host "Etiket '$tagAdi' olusturuldu ve GitHub'a gonderildi!" -ForegroundColor Green
            }
            Pause
        }
        '9' {
            Write-Host "`n--- [9] Tam Yerel Yedek Aliniyor ---" -ForegroundColor Green
            $klasorAdi = Split-Path -Leaf (Get-Location)
            $ustKlasor = Split-Path -Parent (Get-Location)
            $tarih = Get-Date -Format "yyyyMMdd_HHmm"
            $yedekYolu = Join-Path $ustKlasor "${klasorAdi}_YEDEK_${tarih}.zip"
            Compress-Archive -Path * -DestinationPath $yedekYolu -Force
            Write-Host "Yedek basariyla olusturuldu:" -ForegroundColor Green
            Write-Host $yedekYolu -ForegroundColor White
            Pause
        }
        '10' {
            Write-Host "`n--- [10] Linux LF Satir Sonu Sabitleme ---" -ForegroundColor Green
            git config --global core.autocrlf input
            "* text=auto eol=lf" | Out-File -FilePath ".gitattributes" -Encoding ascii
            git add .gitattributes
            git commit -m "Satir sonlari LF olarak sabitlendi"
            $branch = git rev-parse --abbrev-ref HEAD
            git push origin $branch
            Write-Host "LF ayari tamamlandi! install.sh gibi dosyalar Linux uyumlu korunacak." -ForegroundColor Green
            Pause
        }
        '11' {
            Write-Host "`n========================================================" -ForegroundColor Red
            Write-Host " TEHLIKELI BOLGE: ZORLA YAZMA VE GECMIS SIFIRLAMA" -ForegroundColor Red
            Write-Host "========================================================" -ForegroundColor Red
            Write-Host "1. Mevcut gecmisi koruyarak GitHub'in uzerine zorla yaz (Force Push)"
            Write-Host "2. Tum gecmisi sil, sifirdan tek commit ile GitHub'a yaz (Hard Reset)"
            Write-Host "3. Yeni bir GitHub URL'si bagla (git remote set-url)"
            $tSecim = Read-Host "Secim (1-3 veya iptal icin Enter)"
            if ($tSecim -eq '1') {
                $onay = Read-Host "GitHub'daki kodlar ezilecek. Onay icin 'EVET' yazin"
                if ($onay -eq 'EVET') {
                    git add .
                    git commit -m "Zorunlu guncelleme" -ErrorAction SilentlyContinue
                    $branch = git rev-parse --abbrev-ref HEAD
                    git push -u origin $branch --force
                    Write-Host "Force push tamamlandi." -ForegroundColor Green
                }
            } elseif ($tSecim -eq '2') {
                $onay = Read-Host "TUM COMMIT GECMISI SILINECEK! Onay icin 'SIFIRLA' yazin"
                if ($onay -eq 'SIFIRLA') {
                    $url = git remote get-url origin
                    Remove-Item -Recurse -Force .git
                    git init
                    git branch -M main
                    git remote add origin $url
                    git add .
                    git commit -m "Temiz baslangic"
                    git push -u origin main --force
                    Write-Host "Repo gecmisi sifirlandi ve tertemiz yuklendi!" -ForegroundColor Green
                }
            } elseif ($tSecim -eq '3') {
                $yeniUrl = Read-Host "Yeni GitHub repo HTTPS adresini yapistirin"
                if (-not [string]::IsNullOrWhiteSpace($yeniUrl)) {
                    if (git remote get-url origin 2>$null) {
                        git remote set-url origin $yeniUrl
                    } else {
                        git remote add origin $yeniUrl
                    }
                    Write-Host "Uzak depo adresi guncellendi: $yeniUrl" -ForegroundColor Green
                }
            }
            Pause
        }
        '0' {
            Write-Host "Cikis yapiliyor..." -ForegroundColor Yellow
        }
        default {
            Write-Host "Gecersiz secim!" -ForegroundColor Red
            Pause
        }
    }
} while ($secim -ne '0')