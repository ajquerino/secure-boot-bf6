# Secure Boot "Invalid Signature" after a Windows update (2026) — Diagnosis & Fix

🌐 **Languages:** **English (you are here)** · [Português](README.pt-br.md)

> How to fix the red **"Secure Boot Violation — Invalid signature detected. Check Secure Boot Policy in Setup"** screen that appears when you turn Secure Boot on, caused by Microsoft rolling the Secure Boot certificates from 2011 to 2023.
>
> Real case: **BIOSTAR** board (UEFI-only, no CSM), **Ryzen 5 5600**, **RTX 5060 8GB**, Windows 11. The fix was needed because **Battlefield 6** requires Secure Boot + TPM 2.0 to be enabled.

---

## TL;DR

- **Symptom:** when you enable Secure Boot, the PC shows a red *Invalid signature detected* screen and won't boot into Windows. With Secure Boot off, it boots fine.
- **Cause:** a 2026 Windows update replaced the Windows boot manager with a build signed by the **"Windows UEFI CA 2023"** certificate. The motherboard, however, only had the **2011 certificates** in its Secure Boot database (DB). Without the 2023 key, the firmware rejects the boot.
- **Fix that worked:** use Microsoft's official **`SecureBootRecovery.efi`** tool (already shipped inside Windows) from a **FAT32 USB stick**, with Secure Boot **off**. It adds the **Windows UEFI CA 2023** certificate to the board's DB. Then you turn Secure Boot back on.
- **Result:** `Confirm-SecureBootUEFI` = `True`, 2023 cert present in DB = `True`, Windows booting with Secure Boot on, Battlefield 6 launching normally.

> ⚠️ **None of this involves reflashing the BIOS.** It only adds a certificate to a list — a standard, reversible UEFI operation with no risk of bricking.

### The problem at a glance

![Why the red screen appears](docs/problem.svg)

### The fix at a glance

![The fix via USB stick](docs/fix.svg)

---

## Background: why this happens in 2026

Since Windows 8, most PCs used a set of Microsoft **2011** Secure Boot certificates. Those certificates **start expiring in 2026**:

| Old certificate (2011) | Expires | Replacement (2023) | Role |
|---|---|---|---|
| Microsoft Corporation KEK CA 2011 | Jun 2026 | Microsoft Corporation KEK 2K CA 2023 | Signs DB/DBX updates |
| Microsoft Windows Production PCA 2011 | Oct 2026 | **Windows UEFI CA 2023** | **Signs the Windows boot manager** |
| Microsoft Corporation UEFI CA 2011 | Jun 2026 | Microsoft UEFI CA 2023 | Signs third-party bootloaders / option ROMs |

To keep Secure Boot working, Microsoft has been distributing the **2023 certificates** and a **boot manager signed with 2023** through Windows Update (tied to the BlackLotus mitigation / CVE-2023-24932).

The problem shows up when:

> **Windows is already using the boot binary signed with 2023, but the firmware (BIOS) still only has the 2011 certificate.**

In that state, with Secure Boot on, the firmware finds no key that validates the boot → **Invalid signature**.

---

## What was **NOT** the problem (myths ruled out)

- ❌ **Having removed/reseated the CPU.** Reseating the processor does not touch Secure Boot certificates or the boot manager. It was a timing coincidence.
- ❌ **CSM.** This board is UEFI-only and has no CSM option. Not it.
- ❌ **Booting in Legacy/MBR mode.** Windows was on **UEFI/GPT** (confirmed via `msinfo32` → "BIOS Mode: UEFI").
- ❌ **"The user's fault" for missing the cert.** It isn't. It hit many PCs worldwide in 2026.

---

## Step-by-step diagnosis

> Every command below is **read-only** (changes nothing) unless noted. Run them in **PowerShell** (as Administrator where indicated). A ready-made script is in [`scripts/01-diagnostics.ps1`](scripts/01-diagnostics.ps1).

### 1. Is Secure Boot on?

```powershell
Confirm-SecureBootUEFI
```

### 2. Does the BIOS DB have the OLD (2011) certificate? → expected `True`

```powershell
[System.Text.Encoding]::ASCII.GetString((Get-SecureBootUEFI db).bytes) -match 'Production PCA 2011'
```

### 3. Does the BIOS DB have the NEW (2023) certificate? → in this problem, `False`

```powershell
[System.Text.Encoding]::ASCII.GetString((Get-SecureBootUEFI db).bytes) -match 'Windows UEFI CA 2023'
```

### 4. What is the REAL boot manager signed with? (key step)

The copy under `C:\Windows\Boot\EFI\` can be the **old (2011)** one and mislead you. What matters is the file **that actually boots**, on the EFI partition. Mount the EFI partition and check (PowerShell **as Administrator**):

```powershell
mountvol S: /S
Get-PfxCertificate -FilePath "S:\EFI\Microsoft\Boot\bootmgfw.efi" | Select-Object Subject, Issuer
```

In the real case, the **Issuer** returned **`CN=Windows UEFI CA 2023`** — confirming the diagnosis:

> BIOS DB = 2011 only. Real boot = 2023. → mismatch → red screen.

---

## What did **NOT** work (and why)

### "Restore Factory Keys" in the BIOS
This **resets** the DB to the board's factory keys — which are **2011 only**. It reinforces the problem instead of fixing it.

### Windows registry method (AvailableUpdates)
The "official via Windows" way to install the certificates is:

```powershell
# Does NOT work with Secure Boot DISABLED
reg add HKLM\SYSTEM\CurrentControlSet\Control\Secureboot /v AvailableUpdates /t REG_DWORD /d 0x5944 /f
Start-ScheduledTask -TaskName "\Microsoft\Windows\PI\Secure-Boot-Update"
```

**Catch-22:** Windows **only installs the certificates with Secure Boot ON**. But the PC **won't boot with Secure Boot on** (red screen). The check below kept returning `False`:

```powershell
[System.Text.Encoding]::ASCII.GetString((Get-SecureBootUEFI db).bytes) -match 'Windows UEFI CA 2023'
```

That is why the USB method — which works with Secure Boot off — was required.

---

## ✅ The fix that worked: `SecureBootRecovery.efi` via USB

Recent Windows builds ship a recovery tool (`SecureBootRecovery.efi`) that, run from a USB stick, **injects the "Windows UEFI CA 2023" certificate straight into the firmware DB** — even with Secure Boot off.

### Step 1 — Confirm the tool exists

```powershell
Test-Path C:\Windows\Boot\EFI\SecureBootRecovery.efi   # should be True
```

### Step 2 — Identify the USB disk (CAREFUL!)

```powershell
Get-Disk | Format-Table Number, FriendlyName, @{n='SizeGB';e={[math]::Round($_.Size/1GB,1)}}, BusType, PartitionStyle -AutoSize
```

Note the **Number** of the disk whose **BusType = USB** and whose size matches your stick.
⚠️ **Double-check it** — the next step wipes the chosen disk.

### Step 3 — Format the USB as FAT32 and copy the tool

> Replace `-Number 2` with **your** USB disk number from the previous step. The script uses Windows' own `SecureBootRecovery.efi`, renamed to `bootx64.efi` under `\EFI\BOOT\`. Ready-made: [`scripts/02-prepare-usb.ps1`](scripts/02-prepare-usb.ps1).

```powershell
$usbDisk = 2   # <<< put YOUR USB disk Number here
Clear-Disk -Number $usbDisk -RemoveData -Confirm:$false
$p = New-Partition -DiskNumber $usbDisk -UseMaximumSize -AssignDriveLetter
Start-Sleep -Seconds 2
Format-Volume -DriveLetter $p.DriveLetter -FileSystem FAT32 -NewFileSystemLabel SBREC -Confirm:$false | Out-Null
$L = "$($p.DriveLetter):"
New-Item -ItemType Directory -Force -Path "$L\EFI\BOOT" | Out-Null
Copy-Item "C:\Windows\Boot\EFI\SecureBootRecovery.efi" "$L\EFI\BOOT\bootx64.efi" -Force
"OK - USB $L ready"
Get-ChildItem "$L\EFI\BOOT"
```

### Step 4 — Boot from the USB (Secure Boot OFF)

1. Make sure **Secure Boot is off** in the BIOS.
2. Reboot and open the **boot menu** (on BIOSTAR usually **F9**; otherwise try **F7**/**F11**, or in the BIOS under *Boot* set the stick as Boot #1).
3. Select the **UEFI** entry of the USB stick.
4. The tool runs (may be a quick screen and a reboot). It adds the 2023 certificate to the DB.
5. **Remove the USB stick** after it reboots.

### Step 5 — Turn Secure Boot back on

In the BIOS: **Security → Secure Boot → Enabled → F10 (save)**.
Windows should boot normally, no red screen.

### Step 6 — Verify the win

```powershell
Confirm-SecureBootUEFI
[System.Text.Encoding]::ASCII.GetString((Get-SecureBootUEFI db).bytes) -match 'Windows UEFI CA 2023'
```

Both should return **`True`**. ✅

---

## Important warnings

- ⚠️ **Do not "Restore Factory Keys" or reset the BIOS to defaults** afterwards — that wipes the 2023 certificate and brings the red screen back. If it happens, just repeat the USB process.
- ⚠️ **Do not** run the **revocation** steps for the old certificate (e.g. `AvailableUpdates` with `0x80` / `0x200` from KB5025885). Those **revoke** the 2011 boot and are **irreversible**; they can lock you out of booting. Here we only **add** the new certificate.
- 🔒 Keep **Secure Boot on** (that's what Battlefield 6 and other anti-cheats require) and **TPM 2.0 / AMD fTPM** enabled in the BIOS.
- 🛟 **Safety net:** if anything goes wrong with the USB, the PC still boots with Secure Boot off. No brick risk (no BIOS reflash involved).

---

## Final checklist (what Battlefield 6 requires)

- [x] **Secure Boot** = On (`Confirm-SecureBootUEFI` → True)
- [x] **Windows UEFI CA 2023** certificate in DB (→ True)
- [x] **TPM 2.0 / AMD fTPM** = Enabled (BIOS → Advanced)
- [x] Windows on **UEFI/GPT** (`msinfo32` → BIOS Mode: UEFI)

---

## References

- Microsoft — *Windows Secure Boot certificate expiration and CA updates*
- Microsoft — *KB5025885: How to manage the Windows Boot Manager revocations for Secure Boot changes (CVE-2023-24932)*
- Microsoft — *Secure Boot troubleshooting guide* (use of `SecureBootRecovery.efi`)

---

## 🤖 Credits

The entire **diagnosis, documentation, PowerShell scripts and diagrams** in this repository were built in conversation with **Claude (Anthropic)** — from reasoning about the 2011→2023 certificate roll, to the final USB-stick fix, the bilingual translation and the GitHub publishing. 🙌

*Documented after a real case solved on 2026-12-10. Ready-made scripts in [`scripts/`](scripts/).*
