<#
    01-diagnostics.ps1
    Read-only diagnosis of the Secure Boot "Invalid signature" problem
    caused by Microsoft's 2011 -> 2023 certificate roll.

    Run in PowerShell AS ADMINISTRATOR (the EFI partition step needs it).
    Nothing here changes the system.
#>

Write-Host "=== Secure Boot diagnosis (2011 vs 2023) ===" -ForegroundColor Cyan

# 1. Is Secure Boot on?
Write-Host "`n[1] Is Secure Boot on?" -ForegroundColor Yellow
try { Confirm-SecureBootUEFI } catch { Write-Host "Could not read (UEFI?)." -ForegroundColor Red }

# 2. Does the DB have the OLD (2011) certificate? (expected: True)
Write-Host "`n[2] DB has 'Windows Production PCA 2011'? (expected True)" -ForegroundColor Yellow
[System.Text.Encoding]::ASCII.GetString((Get-SecureBootUEFI db).bytes) -match 'Production PCA 2011'

# 3. Does the DB have the NEW (2023) certificate? (in the problem: False)
Write-Host "`n[3] DB has 'Windows UEFI CA 2023'? (in the problem: False)" -ForegroundColor Yellow
[System.Text.Encoding]::ASCII.GetString((Get-SecureBootUEFI db).bytes) -match 'Windows UEFI CA 2023'

# 4. What is the REAL boot manager (on the EFI partition) signed with?
Write-Host "`n[4] Signature of the REAL boot manager (EFI partition)" -ForegroundColor Yellow
try {
    mountvol S: /S 2>$null
    Get-PfxCertificate -FilePath "S:\EFI\Microsoft\Boot\bootmgfw.efi" | Select-Object Subject, Issuer
    Write-Host "(If Issuer is 'Windows UEFI CA 2023' and step [3] was False, that is the problem.)" -ForegroundColor Green
} catch {
    Write-Host "Failed to mount/read the EFI partition. Run as Administrator." -ForegroundColor Red
}
