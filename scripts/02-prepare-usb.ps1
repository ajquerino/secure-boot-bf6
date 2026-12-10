<#
    02-prepare-usb.ps1
    Prepares a FAT32 USB stick with Microsoft's official tool
    (SecureBootRecovery.efi) to inject the "Windows UEFI CA 2023"
    certificate into the firmware DB.

    Run in PowerShell AS ADMINISTRATOR.

    !!! WARNING: this script WIPES the chosen USB disk. !!!
    Double-check the correct Number before running.
#>

Write-Host "=== Prepare Secure Boot recovery USB ===" -ForegroundColor Cyan

# 0. Does the tool exist?
if (-not (Test-Path "C:\Windows\Boot\EFI\SecureBootRecovery.efi")) {
    Write-Host "SecureBootRecovery.efi NOT found in C:\Windows\Boot\EFI\." -ForegroundColor Red
    Write-Host "Install Windows updates (Jul 2024 or newer) and try again." -ForegroundColor Red
    return
}

# 1. Show disks to identify the USB stick
Write-Host "`nDetected disks:" -ForegroundColor Yellow
Get-Disk | Format-Table Number, FriendlyName, @{n='SizeGB';e={[math]::Round($_.Size/1GB,1)}}, BusType, PartitionStyle -AutoSize

# 2. Ask for the USB disk number
$usbDisk = Read-Host "Enter the Number of YOUR USB stick (BusType USB)"
$disk = Get-Disk -Number $usbDisk
Write-Host ("You chose: Disk {0} - {1} - {2} GB - {3}" -f $disk.Number, $disk.FriendlyName, [math]::Round($disk.Size/1GB,1), $disk.BusType) -ForegroundColor Magenta
if ($disk.BusType -ne 'USB') {
    Write-Host "WARNING: that disk is NOT USB. Aborting for safety." -ForegroundColor Red
    return
}
$confirm = Read-Host "Type ERASE to confirm you may wipe this disk"
if ($confirm -ne 'ERASE') { Write-Host "Cancelled." -ForegroundColor Red; return }

# 3. Clear, format FAT32 and copy the tool
Clear-Disk -Number $usbDisk -RemoveData -Confirm:$false
$p = New-Partition -DiskNumber $usbDisk -UseMaximumSize -AssignDriveLetter
Start-Sleep -Seconds 2
Format-Volume -DriveLetter $p.DriveLetter -FileSystem FAT32 -NewFileSystemLabel SBREC -Confirm:$false | Out-Null
$L = "$($p.DriveLetter):"
New-Item -ItemType Directory -Force -Path "$L\EFI\BOOT" | Out-Null
Copy-Item "C:\Windows\Boot\EFI\SecureBootRecovery.efi" "$L\EFI\BOOT\bootx64.efi" -Force

Write-Host "`nOK - USB $L ready." -ForegroundColor Green
Get-ChildItem "$L\EFI\BOOT"

Write-Host "`nNext steps:" -ForegroundColor Cyan
Write-Host " 1. Secure Boot OFF in the BIOS."
Write-Host " 2. Reboot and boot from the USB (boot menu: F9/F7/F11)."
Write-Host " 3. The tool runs and adds the 2023 certificate."
Write-Host " 4. Remove the USB, turn Secure Boot back on (Enabled) and save (F10)."
Write-Host " 5. Verify: Confirm-SecureBootUEFI  should return True."
