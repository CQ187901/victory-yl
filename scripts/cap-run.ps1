param([string[]]$Extras = @(), [string]$ShotAt = '', [int]$Wait = 60)
$ErrorActionPreference = 'Stop'
$g = 'E:\gta\GTA6.Xbox.v1.0.2.1-CYBERLEEK\game_scarlett_master.exe'
$ps = (Get-Command pwsh.exe).Source
$arg = @('-NoProfile', '-File', 'E:\victory-yl\scripts\play-yl-tuned.ps1', '-Game', $g)
if ($Extras.Count -gt 0) { $arg += '-Extra'; $arg += $Extras }
$pl = Start-Process -FilePath $ps -ArgumentList $arg -PassThru -WindowStyle Minimized
if ($Wait -gt 0) { Start-Sleep -Seconds $Wait }
if ($ShotAt) {
    & $ps -NoProfile -File 'E:\victory-yl\scripts\shot.ps1' -Out $ShotAt
}
"launcher pid $($pl.Id)"
