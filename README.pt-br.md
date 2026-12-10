# Secure Boot "Invalid Signature" após atualização do Windows (2026) — Diagnóstico e Solução

🌐 **Idiomas:** [English](README.md) · **Português (você está aqui)**

> Como resolver a tela vermelha **"Secure Boot Violation — Invalid signature detected. Check Secure Boot Policy in Setup"** que aparece ao ligar o Secure Boot, causada pela troca dos certificados de Secure Boot de 2011 para 2023 pela Microsoft.
>
> Caso real: placa **BIOSTAR** (UEFI-only, sem CSM), **Ryzen 5 5600**, **RTX 5060 8GB**, Windows 11 — necessidade surgiu porque o **Battlefield 6** exige Secure Boot + TPM 2.0 ativos.

---

## TL;DR (resumo rápido)

- **Sintoma:** ao habilitar o Secure Boot, o PC mostra uma tela vermelha de *Invalid signature detected* e não entra no Windows. Com o Secure Boot desligado, liga normal.
- **Causa:** uma atualização do Windows (meio de 2026) substituiu o gerenciador de boot do Windows por uma versão assinada com o **certificado "Windows UEFI CA 2023"**. A placa-mãe, porém, só tinha os **certificados de 2011** no banco de dados do Secure Boot (DB). Sem a chave de 2023, o firmware rejeita o boot.
- **Solução que funcionou:** usar a ferramenta oficial da Microsoft **`SecureBootRecovery.efi`** (que já vem no Windows) a partir de um **pen drive FAT32**, com o Secure Boot **desligado**. Ela adiciona o certificado **Windows UEFI CA 2023** ao DB da placa. Depois, religa o Secure Boot.
- **Resultado:** `Confirm-SecureBootUEFI` = `True`, certificado 2023 presente no DB = `True`, Windows bootando com Secure Boot ligado, Battlefield 6 abrindo normalmente.

> ⚠️ **Nada disso envolve regravar a BIOS (flash).** É só adicionar um certificado a uma lista — operação prevista da UEFI, reversível, sem risco de "brick".

### O problema de forma visual

![Por que aparece a tela vermelha](docs/problema.svg)

### A solução de forma visual

![A solução via pen drive](docs/solucao.svg)

---

## Contexto: por que isso acontece em 2026

Desde o Windows 8, a maioria dos PCs usava um conjunto de certificados Microsoft de **2011** no Secure Boot. Esses certificados **começam a expirar em 2026**:

| Certificado antigo (2011) | Expira em | Substituto (2023) | Função |
|---|---|---|---|
| Microsoft Corporation KEK CA 2011 | jun/2026 | Microsoft Corporation KEK 2K CA 2023 | Assina updates do DB/DBX |
| Microsoft Windows Production PCA 2011 | out/2026 | **Windows UEFI CA 2023** | **Assina o gerenciador de boot do Windows** |
| Microsoft Corporation UEFI CA 2011 | jun/2026 | Microsoft UEFI CA 2023 | Assina bootloaders de terceiros / option ROMs |

Para manter o Secure Boot funcionando, a Microsoft vem distribuindo os **certificados de 2023** e um **gerenciador de boot assinado com 2023** via Windows Update (relacionado à mitigação do BlackLotus / CVE-2023-24932).

O problema aparece quando:

> **O Windows já está usando o boot assinado com 2023, mas o firmware (BIOS) ainda só tem o certificado de 2011.**

Nesse estado, com o Secure Boot ligado, o firmware não encontra uma chave que valide o boot → **Invalid signature**.

---

## O que **NÃO** era o problema (mitos descartados)

- ❌ **Ter tirado/limpado o processador.** Reposicionar a CPU não altera certificados de Secure Boot nem o gerenciador de boot. Foi coincidência de timing.
- ❌ **CSM.** Esta placa é UEFI-only e não tem opção de CSM. Não era isso.
- ❌ **Boot em modo Legacy/MBR.** O Windows estava em **UEFI/GPT** (confirmado por `msinfo32` → "Modo BIOS: UEFI").
- ❌ **Faltar o certificado é culpa do usuário.** Não é. Pegou muitos PCs no mundo em 2026.

---

## Diagnóstico passo a passo

> Todos os comandos abaixo são de **leitura** (não alteram nada), exceto onde indicado. Rode no **PowerShell** (como Administrador quando indicado). Script pronto em [`scripts/01-diagnostics.ps1`](scripts/01-diagnostics.ps1).

### 1. O Secure Boot está ligado?

```powershell
Confirm-SecureBootUEFI
```

### 2. O DB da BIOS tem o certificado ANTIGO (2011)?  → esperado `True`

```powershell
[System.Text.Encoding]::ASCII.GetString((Get-SecureBootUEFI db).bytes) -match 'Production PCA 2011'
```

### 3. O DB da BIOS tem o certificado NOVO (2023)?  → no problema, dá `False`

```powershell
[System.Text.Encoding]::ASCII.GetString((Get-SecureBootUEFI db).bytes) -match 'Windows UEFI CA 2023'
```

### 4. Com o que o gerenciador de boot REAL está assinado? (passo-chave)

A cópia em `C:\Windows\Boot\EFI\` pode ser a **antiga (2011)** e enganar. O que importa é o arquivo **que realmente dá boot**, na partição EFI. Monte a partição EFI e verifique (PowerShell **como Administrador**):

```powershell
mountvol S: /S
Get-PfxCertificate -FilePath "S:\EFI\Microsoft\Boot\bootmgfw.efi" | Select-Object Subject, Issuer
```

No caso real, o **Issuer** retornou **`CN=Windows UEFI CA 2023`** — confirmando o diagnóstico:

> DB da BIOS = só 2011. Boot real = 2023. → incompatível → tela vermelha.

---

## O que **NÃO** funcionou (e por quê)

### "Restore Factory Keys" na BIOS
Isso **reseta** o DB para as chaves de fábrica da placa — que são **só de 2011**. Ou seja, reforça o problema, não resolve.

### Método por registro do Windows (AvailableUpdates)
A forma "oficial via Windows" de instalar os certificados é:

```powershell
# NÃO funciona com Secure Boot DESLIGADO
reg add HKLM\SYSTEM\CurrentControlSet\Control\Secureboot /v AvailableUpdates /t REG_DWORD /d 0x5944 /f
Start-ScheduledTask -TaskName "\Microsoft\Windows\PI\Secure-Boot-Update"
```

**Problema (catch-22):** o Windows **só instala os certificados com o Secure Boot LIGADO**. Mas o PC **não liga com o Secure Boot ligado** (tela vermelha). A verificação abaixo continuava dando `False`:

```powershell
[System.Text.Encoding]::ASCII.GetString((Get-SecureBootUEFI db).bytes) -match 'Windows UEFI CA 2023'
```

Por isso foi necessário o método via pen drive, que funciona com o Secure Boot desligado.

---

## ✅ A solução que funcionou: `SecureBootRecovery.efi` via pen drive

A Microsoft incluiu nos Windows recentes uma ferramenta de recuperação (`SecureBootRecovery.efi`) que, rodada a partir de um pen drive, **injeta o certificado "Windows UEFI CA 2023" direto no DB do firmware** — mesmo com o Secure Boot desligado.

### Passo 1 — Confirmar que a ferramenta existe

```powershell
Test-Path C:\Windows\Boot\EFI\SecureBootRecovery.efi   # deve dar True
```

### Passo 2 — Identificar o disco do pen drive (CUIDADO!)

```powershell
Get-Disk | Format-Table Number, FriendlyName, @{n='SizeGB';e={[math]::Round($_.Size/1GB,1)}}, BusType, PartitionStyle -AutoSize
```

Anote o **Number** do disco cujo **BusType = USB** e o tamanho bate com o seu pen drive.
⚠️ **Confira duas vezes** — o próximo passo apaga o disco escolhido.

### Passo 3 — Formatar o pen drive em FAT32 e copiar a ferramenta

> Troque `-Number 2` pelo número do **seu** pen drive do passo anterior. O script usa o `SecureBootRecovery.efi` do próprio Windows, renomeando para `bootx64.efi` em `\EFI\BOOT\`. Pronto em [`scripts/02-prepare-usb.ps1`](scripts/02-prepare-usb.ps1).

```powershell
$usbDisk = 2   # <<< coloque aqui o Number do SEU pen drive
Clear-Disk -Number $usbDisk -RemoveData -Confirm:$false
$p = New-Partition -DiskNumber $usbDisk -UseMaximumSize -AssignDriveLetter
Start-Sleep -Seconds 2
Format-Volume -DriveLetter $p.DriveLetter -FileSystem FAT32 -NewFileSystemLabel SBREC -Confirm:$false | Out-Null
$L = "$($p.DriveLetter):"
New-Item -ItemType Directory -Force -Path "$L\EFI\BOOT" | Out-Null
Copy-Item "C:\Windows\Boot\EFI\SecureBootRecovery.efi" "$L\EFI\BOOT\bootx64.efi" -Force
"OK - pen drive $L pronto"
Get-ChildItem "$L\EFI\BOOT"
```

### Passo 4 — Bootar pelo pen drive (Secure Boot DESLIGADO)

1. Garanta que o **Secure Boot está desligado** na BIOS.
2. Reinicie e abra o **menu de boot** (na BIOSTAR geralmente **F9**; se não, tente **F7**/**F11**, ou pela BIOS em *Boot* escolha o pen drive como Boot #1).
3. Selecione a entrada **UEFI** do pen drive.
4. A ferramenta roda (pode ser uma tela rápida e um reinício). Ela adiciona o certificado 2023 ao DB.
5. **Remova o pen drive** após reiniciar.

### Passo 5 — Religar o Secure Boot

Na BIOS: **Security → Secure Boot → Enabled → F10 (salvar)**.
O Windows deve abrir normalmente, sem tela vermelha.

### Passo 6 — Verificar vitória

```powershell
Confirm-SecureBootUEFI
[System.Text.Encoding]::ASCII.GetString((Get-SecureBootUEFI db).bytes) -match 'Windows UEFI CA 2023'
```

Os dois devem retornar **`True`**. ✅

---

## Avisos importantes

- ⚠️ **Não faça "Restore Factory Keys" nem resete a BIOS para o padrão** depois disso — isso apaga o certificado 2023 e traz a tela vermelha de volta. Se acontecer, basta repetir o processo do pen drive.
- ⚠️ **Não** execute os passos de **revogação** do certificado antigo (ex.: `AvailableUpdates` com `0x80` / `0x200` da KB5025885). Eles **revogam** o boot de 2011 e são **irreversíveis**; podem travar o boot. Aqui só **adicionamos** o certificado novo.
- 🔒 Mantenha o **Secure Boot ligado** (é o que o Battlefield 6 e outros anti-cheats exigem) e o **TPM 2.0 / AMD fTPM** habilitado na BIOS.
- 🛟 **Rede de segurança:** se algo der errado no pen drive, o PC continua ligando com o Secure Boot desligado. Sem risco de brick (não há regravação de BIOS).

---

## Checklist final (o que o Battlefield 6 exige)

- [x] **Secure Boot** = On (`Confirm-SecureBootUEFI` → True)
- [x] Certificado **Windows UEFI CA 2023** no DB (→ True)
- [x] **TPM 2.0 / AMD fTPM** = Enabled (BIOS → Advanced)
- [x] Windows em **UEFI/GPT** (`msinfo32` → Modo BIOS: UEFI)

---

## Referências

- Microsoft — *Windows Secure Boot certificate expiration and CA updates*
- Microsoft — *KB5025885: How to manage the Windows Boot Manager revocations for Secure Boot changes (CVE-2023-24932)*
- Microsoft — *Secure Boot troubleshooting guide* (uso do `SecureBootRecovery.efi`)

---

## 🤖 Créditos

Todo o **diagnóstico, a documentação, os scripts PowerShell e os diagramas** deste repositório foram construídos em conversa com o **Claude (Anthropic)** — do raciocínio sobre a troca de certificados 2011→2023 até a solução final via pen drive, a tradução bilíngue e a publicação no GitHub. 🙌

*Documentado após um caso real resolvido em 10/12/2026. Scripts prontos na pasta [`scripts/`](scripts/).*
