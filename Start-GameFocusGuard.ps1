<#
.SYNOPSIS
  Startet ein altes Vollbild-Spiel und hält es in den ersten Sekunden im Vordergrund.

.DESCRIPTION
  Alte DirectDraw/Direct3D-Spiele verlieren beim Wechsel in eine kleine Vollbild-Auflösung
  manchmal den Fokus: Windows aktiviert das nächste Fenster (z. B. Explorer), das Spiel
  minimiert sich und man landet auf dem Desktop. Dieses Skript startet das Spiel und holt es
  während der Schutzzeit automatisch zurück (ersetzt das "schnelle Klicken").

.EXAMPLE
  pwsh -File .\Start-GameFocusGuard.ps1 -Exe "D:\GOG Games\Settlers 4 Gold\Exe\S4_Main.exe"

.EXAMPLE
  pwsh -File .\Start-GameFocusGuard.ps1 -Exe "C:\Games\X\game.exe" -GuardSeconds 60 -Verbose
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory)] [string] $Exe,
    [string]   $Arguments,
    [int]      $GuardSeconds = 45,     # wie lange nach dem Start der Fokus verteidigt wird
    [string[]] $ExtraProcessNames = @(), # falls das Spiel über einen Launcher einen anderen Prozess startet
    [switch]   $NoStart                  # Spiel nicht selbst starten, sondern auf den Start (Galaxy/Steam/Explorer) warten
)

if (-not (Test-Path -LiteralPath $Exe)) { throw "Datei nicht gefunden: $Exe" }

if (-not ('FocusGuard.W' -as [type])) {
Add-Type -Namespace FocusGuard -Name W -MemberDefinition @'
    public delegate bool EnumProc(System.IntPtr h, System.IntPtr l);
    [System.Runtime.InteropServices.DllImport("user32.dll")] public static extern bool EnumWindows(EnumProc f, System.IntPtr l);
    [System.Runtime.InteropServices.DllImport("user32.dll")] public static extern System.IntPtr GetForegroundWindow();
    [System.Runtime.InteropServices.DllImport("user32.dll")] public static extern uint GetWindowThreadProcessId(System.IntPtr h, out uint pid);
    [System.Runtime.InteropServices.DllImport("user32.dll")] public static extern bool IsWindowVisible(System.IntPtr h);
    [System.Runtime.InteropServices.DllImport("user32.dll")] public static extern bool IsIconic(System.IntPtr h);
    [System.Runtime.InteropServices.DllImport("user32.dll")] public static extern System.IntPtr GetWindow(System.IntPtr h, uint cmd);
    [System.Runtime.InteropServices.DllImport("user32.dll")] public static extern bool ShowWindowAsync(System.IntPtr h, int cmd);
    [System.Runtime.InteropServices.DllImport("user32.dll")] public static extern bool SetForegroundWindow(System.IntPtr h);
    [System.Runtime.InteropServices.DllImport("user32.dll")] public static extern void keybd_event(byte vk, byte scan, uint flags, System.UIntPtr extra);
    [System.Runtime.InteropServices.DllImport("user32.dll")] public static extern bool AllowSetForegroundWindow(int pid);
'@
}

function Get-GameWindow([int[]]$Pids) {
    $script:found = [IntPtr]::Zero
    $cb = [FocusGuard.W+EnumProc]{
        param($h, $l)
        $p = 0; [void][FocusGuard.W]::GetWindowThreadProcessId($h, [ref]$p)
        # Top-Level, nicht "owned" (GW_OWNER = 4) und sichtbar oder minimiert
        if ($Pids -contains [int]$p -and [FocusGuard.W]::GetWindow($h, 4) -eq [IntPtr]::Zero -and
            ([FocusGuard.W]::IsWindowVisible($h) -or [FocusGuard.W]::IsIconic($h))) {
            $script:found = $h; return $false
        }
        return $true
    }
    [void][FocusGuard.W]::EnumWindows($cb, [IntPtr]::Zero)
    $script:found
}

function Set-GameForeground([IntPtr]$h) {
    if ([FocusGuard.W]::IsIconic($h)) { [void][FocusGuard.W]::ShowWindowAsync($h, 9) }   # SW_RESTORE
    # Alt kurz drücken: erlaubt Windows, den Vordergrund zu wechseln (Fokussperre umgehen)
    [FocusGuard.W]::keybd_event(0x12, 0, 0, [UIntPtr]::Zero)
    [FocusGuard.W]::keybd_event(0x12, 0, 2, [UIntPtr]::Zero)
    [void][FocusGuard.W]::SetForegroundWindow($h)
}

$exeItem = Get-Item -LiteralPath $Exe
$names = @($exeItem.BaseName) + $ExtraProcessNames
if ($NoStart) {
    Write-Host "Warte bis zu 120 s darauf, dass $($exeItem.Name) gestartet wird (z. B. über GOG Galaxy/Steam) ..."
    $w = [Diagnostics.Stopwatch]::StartNew()
    while (-not ($proc = Get-Process -Name $names -ErrorAction SilentlyContinue | Select-Object -First 1)) {
        if ($w.Elapsed.TotalSeconds -gt 120) { throw "Spiel wurde nicht gestartet." }
        Start-Sleep -Milliseconds 50
    }
} else {
    $startArgs = @{ FilePath = $exeItem.FullName; WorkingDirectory = $exeItem.DirectoryName; PassThru = $true }
    if ($Arguments) { $startArgs.ArgumentList = $Arguments }
    $proc = Start-Process @startArgs
}
[void][FocusGuard.W]::AllowSetForegroundWindow($proc.Id)
Write-Host "Spiel läuft: $($exeItem.Name) (PID $($proc.Id)). Fokus-Schutz für $GuardSeconds s aktiv."

$sw = [Diagnostics.Stopwatch]::StartNew()
$restores = 0
while ($sw.Elapsed.TotalSeconds -lt $GuardSeconds) {
    $pids = @(Get-Process -Name $names -ErrorAction SilentlyContinue | ForEach-Object Id)
    if ($pids.Count -eq 0) {
        if ($proc.HasExited -and $sw.Elapsed.TotalSeconds -gt 5) { Write-Host "Spiel wurde beendet."; break }
        Start-Sleep -Milliseconds 100; continue
    }
    $h = Get-GameWindow $pids
    if ($h -ne [IntPtr]::Zero) {
        $fg = [FocusGuard.W]::GetForegroundWindow(); $fgPid = 0
        [void][FocusGuard.W]::GetWindowThreadProcessId($fg, [ref]$fgPid)
        if ($pids -notcontains [int]$fgPid -or [FocusGuard.W]::IsIconic($h)) {
            Set-GameForeground $h
            $restores++
            Write-Verbose ("{0,6:N2}s Fokus zurückgeholt (war bei PID {1})" -f $sw.Elapsed.TotalSeconds, $fgPid)
        }
    }
    Start-Sleep -Milliseconds 30
}
Write-Host "Fokus-Schutz beendet. Fokus $restores-mal zurückgeholt."
