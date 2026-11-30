param(
    [ValidateSet('快', '清')][string]$Profile = '清'
)
# 带 VIper 修改器启动 3070 调校档位。
# 前提：游戏目录里已由 viper.exe 生成 game_scarlett_master.exe.viper（旁路副本，
# 该副本加载 mods\viper_trainer.dll）。本脚本只负责用「你的调校参数」去启动这个副本，
# 所以档位参数（series-s / series-x）与 ExtraFile 调校全部照旧。
$ErrorActionPreference = 'Stop'
$game = 'E:\gta\GTA6.Xbox.v1.0.2.1-CYBERLEEK'
$copy = Join-Path $game 'game_scarlett_master.viper'

if (-not (Test-Path -LiteralPath $copy)) {
    Write-Host ''
    Write-Host '还没生成修改器副本。' -ForegroundColor Yellow
    Write-Host "请先双击一次 $game\viper.exe（它会释放 mods 并生成 game_scarlett_master.exe.viper），" -ForegroundColor Yellow
    Write-Host '等它能进游戏、按 F4 看到中文菜单后退出，再回来用这个快捷方式。' -ForegroundColor Yellow
    Write-Host ''
    Read-Host '按回车关闭'
    exit 1
}

$console = if ($Profile -eq '快') { 'series-s' } else { 'series-x' }
& "$PSScriptRoot\play-yl-tuned.ps1" -Game $copy -Console $console -MipDrop 0 -CardBuffersMB 2048 -CardWindowsMB 2048

