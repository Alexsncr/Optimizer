#Requires -RunAsAdministrator

$ErrorActionPreference = "Continue"

$RootBase = "C:\Users\alsac\Downloads\Optimizer\Optimizer\Optimizer"
$AlexBase = Join-Path $RootBase "Optimizacion by TheAlexGames"

$RegMasFps      = Join-Path $AlexBase "11. regedits\2. 28 mas fps.reg"
$DohTemplateUrl = "https://cloudflare-dns.com/dns-query"

$ColorOriginalFg = $Host.UI.RawUI.ForegroundColor
$ColorOriginalBg = $Host.UI.RawUI.BackgroundColor

function Restaurar-ColoresConsola {
    try {
        [Console]::ResetColor()
        $Host.UI.RawUI.ForegroundColor = $ColorOriginalFg
        $Host.UI.RawUI.BackgroundColor = $ColorOriginalBg
    } catch {}
}

function Write-Seccion {
    param([string]$Texto)
    Restaurar-ColoresConsola
    Write-Host "`n=== $Texto ===" -ForegroundColor Cyan
}

function Aplicar-Reg {
    param([string]$Ruta)
    $nombreArchivo = [System.IO.Path]::GetFileName($Ruta)
    if (-not (Test-Path -LiteralPath $Ruta)) {
        Write-Host "[NO ENCONTRADO] $nombreArchivo" -ForegroundColor Yellow
        return
    }
    Write-Host "[REG] $nombreArchivo" -ForegroundColor Green

    $tmpOut = [System.IO.Path]::GetTempFileName()
    $tmpErr = [System.IO.Path]::GetTempFileName()
    try {
        $proc = Start-Process -FilePath "reg.exe" -ArgumentList "import `"$Ruta`"" -Wait -NoNewWindow -PassThru -RedirectStandardOutput $tmpOut -RedirectStandardError $tmpErr
        if ($proc.ExitCode -ne 0) {
            $errMsg = (Get-Content -LiteralPath $tmpErr -ErrorAction SilentlyContinue) -join " "
            Write-Host "[ERROR REG] $nombreArchivo (código $($proc.ExitCode)) $errMsg" -ForegroundColor Red
        }
    } finally {
        Remove-Item -LiteralPath $tmpOut, $tmpErr -Force -ErrorAction SilentlyContinue
        Restaurar-ColoresConsola
    }
}

function Ejecutar-ScriptSinPausa {
    param([string]$Ruta)
    $nombreArchivo = [System.IO.Path]::GetFileName($Ruta)
    if (-not (Test-Path -LiteralPath $Ruta)) {
        Write-Host "[NO ENCONTRADO] $nombreArchivo" -ForegroundColor Yellow
        return
    }
    Write-Host "[SCRIPT] $nombreArchivo" -ForegroundColor Green
    $dir = Split-Path -LiteralPath $Ruta
    $tempBat = Join-Path $dir ("_auto_" + [System.IO.Path]::GetFileNameWithoutExtension($Ruta) + ".bat")

    try {
        $lineas = Get-Content -LiteralPath $Ruta -ErrorAction Stop
        $filtradas = foreach ($l in $lineas) {
            if ($l -match 'ms-settings:') { continue }
            if ($l -match '^\s*@?(cls|color|pause|choice|timeout|set\s+/p|msg)\b') { continue }

            $limpia = $l -replace '(?i)(^|&+\s*)@?pause(\s*>[^&]*)?', ''
            $limpia = $limpia -replace '(?i)(^|&+\s*)@?cls\b', ''
            $limpia = $limpia -replace '(?i)(^|&+\s*)@?color\s+[0-9a-f]{1,2}\b', ''
            $limpia = $limpia -replace '(?i)(^|&+\s*)@?timeout(\s+/[a-z]+\s+\d+|\s+\d+|\s+/nobreak)*(\s*>[^&]*)?', ''
            $limpia = $limpia -replace '(?i)(^|&+\s*)@?choice\b[^&]*', ''
            $limpia = $limpia -replace '(?i)(^|&+\s*)@?set\s+/p\b[^&]*', ''

            if ($limpia.Trim() -ne "") {
                $limpia
            }
        }

        [System.IO.File]::WriteAllLines($tempBat, [string[]]$filtradas, [System.Text.Encoding]::Default)

        $psi = New-Object System.Diagnostics.ProcessStartInfo
        $psi.FileName = "cmd.exe"
        $psi.Arguments = "/d /c `"`"$tempBat`" < NUL > NUL 2>&1`""
        $psi.WorkingDirectory = $dir
        $psi.UseShellExecute = $false
        $psi.CreateNoWindow = $true

        $proc = [System.Diagnostics.Process]::Start($psi)
        $proc.WaitForExit()
        if ($proc.ExitCode -ne 0 -and $proc.ExitCode -ne 1060) {
            Write-Host "[AVISO SCRIPT] $nombreArchivo terminó con código $($proc.ExitCode)" -ForegroundColor Yellow
        }
    } finally {
        Restaurar-ColoresConsola
        if (Test-Path -LiteralPath $tempBat) {
            Remove-Item -LiteralPath $tempBat -Force -ErrorAction SilentlyContinue
        }
    }
}

function Configurar-DnsCloudflareTodasRedes {
    param(
        [string]$DnsPrimario = "1.1.1.1",
        [string]$DnsSecundario = "1.0.0.1",
        [string]$TemplateUrl = "https://cloudflare-dns.com/dns-query"
    )

    if (Get-Command -Name "Add-DnsClientDohServerAddress" -ErrorAction SilentlyContinue) {
        foreach ($ip in @($DnsPrimario, $DnsSecundario)) {
            try {
                Remove-DnsClientDohServerAddress -ServerAddress $ip -ErrorAction SilentlyContinue
                Add-DnsClientDohServerAddress -ServerAddress $ip -DohTemplate $TemplateUrl -AllowFallbackToUdp $true -AutoUpgrade $true -ErrorAction Stop
                Write-Host "[DOH] Plantilla configurada para $ip -> $TemplateUrl" -ForegroundColor Green
            } catch {
                Write-Host "[AVISO DOH] No se pudo registrar DoH para $ip ($($_.Exception.Message))" -ForegroundColor Yellow
            }
        }
    }

    $adaptadores = Get-NetAdapter -ErrorAction SilentlyContinue
    if (-not $adaptadores) { return }

    foreach ($nic in $adaptadores) {
        try {
            Set-DnsClientServerAddress -InterfaceIndex $nic.ifIndex -ServerAddresses @($DnsPrimario, $DnsSecundario) -ErrorAction Stop
            Write-Host "[DNS] $($nic.Name) -> $DnsPrimario, $DnsSecundario" -ForegroundColor Green
        } catch {
            Write-Host "[AVISO DNS] No se pudo cambiar DNS en $($nic.Name): $($_.Exception.Message)" -ForegroundColor Yellow
        }
    }

    Clear-DnsClientCache -ErrorAction SilentlyContinue
}

if (-not (Test-Path -LiteralPath $RootBase)) {
    Write-Error "No existe la carpeta base de Optimizer. Revisa dónde descomprimiste el paquete."
    Read-Host "Pulsa Enter para cerrar"
    exit 1
}

# 1. Perfil principal de FPS
Write-Seccion "Perfil de registro (2. 28 mas fps.reg)"
Aplicar-Reg -Ruta $RegMasFps

# 2. Ajustes de Windows y Plan de energía
Write-Seccion "Ajustes de Windows y energía"
Ejecutar-ScriptSinPausa -Ruta (Join-Path $AlexBase "4. Ajustes de windows\2. settings.bat")
Ejecutar-ScriptSinPausa -Ruta (Join-Path $AlexBase "4. Ajustes de windows\3. Tweaks para mejorar la latencia.bat")
Aplicar-Reg             -Ruta (Join-Path $AlexBase "5. Plan de energia\4. optimizar recursos.reg")

# 3. Procesos
Write-Seccion "Agilizar procesos"
Aplicar-Reg -Ruta (Join-Path $AlexBase "8. disminuir procesos\1. Agilizar procesos\Agilizar el tiempo de cierre de procesos y servicios para acelerar apagado del sistema.reg")
Aplicar-Reg -Ruta (Join-Path $AlexBase "8. disminuir procesos\1. Agilizar procesos\Disminuir tiempo de respuesta de ejecucion de procesos.reg")

# 4. Memoria RAM y almacenamiento (única pregunta al usuario)
Write-Seccion "Optimización de memoria RAM y almacenamiento"
$entradaRam = Read-Host "¿Cuánta memoria RAM tienes en GB? (Ej: 8, 16, 32, 64)"
$ramNum = ($entradaRam -replace "[^0-9]", "")

if ($ramNum) {
    Aplicar-Reg -Ruta (Join-Path $AlexBase "8. disminuir procesos\$ramNum`GB de ram.reg")
    Aplicar-Reg -Ruta (Join-Path $RootBase "Registry Tweaks\2 Svc Host Split\$ramNum`GB Ram.reg")
}

Aplicar-Reg -Ruta (Join-Path $AlexBase "10. optimizar almacenamiento y ram\1. Regedits\memory management.reg")

# 5. Servicios y telemetría
Write-Seccion "Servicios y telemetría"
Aplicar-Reg             -Ruta (Join-Path $AlexBase "12. servicios inecesarios\3. desactivar telemetria.reg")
Ejecutar-ScriptSinPausa -Ruta (Join-Path $AlexBase "12. servicios inecesarios\1. Desactivar servicios innecesarios\Desactivar servicios innecesarios.bat")

# 6. Periféricos e Internet (sin 3. gpedit.bat) + DNS Cloudflare DoH
Write-Seccion "Periféricos e Internet"
Aplicar-Reg             -Ruta (Join-Path $AlexBase "7. Optimizar perifericos\1. Mouse & Mando\Mando\Optimizar Mando.reg")
Aplicar-Reg             -Ruta (Join-Path $AlexBase "7. Optimizar perifericos\1. Mouse & Mando\Mouse\mejor respuesta mouse.reg")
Aplicar-Reg             -Ruta (Join-Path $AlexBase "7. Optimizar perifericos\2. mejor respuesta.reg")
Ejecutar-ScriptSinPausa -Ruta (Join-Path $AlexBase "6. Optimizar internet\1. Tweeks\1 Optimizar internet.bat")
Ejecutar-ScriptSinPausa -Ruta (Join-Path $AlexBase "6. Optimizar internet\1. Tweeks\2. limpieza dns.bat")
Configurar-DnsCloudflareTodasRedes -DnsPrimario "1.1.1.1" -DnsSecundario "1.0.0.1" -TemplateUrl $DohTemplateUrl

# 7. Resto de tweaks del paquete (sin WinLowLatency.bat ni ViveTool)
Write-Seccion "Tweaks adicionales del paquete"
Ejecutar-ScriptSinPausa -Ruta (Join-Path $RootBase "Batch Optimizations\Clear DNS Cache (Ping Improve).cmd")
Ejecutar-ScriptSinPausa -Ruta (Join-Path $RootBase "BcdEdit Tweaks\Latency BCD Tweaks.bat")
Ejecutar-ScriptSinPausa -Ruta (Join-Path $RootBase "Gpu (Nvidia only)\Hidden Reg Tweaks\Advanced Hidden Nvidia Gpu Tweaks.bat")
Ejecutar-ScriptSinPausa -Ruta (Join-Path $RootBase "Network\2 Network Tweaks.bat")
Ejecutar-ScriptSinPausa -Ruta (Join-Path $RootBase "Registry Tweaks\1 ABDO registry tweaks\85+ Registry Tweaks.bat")
Aplicar-Reg             -Ruta (Join-Path $RootBase "Registry Tweaks\Full Screen Optimization.reg")
Aplicar-Reg             -Ruta (Join-Path $RootBase "Registry Tweaks\Ping Reduction Registry.reg")
Aplicar-Reg             -Ruta (Join-Path $RootBase "Registry Tweaks\Wake Up All Cores.reg")
Aplicar-Reg             -Ruta (Join-Path $RootBase "Windows Optimizations\DIsable unnecessary services in background.reg")
Aplicar-Reg             -Ruta (Join-Path $RootBase "Windows Optimizations\ImproveResponse.reg")
Aplicar-Reg             -Ruta (Join-Path $RootBase "Windows Optimizations\Optimize ALL Windows Settings.reg")
Aplicar-Reg             -Ruta (Join-Path $RootBase "Windows Optimizations\Optimize CPU.reg")
Ejecutar-ScriptSinPausa -Ruta (Join-Path $RootBase "Windows Settings\Windows Settings.bat")

# 8. Limpieza final y confirmación de DNS
Write-Seccion "Limpieza final y confirmación de DNS"
Ejecutar-ScriptSinPausa -Ruta (Join-Path $AlexBase "13. eliminar archivos temporales\4. Limpieza automatica\1. Limpieza archivos temps.bat")
Ejecutar-ScriptSinPausa -Ruta (Join-Path $AlexBase "13. eliminar archivos temporales\4. Limpieza automatica\2. Limpieza de cache de inicio de sesion.bat")
Ejecutar-ScriptSinPausa -Ruta (Join-Path $AlexBase "13. eliminar archivos temporales\4. Limpieza automatica\3. Limpieza de archivos basura.bat")
Ejecutar-ScriptSinPausa -Ruta (Join-Path $AlexBase "13. eliminar archivos temporales\4. Limpieza automatica\4. Limpieza de cache de actualizacion de windows.bat")
Ejecutar-ScriptSinPausa -Ruta (Join-Path $AlexBase "13. eliminar archivos temporales\4. Limpieza automatica\5. Limpieza de chache de registro.bat")
Ejecutar-ScriptSinPausa -Ruta (Join-Path $RootBase "Batch Optimizations\Delete Log Files.cmd")
Ejecutar-ScriptSinPausa -Ruta (Join-Path $RootBase "Batch Optimizations\Delete Temporary Files.cmd")
Configurar-DnsCloudflareTodasRedes -DnsPrimario "1.1.1.1" -DnsSecundario "1.0.0.1" -TemplateUrl $DohTemplateUrl

Restaurar-ColoresConsola
Write-Host "`nListo. Reinicia el equipo." -ForegroundColor Green
Write-Host "`nPulsa Enter para cerrar esta ventana..." -ForegroundColor Cyan
try {
    [void][System.Console]::ReadLine()
} catch {
    try {
        Read-Host " " | Out-Null
    } catch {
        Start-Sleep -Seconds 60
    }
}