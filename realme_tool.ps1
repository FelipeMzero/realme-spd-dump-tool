<#
.SYNOPSIS
    Realme SPD Dump Tool - Utilitário em pt-BR para aparelhos Realme Unisoc/Spreadtrum.
.DESCRIPTION
    Interface interativa com menus para:
      1 - Listar partições
      2 - Dump de arquivos (salva em .\output\)
      3 - Gravação de arquivos (lê de .\input\)
      4 - Erase userdata (e limpeza de partições)
      5 - Selecionar modelo / perfil Realme
      6 - Configurações de conexão (wait, exec_addr, kick, verbose, FDL sign, etc.)
      7 - Ajuda e dicas de conexão
#>

$ErrorActionPreference = "Continue"
[Console]::OutputEncoding = [System.Text.Encoding]::UTF8

# Diretórios principais
$ScriptDir   = Split-Path -Parent $MyInvocation.MyCommand.Path
$SpdDumpExe  = Join-Path $ScriptDir "spd_dump.exe"
$OutputDir   = Join-Path $ScriptDir "output"
$InputDir    = Join-Path $ScriptDir "input"
$ProfilesFile = Join-Path $ScriptDir "perfis_realme.json"
$LogDir      = Join-Path $ScriptDir "Log"

# Garante que as pastas obrigatórias existam
foreach ($dir in @($OutputDir, $InputDir, $LogDir, (Join-Path $ScriptDir "fdl"))) {
    if (-not (Test-Path -LiteralPath $dir)) {
        New-Item -ItemType Directory -Path $dir -Force | Out-Null
    }
}

# Configurações de sessão
$script:Config = [ordered]@{
    WaitSeconds   = 180
    VerboseLevel  = 1
    UseExecAddr   = $true
    UseSignFdl    = $false
    UseKick       = $false
    KickMode      = 2
    BlockSize     = 0
    PostCommand   = "reset" # reset | poweroff | reboot-recovery | reboot-fastboot | none
    SaveLogs      = $true
}

# Carrega perfis Realme
function Load-Profiles {
    if (Test-Path -LiteralPath $ProfilesFile) {
        try {
            $json = Get-Content -LiteralPath $ProfilesFile -Raw -Encoding UTF8 | ConvertFrom-Json
            if ($json.perfis -and $json.perfis.Count -gt 0) {
                return @($json.perfis)
            }
        } catch {
            Write-Host "[AVISO] Falha ao ler perfis_realme.json: $($_.Exception.Message)" -ForegroundColor Yellow
        }
    }

    # Perfil padrão de emergência caso o JSON não exista
    return @(
        [PSCustomObject]@{
            id             = "rmx3834"
            nome           = "Realme Note 50 (RMX3834)"
            soc            = "UMS9230 (Unisoc T612)"
            modelos        = "RMX3834"
            exec_addr      = "0x65015f08"
            fdl1           = "fdl1-dl.bin"
            fdl1_addr      = "0x65000800"
            fdl2           = "fdl2-dl.bin"
            fdl2_addr      = "0x9efffe00"
            fdl1_sign      = "fdl1-sign.bin"
            fdl2_sign      = "fdl2-sign.bin"
            usar_exec_addr = $true
            fallback_raiz  = $true
            observacao     = "Perfil padrão incluído no script."
        }
    )
}

$script:Profiles = Load-Profiles
$script:ActiveProfile = $script:Profiles[0]

# Resolve caminho absoluto e verifica existência dos arquivos FDL do perfil ativo
function Resolve-FdlFiles {
    param([Parameter(Mandatory = $true)]$Profile)

    $relFdl1 = $Profile.fdl1
    $relFdl2 = $Profile.fdl2
    if ($script:Config.UseSignFdl -and $Profile.fdl1_sign -and $Profile.fdl2_sign) {
        $relFdl1 = $Profile.fdl1_sign
        $relFdl2 = $Profile.fdl2_sign
    }

    $fdl1Path = Join-Path $ScriptDir $relFdl1
    $fdl2Path = Join-Path $ScriptDir $relFdl2
    $usedFallback = $false

    if ((-not (Test-Path -LiteralPath $fdl1Path) -or -not (Test-Path -LiteralPath $fdl2Path)) -and $Profile.fallback_raiz) {
        $fb1 = if ($script:Config.UseSignFdl) { Join-Path $ScriptDir "fdl1-sign.bin" } else { Join-Path $ScriptDir "fdl1-dl.bin" }
        $fb2 = if ($script:Config.UseSignFdl) { Join-Path $ScriptDir "fdl2-sign.bin" } else { Join-Path $ScriptDir "fdl2-dl.bin" }
        if ((Test-Path -LiteralPath $fb1) -and (Test-Path -LiteralPath $fb2)) {
            $fdl1Path = $fb1
            $fdl2Path = $fb2
            $usedFallback = $true
        }
    }

    $ok = (Test-Path -LiteralPath $fdl1Path) -and (Test-Path -LiteralPath $fdl2Path)
    return [PSCustomObject]@{
        Ok           = $ok
        Fdl1Path     = $fdl1Path
        Fdl2Path     = $fdl2Path
        UsedFallback = $usedFallback
    }
}

# Formata bytes para leitura humana
function Format-FileSize {
    param([long]$Bytes)
    if ($Bytes -ge 1GB) { return ("{0:N2} GB ({1:N0} bytes)" -f ($Bytes / 1GB), $Bytes) }
    if ($Bytes -ge 1MB) { return ("{0:N2} MB ({1:N0} bytes)" -f ($Bytes / 1MB), $Bytes) }
    if ($Bytes -ge 1KB) { return ("{0:N2} KB ({1:N0} bytes)" -f ($Bytes / 1KB), $Bytes) }
    return ("{0} bytes" -f $Bytes)
}

# Obtém lista de partições a partir dos arquivos partition_*.xml da pasta (se houver)
function Get-KnownPartitions {
    $xmlFiles = Get-ChildItem -LiteralPath $ScriptDir -Filter "partition_*.xml" -File | Sort-Object LastWriteTime -Descending
    $parts = New-Object System.Collections.Generic.List[string]
    if ($xmlFiles.Count -gt 0) {
        try {
            [xml]$xml = Get-Content -LiteralPath $xmlFiles[0].FullName -Encoding UTF8
            foreach ($node in $xml.Partitions.Partition) {
                if ($node.id -and -not $parts.Contains($node.id)) {
                    $parts.Add($node.id)
                }
            }
        } catch {
            # ignora XML inválido
        }
    }
    return $parts.ToArray()
}

# Monta cabeçalho visual
function Show-Header {
    param([string]$Subtitle = "MENU PRINCIPAL")
    Clear-Host
    $fdlInfo = Resolve-FdlFiles -Profile $script:ActiveProfile
    $fdlStatus = if ($fdlInfo.Ok) {
        if ($fdlInfo.UsedFallback) { "OK (FDL raiz UMS9230)" } else { "OK" }
    } else {
        "FDL AUSENTE"
    }
    $fdlColor = if ($fdlInfo.Ok) { "Green" } else { "Red" }

    Write-Host "======================================================================" -ForegroundColor Cyan
    Write-Host "                  REALME SPD DUMP TOOL  (pt-BR)                       " -ForegroundColor White
    Write-Host "                  $Subtitle" -ForegroundColor Cyan
    Write-Host "======================================================================" -ForegroundColor Cyan
    Write-Host ("  Perfil ativo : {0}" -f $script:ActiveProfile.nome) -ForegroundColor Yellow
    Write-Host ("  Plataforma   : {0}  |  FDL: " -f $script:ActiveProfile.soc) -NoNewline -ForegroundColor Gray
    Write-Host $fdlStatus -ForegroundColor $fdlColor
    Write-Host ("  Pastas       : output\ (dumps)  |  input\ (novos arquivos)") -ForegroundColor Gray
    Write-Host ("  Conexão      : wait={0}s | exec_addr={1} | kick={2} | pós={3}" -f `
        $script:Config.WaitSeconds,
        $(if ($script:Config.UseExecAddr -and $script:ActiveProfile.usar_exec_addr) { $script:ActiveProfile.exec_addr } else { "OFF" }),
        $(if ($script:Config.UseKick) { "ON($($script:Config.KickMode))" } else { "OFF" }),
        $script:Config.PostCommand
    ) -ForegroundColor DarkGray
    Write-Host "----------------------------------------------------------------------" -ForegroundColor Cyan
}

function Pause-Screen {
    Write-Host ""
    [void](Read-Host "Pressione ENTER para continuar")
}

function Show-ConnectionReminder {
    Write-Host ""
    Write-Host "[DICA DE CONEXÃO]" -ForegroundColor Cyan
    Write-Host "  1. Feche UnlockTool, Android Multi Tool ou outros programas seriais." -ForegroundColor Gray
    if ($script:Config.UseKick) {
        Write-Host "  2. Modo --kick ativo: conecte o aparelho ligado ou em diagnóstico." -ForegroundColor Gray
    } else {
        Write-Host "  2. Desligue o celular, segure VOL - (ou VOL + em alguns modelos) e conecte o USB." -ForegroundColor Gray
    }
    Write-Host "  3. Dê preferência a porta USB 2.0 traseira e cabo de boa qualidade." -ForegroundColor Gray
    Write-Host ""
}

# Executa o spd_dump.exe com os parâmetros do perfil ativo
function Invoke-SpdDump {
    param(
        [Parameter(Mandatory = $true)][string[]]$RuntimeArgs,
        [string]$ActionLabel = "Operação",
        [switch]$SkipPostCommand
    )

    if (-not (Test-Path -LiteralPath $SpdDumpExe)) {
        Write-Host "[ERRO] Executável não encontrado: $SpdDumpExe" -ForegroundColor Red
        return 1
    }

    $fdlInfo = Resolve-FdlFiles -Profile $script:ActiveProfile
    if (-not $fdlInfo.Ok) {
        Write-Host "[ERRO] Arquivos FDL não encontrados para o perfil '$($script:ActiveProfile.nome)'!" -ForegroundColor Red
        Write-Host "  Esperado FDL1: $($fdlInfo.Fdl1Path)" -ForegroundColor Yellow
        Write-Host "  Esperado FDL2: $($fdlInfo.Fdl2Path)" -ForegroundColor Yellow
        Write-Host "  Coloque os arquivos corretos ou troque o perfil no menu 5." -ForegroundColor Gray
        return 1
    }

    $argsList = New-Object System.Collections.Generic.List[string]
    $argsList.Add("--wait")
    $argsList.Add([string]$script:Config.WaitSeconds)

    if ($script:Config.VerboseLevel -ge 0 -and $script:Config.VerboseLevel -le 2) {
        $argsList.Add("--verbose")
        $argsList.Add([string]$script:Config.VerboseLevel)
    }

    if ($script:Config.UseKick) {
        if ($script:Config.KickMode -eq 1 -or $script:Config.KickMode -eq 2) {
            $argsList.Add("--kickto")
            $argsList.Add([string]$script:Config.KickMode)
        } else {
            $argsList.Add("--kick")
        }
    }

    if ($script:Config.UseExecAddr -and $script:ActiveProfile.usar_exec_addr -and $script:ActiveProfile.exec_addr) {
        $argsList.Add("exec_addr")
        $argsList.Add([string]$script:ActiveProfile.exec_addr)
    }

    $argsList.Add("fdl")
    $argsList.Add($fdlInfo.Fdl1Path)
    $argsList.Add([string]$script:ActiveProfile.fdl1_addr)

    $argsList.Add("fdl")
    $argsList.Add($fdlInfo.Fdl2Path)
    $argsList.Add([string]$script:ActiveProfile.fdl2_addr)

    $argsList.Add("exec")

    if ($script:Config.BlockSize -gt 0 -and $script:Config.BlockSize -le 65535) {
        $argsList.Add("blk_size")
        $argsList.Add([string]$script:Config.BlockSize)
    }

    foreach ($a in $RuntimeArgs) {
        $argsList.Add([string]$a)
    }

    if (-not $SkipPostCommand -and $script:Config.PostCommand -ne "none") {
        $argsList.Add($script:Config.PostCommand)
    }

    Write-Host ""
    Write-Host ">>> Executando: $ActionLabel" -ForegroundColor Green
    $previewCmd = "spd_dump.exe " + (($argsList | ForEach-Object {
        if ($_ -match '\s') { "`"$_`"" } else { $_ }
    }) -join " ")
    Write-Host ">>> Comando   : $previewCmd" -ForegroundColor DarkGray
    Show-ConnectionReminder

    $logFile = $null
    if ($script:Config.SaveLogs) {
        $stamp = Get-Date -Format "yyyyMMdd_HHmmss"
        $logFile = Join-Path $LogDir ("sessao_{0}.log" -f $stamp)
        "[$stamp] $ActionLabel`r`n$previewCmd`r`n" | Out-File -FilePath $logFile -Encoding UTF8
    }

    Push-Location -LiteralPath $ScriptDir
    try {
        if ($logFile) {
            & $SpdDumpExe @argsList 2>&1 | Tee-Object -FilePath $logFile -Append
        } else {
            & $SpdDumpExe @argsList
        }
        $code = $LASTEXITCODE
    } catch {
        Write-Host "[ERRO] Falha ao executar spd_dump.exe: $($_.Exception.Message)" -ForegroundColor Red
        $code = 1
    } finally {
        Pop-Location
    }

    Write-Host ""
    if ($code -eq 0) {
        Write-Host "[OK] Comando finalizado com código 0." -ForegroundColor Green
    } else {
        Write-Host "[AVISO] Comando finalizado com código $code." -ForegroundColor Yellow
    }
    if ($logFile) {
        Write-Host "[LOG] Salvo em: $logFile" -ForegroundColor DarkGray
    }
    return $code
}

# ==============================================================================
# OPÇÃO 1: LISTAR PARTIÇÕES
# ==============================================================================
function Menu-ListPartitions {
    while ($true) {
        Show-Header "1 - LISTAR PARTIÇÕES"
        Write-Host "  [1] Listar partições na tela (comando: p)" -ForegroundColor White
        Write-Host "  [2] Listar partições e salvar partition_list.xml em output\" -ForegroundColor White
        Write-Host "  [3] Ver tabela local conhecida (partition_*.xml da pasta)" -ForegroundColor White
        Write-Host "  [0] Voltar ao menu principal" -ForegroundColor Gray
        Write-Host ""
        $op = Read-Host "Escolha uma opção"

        switch ($op) {
            "1" {
                [void](Invoke-SpdDump -RuntimeArgs @("p") -ActionLabel "Listar partições")
                Pause-Screen
            }
            "2" {
                $stamp = Get-Date -Format "yyyyMMdd_HHmmss"
                $xmlOut = Join-Path $OutputDir ("partition_list_{0}.xml" -f $stamp)
                [void](Invoke-SpdDump -RuntimeArgs @("p", "partition_list", $xmlOut) -ActionLabel "Listar partições e salvar XML")
                if (Test-Path -LiteralPath $xmlOut) {
                    Write-Host "[OK] XML salvo em: $xmlOut" -ForegroundColor Green
                }
                Pause-Screen
            }
            "3" {
                $parts = Get-KnownPartitions
                Write-Host ""
                if ($parts.Count -eq 0) {
                    Write-Host "Nenhum arquivo partition_*.xml encontrado na pasta." -ForegroundColor Yellow
                } else {
                    Write-Host ("Total de partições conhecidas no XML local: {0}" -f $parts.Count) -ForegroundColor Cyan
                    $i = 1
                    $line = ""
                    foreach ($p in $parts) {
                        $line += ("{0,-22}" -f $p)
                        if ($i % 3 -eq 0) {
                            Write-Host "  $line"
                            $line = ""
                        }
                        $i++
                    }
                    if ($line) { Write-Host "  $line" }
                }
                Pause-Screen
            }
            "0" { return }
            default {
                Write-Host "Opção inválida." -ForegroundColor Yellow
                Start-Sleep -Milliseconds 800
            }
        }
    }
}

# ==============================================================================
# OPÇÃO 2: DUMP DE ARQUIVOS (PASTA output\)
# ==============================================================================
function Menu-Dump {
    while ($true) {
        Show-Header "2 - DUMP DE ARQUIVOS  (SALVA EM: output\)"
        Write-Host "  [1] Dump de uma partição específica" -ForegroundColor White
        Write-Host "  [2] Dump completo (r all - exclui blackbox, cache e userdata)" -ForegroundColor White
        Write-Host "  [3] Dump leve (r all_lite - exclui slot inativo, blackbox, cache, userdata)" -ForegroundColor White
        Write-Host "  [4] Dump de segurança (miscdata, misc, prodnv, persist, boot, vbmeta)" -ForegroundColor White
        Write-Host "  [5] Dump por offset e tamanho (read_part avançado)" -ForegroundColor White
        Write-Host "  [6] Abrir pasta output\ no Explorer" -ForegroundColor Cyan
        Write-Host "  [0] Voltar ao menu principal" -ForegroundColor Gray
        Write-Host ""
        $op = Read-Host "Escolha uma opção"

        switch ($op) {
            "1" {
                $parts = Get-KnownPartitions
                if ($parts.Count -gt 0) {
                    Write-Host ""
                    Write-Host "Exemplos comuns: miscdata, misc, prodnv, persist, boot_a, vbmeta_a, super, logo" -ForegroundColor DarkGray
                }
                $partName = (Read-Host "Digite o nome da partição (ou ENTER para cancelar)").Trim()
                if (-not $partName) { continue }

                $subStamp = Get-Date -Format "yyyyMMdd_HHmmss"
                $targetDir = Join-Path $OutputDir ("{0}_{1}" -f $partName, $subStamp)
                New-Item -ItemType Directory -Path $targetDir -Force | Out-Null

                [void](Invoke-SpdDump -RuntimeArgs @("path", $targetDir, "r", $partName) -ActionLabel "Dump da partição '$partName'")
                Write-Host "Pasta de destino: $targetDir" -ForegroundColor Cyan
                Pause-Screen
            }
            "2" {
                $subStamp = Get-Date -Format "yyyyMMdd_HHmmss"
                $targetDir = Join-Path $OutputDir ("full_dump_{0}" -f $subStamp)
                New-Item -ItemType Directory -Path $targetDir -Force | Out-Null
                Write-Host ""
                Write-Host "[ATENÇÃO] O dump completo pode ocupar vários GB e levar vários minutos." -ForegroundColor Yellow
                $confirm = Read-Host "Deseja continuar? (S/N)"
                if ($confirm -notmatch '^[sS]$') { continue }

                [void](Invoke-SpdDump -RuntimeArgs @("path", $targetDir, "r", "all") -ActionLabel "Dump completo (r all)")
                Write-Host "Pasta de destino: $targetDir" -ForegroundColor Cyan
                Pause-Screen
            }
            "3" {
                $subStamp = Get-Date -Format "yyyyMMdd_HHmmss"
                $targetDir = Join-Path $OutputDir ("lite_dump_{0}" -f $subStamp)
                New-Item -ItemType Directory -Path $targetDir -Force | Out-Null

                [void](Invoke-SpdDump -RuntimeArgs @("path", $targetDir, "r", "all_lite") -ActionLabel "Dump leve (r all_lite)")
                Write-Host "Pasta de destino: $targetDir" -ForegroundColor Cyan
                Pause-Screen
            }
            "4" {
                $subStamp = Get-Date -Format "yyyyMMdd_HHmmss"
                $targetDir = Join-Path $OutputDir ("backup_seguranca_{0}" -f $subStamp)
                New-Item -ItemType Directory -Path $targetDir -Force | Out-Null

                $cmdArgs = @(
                    "path", $targetDir,
                    "r", "miscdata",
                    "r", "misc",
                    "r", "prodnv",
                    "r", "persist",
                    "r", "boot_a",
                    "r", "boot_b",
                    "r", "vbmeta_a",
                    "r", "vbmeta_b"
                )
                [void](Invoke-SpdDump -RuntimeArgs $cmdArgs -ActionLabel "Dump rápido de segurança")
                Write-Host "Pasta de destino: $targetDir" -ForegroundColor Cyan
                Pause-Screen
            }
            "5" {
                $partName = (Read-Host "Nome da partição").Trim()
                $offset   = (Read-Host "Offset (ex: 0 ou 8192)").Trim()
                $size     = (Read-Host "Tamanho em bytes (ex: 64 ou 1048576)").Trim()
                if (-not $partName -or -not $offset -or -not $size) {
                    Write-Host "Parâmetros obrigatórios não preenchidos." -ForegroundColor Yellow
                    Pause-Screen
                    continue
                }
                $stamp = Get-Date -Format "yyyyMMdd_HHmmss"
                $fileName = "{0}_{1}_{2}_{3}.bin" -f $partName, $offset, $size, $stamp
                $outFile = Join-Path $OutputDir $fileName
                [void](Invoke-SpdDump -RuntimeArgs @("read_part", $partName, $offset, $size, $outFile) -ActionLabel "read_part $partName ($offset, $size)")
                Pause-Screen
            }
            "6" {
                Start-Process explorer.exe -ArgumentList $OutputDir
            }
            "0" { return }
            default {
                Write-Host "Opção inválida." -ForegroundColor Yellow
                Start-Sleep -Milliseconds 800
            }
        }
    }
}

# ==============================================================================
# OPÇÃO 3: GRAVAÇÃO DE ARQUIVOS (PASTA input\)
# ==============================================================================
function Get-InputFiles {
    return @(Get-ChildItem -LiteralPath $InputDir -File | Where-Object { $_.Name -ne ".gitkeep" } | Sort-Object Name)
}

function Menu-Write {
    while ($true) {
        Show-Header "3 - GRAVAÇÃO DE ARQUIVOS  (ORIGEM: input\)"
        $files = Get-InputFiles
        Write-Host ("  Arquivos detectados em input\: {0}" -f $files.Count) -ForegroundColor Cyan
        Write-Host ""
        Write-Host "  [1] Listar arquivos disponíveis em input\" -ForegroundColor White
        Write-Host "  [2] Gravar uma partição usando um arquivo de input\" -ForegroundColor White
        Write-Host "  [3] Gravação em lote (todos .bin/.img de input\ pelo nome do arquivo)" -ForegroundColor White
        Write-Host "  [4] Gravar input\miscdata.bin + apagar userdata (verificação de 1 MB)" -ForegroundColor White
        Write-Host "  [5] Abrir pasta input\ no Explorer" -ForegroundColor Cyan
        Write-Host "  [0] Voltar ao menu principal" -ForegroundColor Gray
        Write-Host ""
        $op = Read-Host "Escolha uma opção"

        switch ($op) {
            "1" {
                Write-Host ""
                if ($files.Count -eq 0) {
                    Write-Host "Pasta input\ está vazia. Coloque seus arquivos .bin ou .img nela." -ForegroundColor Yellow
                } else {
                    $idx = 1
                    foreach ($f in $files) {
                        Write-Host ("  [{0}] {1,-30}  {2}" -f $idx, $f.Name, (Format-FileSize $f.Length)) -ForegroundColor White
                        $idx++
                    }
                }
                Pause-Screen
            }
            "2" {
                if ($files.Count -eq 0) {
                    Write-Host ""
                    Write-Host "Nenhum arquivo encontrado em input\. Coloque o arquivo desejado na pasta primeiro." -ForegroundColor Yellow
                    Pause-Screen
                    continue
                }
                Write-Host ""
                for ($i = 0; $i -lt $files.Count; $i++) {
                    Write-Host ("  [{0}] {1,-30}  {2}" -f ($i + 1), $files[$i].Name, (Format-FileSize $files[$i].Length)) -ForegroundColor White
                }
                Write-Host ""
                $sel = Read-Host "Número do arquivo (ou ENTER para cancelar)"
                if (-not $sel) { continue }
                $num = 0
                if (-not [int]::TryParse($sel, [ref]$num) -or $num -lt 1 -or $num -gt $files.Count) {
                    Write-Host "Seleção inválida." -ForegroundColor Yellow
                    Pause-Screen
                    continue
                }
                $chosen = $files[$num - 1]
                $defaultPart = [System.IO.Path]::GetFileNameWithoutExtension($chosen.Name)
                $partName = (Read-Host "Nome da partição de destino [Enter = $defaultPart]").Trim()
                if (-not $partName) { $partName = $defaultPart }

                Write-Host ""
                Write-Host "==================== CONFIRMAÇÃO DE GRAVAÇÃO ====================" -ForegroundColor Yellow
                Write-Host "  Arquivo  : $($chosen.FullName)" -ForegroundColor White
                Write-Host "  Tamanho  : $(Format-FileSize $chosen.Length)" -ForegroundColor White
                Write-Host "  Partição : $partName" -ForegroundColor Red
                Write-Host "  AVISO    : Gravar arquivo incompatível pode causar brick!" -ForegroundColor Yellow
                Write-Host "=================================================================" -ForegroundColor Yellow
                $confirm = Read-Host "Digite SIM para confirmar a gravação"
                if ($confirm -cne "SIM") {
                    Write-Host "Operação cancelada." -ForegroundColor Gray
                    Pause-Screen
                    continue
                }

                [void](Invoke-SpdDump -RuntimeArgs @("w", $partName, $chosen.FullName) -ActionLabel "Gravar '$($chosen.Name)' -> '$partName'")
                Pause-Screen
            }
            "3" {
                $flashFiles = @($files | Where-Object { $_.Extension -match '^\.(bin|img)$' })
                if ($flashFiles.Count -eq 0) {
                    Write-Host ""
                    Write-Host "Nenhum arquivo .bin ou .img encontrado em input\." -ForegroundColor Yellow
                    Pause-Screen
                    continue
                }
                Write-Host ""
                Write-Host "Os seguintes arquivos serão gravados (nome do arquivo = nome da partição):" -ForegroundColor Yellow
                $batchArgs = New-Object System.Collections.Generic.List[string]
                foreach ($f in $flashFiles) {
                    $pName = [System.IO.Path]::GetFileNameWithoutExtension($f.Name)
                    Write-Host ("  - {0}  ->  partição '{1}'  ({2})" -f $f.Name, $pName, (Format-FileSize $f.Length)) -ForegroundColor White
                    $batchArgs.Add("w")
                    $batchArgs.Add($pName)
                    $batchArgs.Add($f.FullName)
                }
                Write-Host ""
                $confirm = Read-Host "Digite GRAVAR para confirmar a gravação em lote"
                if ($confirm -cne "GRAVAR") {
                    Write-Host "Operação cancelada." -ForegroundColor Gray
                    Pause-Screen
                    continue
                }
                [void](Invoke-SpdDump -RuntimeArgs $batchArgs.ToArray() -ActionLabel "Gravação em lote ($($flashFiles.Count) arquivos)")
                Pause-Screen
            }
            "4" {
                $miscFile = Join-Path $InputDir "miscdata.bin"
                if (-not (Test-Path -LiteralPath $miscFile)) {
                    Write-Host ""
                    Write-Host "[ERRO] Arquivo não encontrado: $miscFile" -ForegroundColor Red
                    Write-Host "Coloque o novo miscdata.bin dentro da pasta input\ e tente novamente." -ForegroundColor Yellow
                    Pause-Screen
                    continue
                }
                $size = (Get-Item -LiteralPath $miscFile).Length
                Write-Host ""
                Write-Host "=================================================================" -ForegroundColor Red
                Write-Host "  AVISO: VAI GRAVAR miscdata E APAGAR userdata!" -ForegroundColor Yellow
                Write-Host "  Arquivo : $miscFile" -ForegroundColor White
                Write-Host "  Tamanho : $size bytes (esperado: 1048576 bytes / 1 MB)" -ForegroundColor White
                Write-Host "=================================================================" -ForegroundColor Red
                if ($size -ne 1048576) {
                    Write-Host "[ATENÇÃO] O arquivo NÃO possui exatamente 1048576 bytes!" -ForegroundColor Red
                    Write-Host "Verifique antes de continuar para evitar corromper a partição." -ForegroundColor Yellow
                }
                $confirm = Read-Host "Digite SIM para confirmar"
                if ($confirm -cne "SIM") {
                    Write-Host "Operação cancelada." -ForegroundColor Gray
                    Pause-Screen
                    continue
                }
                [void](Invoke-SpdDump -RuntimeArgs @("w", "miscdata", $miscFile, "e", "userdata") -ActionLabel "Gravar miscdata + erase userdata")
                Pause-Screen
            }
            "5" {
                Start-Process explorer.exe -ArgumentList $InputDir
            }
            "0" { return }
            default {
                Write-Host "Opção inválida." -ForegroundColor Yellow
                Start-Sleep -Milliseconds 800
            }
        }
    }
}

# ==============================================================================
# OPÇÃO 4: ERASE USERDATA
# ==============================================================================
function Menu-Erase {
    while ($true) {
        Show-Header "4 - ERASE USERDATA  (LIMPEZA DE DADOS)"
        Write-Host "  [1] Apagar apenas userdata (factory reset / formatar dados)" -ForegroundColor White
        Write-Host "  [2] Wipe completo de dados (apaga userdata + cache + metadata)" -ForegroundColor White
        Write-Host "  [3] Apagar outra partição específica (avançado)" -ForegroundColor Yellow
        Write-Host "  [0] Voltar ao menu principal" -ForegroundColor Gray
        Write-Host ""
        $op = Read-Host "Escolha uma opção"

        switch ($op) {
            "1" {
                Write-Host ""
                Write-Host "[PERIGO] Todos os dados do usuário no aparelho serão apagados!" -ForegroundColor Red
                $confirm = Read-Host "Digite APAGAR para confirmar erase userdata"
                if ($confirm -cne "APAGAR") {
                    Write-Host "Operação cancelada." -ForegroundColor Gray
                    Pause-Screen
                    continue
                }
                [void](Invoke-SpdDump -RuntimeArgs @("e", "userdata") -ActionLabel "Erase userdata")
                Pause-Screen
            }
            "2" {
                Write-Host ""
                Write-Host "[PERIGO] Serão apagadas as partições: userdata, cache e metadata!" -ForegroundColor Red
                $confirm = Read-Host "Digite APAGAR para confirmar o wipe completo"
                if ($confirm -cne "APAGAR") {
                    Write-Host "Operação cancelada." -ForegroundColor Gray
                    Pause-Screen
                    continue
                }
                [void](Invoke-SpdDump -RuntimeArgs @("e", "userdata", "e", "cache", "e", "metadata") -ActionLabel "Wipe (userdata + cache + metadata)")
                Pause-Screen
            }
            "3" {
                Write-Host ""
                $partName = (Read-Host "Digite o nome da partição a apagar (ou ENTER para cancelar)").Trim()
                if (-not $partName) { continue }
                Write-Host "[PERIGO EXTREMO] Apagar a partição '$partName' pode impedir o sistema de iniciar!" -ForegroundColor Red
                $confirm = Read-Host "Digite APAGAR para confirmar"
                if ($confirm -cne "APAGAR") {
                    Write-Host "Operação cancelada." -ForegroundColor Gray
                    Pause-Screen
                    continue
                }
                [void](Invoke-SpdDump -RuntimeArgs @("e", $partName) -ActionLabel "Erase partição '$partName'")
                Pause-Screen
            }
            "0" { return }
            default {
                Write-Host "Opção inválida." -ForegroundColor Yellow
                Start-Sleep -Milliseconds 800
            }
        }
    }
}

# ==============================================================================
# OPÇÃO 5: SELECIONAR MODELO / PERFIL REALME
# ==============================================================================
function Menu-Profiles {
    while ($true) {
        Show-Header "5 - SELECIONAR MODELO / PERFIL REALME"
        for ($i = 0; $i -lt $script:Profiles.Count; $i++) {
            $p = $script:Profiles[$i]
            $info = Resolve-FdlFiles -Profile $p
            $tag = if ($info.Ok) {
                if ($info.UsedFallback) { "[FDL raiz]" } else { "[FDL OK]" }
            } else {
                "[sem FDL]"
            }
            $marker = if ($p.id -eq $script:ActiveProfile.id) { "-> " } else { "   " }
            $color = if ($p.id -eq $script:ActiveProfile.id) { "Green" } else { "White" }
            Write-Host ("{0}[{1}] {2}  {3}" -f $marker, ($i + 1), $p.nome, $tag) -ForegroundColor $color
            Write-Host ("       SoC: {0} | Modelos: {1}" -f $p.soc, $p.modelos) -ForegroundColor DarkGray
        }
        Write-Host ""
        Write-Host "  [C] Editar endereços/caminhos do perfil personalizado agora" -ForegroundColor Cyan
        Write-Host "  [0] Voltar ao menu principal" -ForegroundColor Gray
        Write-Host ""
        $sel = (Read-Host "Escolha o número do perfil").Trim()

        if ($sel -eq "0") { return }
        if ($sel -match '^[cC]$') {
            $fdl1 = (Read-Host "Caminho relativo do FDL1 [ex: fdl/custom/fdl1-dl.bin]").Trim()
            $a1   = (Read-Host "Endereço FDL1 hex [ex: 0x65000800]").Trim()
            $fdl2 = (Read-Host "Caminho relativo do FDL2 [ex: fdl/custom/fdl2-dl.bin]").Trim()
            $a2   = (Read-Host "Endereço FDL2 hex [ex: 0x9efffe00]").Trim()
            $ex   = (Read-Host "exec_addr hex (ENTER para não usar)").Trim()

            $customProfile = [PSCustomObject]@{
                id             = "custom"
                nome           = "Perfil Personalizado (Sessão)"
                soc            = "Customizado"
                modelos        = "Definido manualmente"
                exec_addr      = $ex
                fdl1           = $(if ($fdl1) { $fdl1 } else { "fdl/custom/fdl1-dl.bin" })
                fdl1_addr      = $(if ($a1) { $a1 } else { "0x65000800" })
                fdl2           = $(if ($fdl2) { $fdl2 } else { "fdl/custom/fdl2-dl.bin" })
                fdl2_addr      = $(if ($a2) { $a2 } else { "0x9efffe00" })
                fdl1_sign      = ""
                fdl2_sign      = ""
                usar_exec_addr = [bool]$ex
                fallback_raiz  = $false
                observacao     = "Perfil configurado manualmente."
            }
            $script:ActiveProfile = $customProfile
            Write-Host "[OK] Perfil personalizado ativado." -ForegroundColor Green
            Pause-Screen
            continue
        }

        $idx = 0
        if ([int]::TryParse($sel, [ref]$idx) -and $idx -ge 1 -and $idx -le $script:Profiles.Count) {
            $script:ActiveProfile = $script:Profiles[$idx - 1]
            Write-Host ""
            Write-Host "[OK] Perfil selecionado: $($script:ActiveProfile.nome)" -ForegroundColor Green
            if ($script:ActiveProfile.observacao) {
                Write-Host "     $($script:ActiveProfile.observacao)" -ForegroundColor Gray
            }
            Pause-Screen
            return
        } else {
            Write-Host "Opção inválida." -ForegroundColor Yellow
            Start-Sleep -Milliseconds 800
        }
    }
}

# ==============================================================================
# OPÇÃO 6: CONFIGURAÇÕES DE CONEXÃO
# ==============================================================================
function Menu-Settings {
    while ($true) {
        Show-Header "6 - CONFIGURAÇÕES DE CONEXÃO"
        Write-Host ("  [1] Tempo de espera (--wait)      : {0} segundos" -f $script:Config.WaitSeconds) -ForegroundColor White
        Write-Host ("  [2] Nível de log (--verbose)      : {0}" -f $script:Config.VerboseLevel) -ForegroundColor White
        Write-Host ("  [3] Bypass exec_addr              : {0}" -f $(if ($script:Config.UseExecAddr) { "ATIVADO" } else { "DESATIVADO" })) -ForegroundColor White
        Write-Host ("  [4] Usar FDL assinado (*-sign)    : {0}" -f $(if ($script:Config.UseSignFdl) { "SIM" } else { "NÃO" })) -ForegroundColor White
        Write-Host ("  [5] Modo --kick / --kickto        : {0}" -f $(if ($script:Config.UseKick) { "ATIVADO (modo $($script:Config.KickMode))" } else { "DESATIVADO" })) -ForegroundColor White
        Write-Host ("  [6] Tamanho de bloco (blk_size)   : {0}" -f $(if ($script:Config.BlockSize -gt 0) { "$($script:Config.BlockSize) bytes" } else { "Padrão" })) -ForegroundColor White
        Write-Host ("  [7] Comando final após operação   : {0}" -f $script:Config.PostCommand) -ForegroundColor White
        Write-Host ("  [8] Salvar log de cada sessão     : {0}" -f $(if ($script:Config.SaveLogs) { "SIM" } else { "NÃO" })) -ForegroundColor White
        Write-Host "  [0] Voltar ao menu principal" -ForegroundColor Gray
        Write-Host ""
        $op = Read-Host "Escolha uma opção para alterar"

        switch ($op) {
            "1" {
                $val = Read-Host "Segundos de espera (ex: 180, 300)"
                $n = 0
                if ([int]::TryParse($val, [ref]$n) -and $n -ge 10 -and $n -le 3600) {
                    $script:Config.WaitSeconds = $n
                }
            }
            "2" {
                $val = Read-Host "Nível verbose (0, 1 ou 2)"
                if ($val -in @("0","1","2")) { $script:Config.VerboseLevel = [int]$val }
            }
            "3" { $script:Config.UseExecAddr = -not $script:Config.UseExecAddr }
            "4" { $script:Config.UseSignFdl  = -not $script:Config.UseSignFdl }
            "5" {
                $script:Config.UseKick = -not $script:Config.UseKick
                if ($script:Config.UseKick) {
                    $m = Read-Host "Modo kickto (1=cali_diag, 2=dl_diag, 0=padrão --kick) [Enter=2]"
                    if ($m -in @("0","1","2")) { $script:Config.KickMode = [int]$m } else { $script:Config.KickMode = 2 }
                }
            }
            "6" {
                $val = Read-Host "blk_size em bytes (0 = padrão, máx 65535)"
                $n = 0
                if ([int]::TryParse($val, [ref]$n) -and $n -ge 0 -and $n -le 65535) {
                    $script:Config.BlockSize = $n
                }
            }
            "7" {
                Write-Host "Opções: reset | poweroff | reboot-recovery | reboot-fastboot | none" -ForegroundColor DarkGray
                $val = (Read-Host "Comando final").Trim().ToLower()
                if ($val -in @("reset","poweroff","reboot-recovery","reboot-fastboot","none")) {
                    $script:Config.PostCommand = $val
                }
            }
            "8" { $script:Config.SaveLogs = -not $script:Config.SaveLogs }
            "0" { return }
            default {
                Write-Host "Opção inválida." -ForegroundColor Yellow
                Start-Sleep -Milliseconds 700
            }
        }
    }
}

# ==============================================================================
# OPÇÃO 7: AJUDA E COMPATIBILIDADE
# ==============================================================================
function Show-Help {
    Show-Header "7 - AJUDA E COMPATIBILIDADE REALME"
    Write-Host "  1. Este script funciona com aparelhos Realme baseados em Unisoc/Spreadtrum" -ForegroundColor White
    Write-Host "     (ex: Note 50, Note 60, C11 2021, C21Y, C25Y, C30, C31, C33, C35," -ForegroundColor Gray
    Write-Host "      C51, C53, C61, C63, C71, Narzo 50i/50A Prime/N53/N61/N63)." -ForegroundColor Gray
    Write-Host "     Modelos Realme Qualcomm/MediaTek NÃO usam spd_dump." -ForegroundColor Yellow
    Write-Host ""
    Write-Host "  2. Como entrar em modo download (BROM):" -ForegroundColor White
    Write-Host "     - Desligue totalmente o celular." -ForegroundColor Gray
    Write-Host "     - Segure VOL - (ou VOL + em algumas revisões)." -ForegroundColor Gray
    Write-Host "     - Conecte o cabo USB (de preferência porta USB 2.0 traseira)." -ForegroundColor Gray
    Write-Host ""
    Write-Host "  3. Drivers necessários no Windows:" -ForegroundColor White
    Write-Host "     - Driver SPRD/Unisoc U2S Diag (SCI USB2Serial)." -ForegroundColor Gray
    Write-Host "     - Feche UnlockTool, AMT ou qualquer outro programa usando a porta COM." -ForegroundColor Gray
    Write-Host ""
    Write-Host "  4. Pastas de trabalho:" -ForegroundColor White
    Write-Host "     - output\ : onde ficam salvos todos os dumps e listas de partições." -ForegroundColor Gray
    Write-Host "     - input\  : onde você coloca arquivos novos (.bin/.img) para gravação." -ForegroundColor Gray
    Write-Host "     - fdl\    : onde você adiciona FDLs específicos de outros modelos." -ForegroundColor Gray
    Pause-Screen
}

# ==============================================================================
# LOOP PRINCIPAL
# ==============================================================================
while ($true) {
    Show-Header "MENU PRINCIPAL"
    Write-Host "  [1] Listar partições" -ForegroundColor White
    Write-Host "  [2] Dump de arquivos        (salva em output\)" -ForegroundColor White
    Write-Host "  [3] Gravação de arquivos    (lê de input\)" -ForegroundColor White
    Write-Host "  [4] Erase userdata          (limpeza de dados)" -ForegroundColor Red
    Write-Host "  --------------------------------------------------------------------" -ForegroundColor DarkGray
    Write-Host "  [5] Selecionar modelo / perfil Realme" -ForegroundColor Cyan
    Write-Host "  [6] Configurações de conexão" -ForegroundColor Cyan
    Write-Host "  [7] Ajuda e dicas de conexão" -ForegroundColor Cyan
    Write-Host "  [0] Sair" -ForegroundColor Gray
    Write-Host ""
    $choice = (Read-Host "Escolha uma opção").Trim()

    switch ($choice) {
        "1" { Menu-ListPartitions }
        "2" { Menu-Dump }
        "3" { Menu-Write }
        "4" { Menu-Erase }
        "5" { Menu-Profiles }
        "6" { Menu-Settings }
        "7" { Show-Help }
        "0" {
            Write-Host ""
            Write-Host "Até logo!" -ForegroundColor Cyan
            exit 0
        }
        default {
            Write-Host "Opção inválida." -ForegroundColor Yellow
            Start-Sleep -Milliseconds 800
        }
    }
}
