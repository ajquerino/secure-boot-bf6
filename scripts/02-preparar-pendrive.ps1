<#
    02-preparar-pendrive.ps1
    Prepara um pen drive FAT32 com a ferramenta oficial da Microsoft
    (SecureBootRecovery.efi) para injetar o certificado "Windows UEFI CA 2023"
    no DB do firmware.

    Execute no PowerShell COMO ADMINISTRADOR.

    !!! ATENCAO: este script APAGA o disco do pen drive escolhido. !!!
    Confira o Number correto antes de rodar.
#>

Write-Host "=== Preparar pen drive de recuperacao do Secure Boot ===" -ForegroundColor Cyan

# 0. A ferramenta existe?
if (-not (Test-Path "C:\Windows\Boot\EFI\SecureBootRecovery.efi")) {
    Write-Host "SecureBootRecovery.efi NAO encontrado em C:\Windows\Boot\EFI\." -ForegroundColor Red
    Write-Host "Instale as atualizacoes do Windows (jul/2024 ou mais novo) e tente de novo." -ForegroundColor Red
    return
}

# 1. Mostrar discos para identificar o pen drive
Write-Host "`nDiscos detectados:" -ForegroundColor Yellow
Get-Disk | Format-Table Number, FriendlyName, @{n='SizeGB';e={[math]::Round($_.Size/1GB,1)}}, BusType, PartitionStyle -AutoSize

# 2. Pedir o numero do disco do pen drive
$usbDisk = Read-Host "Digite o Number do SEU pen drive (BusType USB)"
$disk = Get-Disk -Number $usbDisk
Write-Host ("Voce escolheu: Disco {0} - {1} - {2} GB - {3}" -f $disk.Number, $disk.FriendlyName, [math]::Round($disk.Size/1GB,1), $disk.BusType) -ForegroundColor Magenta
if ($disk.BusType -ne 'USB') {
    Write-Host "AVISO: esse disco NAO e USB. Abortando por seguranca." -ForegroundColor Red
    return
}
$confirm = Read-Host "Digite APAGAR para confirmar que pode apagar este disco"
if ($confirm -ne 'APAGAR') { Write-Host "Cancelado." -ForegroundColor Red; return }

# 3. Limpar, formatar FAT32 e copiar a ferramenta
Clear-Disk -Number $usbDisk -RemoveData -Confirm:$false
$p = New-Partition -DiskNumber $usbDisk -UseMaximumSize -AssignDriveLetter
Start-Sleep -Seconds 2
Format-Volume -DriveLetter $p.DriveLetter -FileSystem FAT32 -NewFileSystemLabel SBREC -Confirm:$false | Out-Null
$L = "$($p.DriveLetter):"
New-Item -ItemType Directory -Force -Path "$L\EFI\BOOT" | Out-Null
Copy-Item "C:\Windows\Boot\EFI\SecureBootRecovery.efi" "$L\EFI\BOOT\bootx64.efi" -Force

Write-Host "`nOK - pen drive $L pronto." -ForegroundColor Green
Get-ChildItem "$L\EFI\BOOT"

Write-Host "`nProximos passos:" -ForegroundColor Cyan
Write-Host " 1. Secure Boot DESLIGADO na BIOS."
Write-Host " 2. Reinicie e boote pelo pen drive (menu de boot: F9/F7/F11)."
Write-Host " 3. A ferramenta roda e adiciona o certificado 2023."
Write-Host " 4. Remova o pen drive, religue o Secure Boot (Enabled) e salve (F10)."
Write-Host " 5. Verifique: Confirm-SecureBootUEFI  deve dar True."
