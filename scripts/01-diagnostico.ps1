<#
    01-diagnostico.ps1
    Diagnostico (somente leitura) do problema de Secure Boot "Invalid signature"
    causado pela troca de certificados 2011 -> 2023 da Microsoft.

    Execute no PowerShell COMO ADMINISTRADOR (o passo da particao EFI precisa).
    Nada aqui altera o sistema.
#>

Write-Host "=== Diagnostico Secure Boot (2011 vs 2023) ===" -ForegroundColor Cyan

# 1. Secure Boot esta ligado?
Write-Host "`n[1] Secure Boot ligado?" -ForegroundColor Yellow
try { Confirm-SecureBootUEFI } catch { Write-Host "Nao foi possivel ler (UEFI?)." -ForegroundColor Red }

# 2. DB tem o certificado ANTIGO (2011)? (esperado: True)
Write-Host "`n[2] DB tem 'Windows Production PCA 2011'? (esperado True)" -ForegroundColor Yellow
[System.Text.Encoding]::ASCII.GetString((Get-SecureBootUEFI db).bytes) -match 'Production PCA 2011'

# 3. DB tem o certificado NOVO (2023)? (no problema: False)
Write-Host "`n[3] DB tem 'Windows UEFI CA 2023'? (no problema: False)" -ForegroundColor Yellow
[System.Text.Encoding]::ASCII.GetString((Get-SecureBootUEFI db).bytes) -match 'Windows UEFI CA 2023'

# 4. Com o que o boot REAL (na particao EFI) esta assinado?
Write-Host "`n[4] Assinatura do gerenciador de boot REAL (particao EFI)" -ForegroundColor Yellow
try {
    mountvol S: /S 2>$null
    Get-PfxCertificate -FilePath "S:\EFI\Microsoft\Boot\bootmgfw.efi" | Select-Object Subject, Issuer
    Write-Host "(Se o Issuer for 'Windows UEFI CA 2023' e o passo [3] deu False, esse e o problema.)" -ForegroundColor Green
} catch {
    Write-Host "Falha ao montar/ler a particao EFI. Rode como Administrador." -ForegroundColor Red
}
