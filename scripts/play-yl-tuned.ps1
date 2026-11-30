param(
    [Parameter(Mandatory)][string]$Game,
    [ValidateSet('series-s', 'series-x')][string]$Console = 'series-s',
    [ValidateRange(0, 3)][int]$MipDrop = 0,
    [int]$CardBuffersMB = 1024,
    [int]$CardWindowsMB = 512,
    [switch]$Hooks,
    [switch]$ProbeRays,
    [switch]$RayTracing,
    [switch]$Prewarm,
    [switch]$PortCbv,
    [switch]$TextureWait,
    [switch]$TextureKeep,
    [switch]$TextureMark,
    [switch]$NoEarlyDepth,
    [ValidateRange(0, 64)][int]$TextureDetail = 0,
    [ValidateSet('0', '1', 'verify')][string]$CleanStamp = '1',
    [ValidateSet('0', '1')][string]$WavePairedOnly = '1',
    [string[]]$Extra = @(),
    [string]$ExtraFile = ''
)
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$exe = Join-Path $root 'target\release\victory.exe'
if (-not (Test-Path -LiteralPath $exe)) {
    $exe = Join-Path $root 'victory.exe'
}
if (-not (Test-Path -LiteralPath $exe)) {
    throw "Release binary not found next to script or in target\release\victory.exe"
}
if (-not (Test-Path -LiteralPath $Game)) {
    throw "Game not found: $Game"
}
if (Get-Process victory -ErrorAction SilentlyContinue) {
    Write-Host "victory.exe is already running." -ForegroundColor Yellow
    exit 1
}

# Clear inherited VICTORY_* except path overrides (keeps default save & cache)
$keep = 'VICTORY_CONFIG', 'VICTORY_GAME_DIR', 'VICTORY_CACHE_DIR', 'VICTORY_DATA_DIR'
Get-ChildItem Env:VICTORY_* -ErrorAction SilentlyContinue | Where-Object { $_.Name -notin $keep } | ForEach-Object { Remove-Item "Env:$($_.Name)" }

$gameDir = Split-Path -Parent (Resolve-Path -LiteralPath $Game)
$set = [ordered]@{
    VICTORY_GAME_DIR             = $gameDir
    VICTORY_PIPELINE_BOOK        = '0'
    VICTORY_LOG                  = 'info'
    VICTORY_FRAME_INTERVAL_MS    = '16.667'

    # RTX 3070 8GB VRAM budget + Scarlett page pool (-1.2 GB texture VRAM)
    VICTORY_DYNAMIC_SLOTS        = '524288'
    VICTORY_MAX_PRELUDES         = '32'
    VICTORY_CARD_BUFFERS_MB      = "$CardBuffersMB"
    VICTORY_CARD_WINDOWS_MB      = "$CardWindowsMB"
    VICTORY_TEXTURE_MIP_DROP     = "$MipDrop"
    VICTORY_TEXTURE_ROOM_PERCENT = '94'
    VICTORY_PAGE_POOL            = '1'
    VICTORY_STAGING_PACK         = '1'
    VICTORY_LEVELS_ON_DEMAND     = '0'

    # Scarlett CPU submit & upload wins (+ 3050 Nsight A/B tweaks)
    VICTORY_WAIT_RESIDENT        = '0'
    VICTORY_JOIN_COPIES       = '0'
    VICTORY_REFRESH_ONCE         = '1'
    VICTORY_BACK_OWN_VIEW        = '1'
    VICTORY_WIDE_MERGE           = '1'
    VICTORY_MIRROR_FAST          = '1'
    VICTORY_WAVE_PAIRED_ONLY     = $WavePairedOnly
    VICTORY_PIPELINE_WAIT_MS     = '150'
    VICTORY_PIPELINE_WORKERS     = '6'
    VICTORY_PIPELINE_LOWEST      = '1'
    VICTORY_ASYNC_SUBMIT         = '1'
    VICTORY_QUEUE2               = '1'
    VICTORY_INDIRECT_WINDOW      = '1'
    VICTORY_TEXTURE_NO_WAIT      = '1'
    VICTORY_COPY_PLAIN           = '1'
    VICTORY_WIDE_TEXTURES        = '1'
    VICTORY_INDIRECT_GATHER      = '1'
    VICTORY_LATE_WAIT_LISTS      = '1024'
    VICTORY_CARD_FILLS_BATCH     = '0'
    VICTORY_GATHER_DISPATCH      = '0'
    VICTORY_RELAY                = '2'
    VICTORY_WIDE_BACK            = '1'
    VICTORY_RELAY_COPY           = '1'
    VICTORY_CARD_STEPS           = '2'
    VICTORY_INDIRECT_BATCH       = '2'
    VICTORY_MAP_THREADS          = '1'
    VICTORY_CARD_AWAKE           = '0'
    VICTORY_SHOW_AFTER           = '1'
    VICTORY_JOIN_PARTS           = '8'
    VICTORY_UPLOAD_AHEAD         = '1'
    VICTORY_CARD_BUFFERS_MIN_KB  = '64'
    VICTORY_POOL_DISCARD         = '1'
    VICTORY_FILL_TITLE           = '1'
    VICTORY_PARTIAL_DELTA        = '1'
    VICTORY_BAKE_DELTA           = '1'
    VICTORY_MAP_LOCK_FINE        = '1'
    VICTORY_POOL_CAP             = '1'
    VICTORY_TABLE_MEMO           = '1'
    VICTORY_LIST_ALIAS_EXACT     = '1'
    VICTORY_LIST_HOLD            = '1'
    VICTORY_EARLY_TEXTURES_MS    = '40'
    VICTORY_BAKE_TEXTURES_MS     = '10000'
    VICTORY_HEAP_PASS_MAX        = '0'
    VICTORY_HEAP_CHANGED_MAX     = '0'
    VICTORY_LEAVE_OUT            = '02384a60fda6f2d0'
    VICTORY_WC_NO_BACK           = '1'
    VICTORY_WC_NO_BACK_MIN_KB    = '1024'
    VICTORY_SYNC_IN_PLACE        = '1'
    VICTORY_SPANS_QUICK          = '1'
    VICTORY_SYNC_FINE            = '1'
    VICTORY_HEAP_SYNC_FIRST      = '1'
    VICTORY_HEAP_SYNC_AT_SUBMIT  = '1'
    VICTORY_SOFT_VIEWS           = 'copies'
    VICTORY_SAMPLERS_MADE        = '1'
    VICTORY_TABLE_NAMED_ONLY     = '1'
    VICTORY_QUEUE_MARKS          = '1'
    VICTORY_WINDOWS_BAR_MB    = '2048'
    VICTORY_SEND_BAR            = '0'
    VICTORY_WC_BAR               = '0'
    VICTORY_WC_BAR_MIN_KB        = '1024'
    VICTORY_PORT_CONSTANTS       = '1'
    VICTORY_CLEAN_STAMP          = $CleanStamp
    VICTORY_EARLY_DEPTH          = '1'
}
if ($Hooks) {
    $set.VICTORY_GPU_ONLY = '1'
    $set.VICTORY_KNOWN_WRITES = '1'
}
if ($TextureWait) {
    # Textures that are not all there yet are waited for instead of uploaded as they are (zeros
    # in the levels already filled). Slower; for telling a missing texture from a wrong colour.
    $set.VICTORY_TEXTURE_NO_WAIT = '0'
    $set.VICTORY_WAIT_RESIDENT = '1'
    $set.VICTORY_TEXTURE_FILL = '1'
    $set.VICTORY_EARLY_TEXTURES_MS = '2000'
}
if ($TextureKeep) {
    # A slot whose texture's title memory went away keeps what it last viewed instead of going null
    # (a null slot samples as black). For telling a missing texture from a wrong colour.
    $set.VICTORY_TEXTURE_AWAY_MS = '1000000'
}
if ($TextureDetail -gt 0) {
    # Meter only: one frame in N is looked at; a line every five seconds counts the bound
    # texture records that hold the title's "missing texture" placeholder (a default record
    # copied when no level of the texture is resident at all).
    $set.VICTORY_TEXTURE_DETAIL = "$TextureDetail"
}
if ($TextureMark) {    # The unmapped tail of a partly mapped texture is uploaded painted 0xFF instead of zeros,
    # so that a surface fed by zeros shows that colour: which surfaces the zeros reach.
    $set.VICTORY_TEXTURE_MARK = '1'
}
if ($NoEarlyDepth) {
    # Depth planes are handed to the draws as a copy made ahead instead of from the twin the pass
    # wrote: they are then always what the list holds, not what the pass wrote before it.
    $set.VICTORY_EARLY_DEPTH = '0'
}
if ($ProbeRays -and -not $RayTracing) {
    $set.VICTORY_PROBE_RAYS = '1'
    $set.VICTORY_PLANE_NOW = '1'
} elseif (-not $RayTracing) {
    $set.VICTORY_AMBIENT = '0.8'
    $set.VICTORY_AMBIENT_AIR = '1.5'
}
if ($RayTracing) { $set.VICTORY_BVH_BUILDER = '1' }
# (2026-11-29) A submission's refreshes run on the submitting thread instead of on the
# wide helpers: measured on the same town spot, refreshes came to 13.3 ms a frame here
# against 19.2 ms wide (38 flushes of 5,059 ranges, the wide path keeping 10,446 and
# finding 9,020 of them already clean), and the helpers only took the submitting thread's
# cores (VICTORY_WIDE_THREADS=12 dropped the card to 73% busy). -Extra VICTORY_WIDE_REFRESH=1
# puts it back.
$set.VICTORY_WIDE_REFRESH = '0'
# Renderer port 5: constant buffers handed to the card as raw bytes instead of
# copied+filled. Needs the raw-CB shader translations, so the cache is keyed on it.
if ($PortCbv) { $set.VICTORY_PORT_CBV = '1' }

if ($ExtraFile -and (Test-Path -LiteralPath $ExtraFile)) { $Extra += (Get-Content -LiteralPath $ExtraFile | Where-Object { $_.Trim() -and -not $_.TrimStart().StartsWith('#') }) }; foreach ($x in $Extra) { $k,$v = $x.Split('=',2); $set[$k] = $v }
foreach ($k in $set.Keys) { Set-Item -Path "Env:$k" -Value $set[$k] }

if ($Prewarm) {
    Write-Host "Prewarming shaders and pipelines..." -ForegroundColor Cyan
    & $exe shaders $gameDir
    & $exe warm
}

$runsDir = Join-Path $root 'runs'
New-Item -ItemType Directory -Force -Path $runsDir | Out-Null
$stamp = Get-Date -Format 'yyyyMMdd-HHmmss'
$logPath = Join-Path $runsDir "3070-$stamp.log"

Write-Host "=== victory-scarlett RTX 3070 8GB (release, $Console, MipDrop=$MipDrop, PagePool=1) ===" -ForegroundColor Green
Write-Host "Log: $logPath"
$ErrorActionPreference = 'Continue'
& $exe run $Game --execute --console $Console 2>&1 | Tee-Object -FilePath $logPath
exit $LASTEXITCODE












