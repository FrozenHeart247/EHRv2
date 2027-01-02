# Runs the tests on the game's own Lua VM. Needs a JDK (17 or newer) and the installed game, which is only read.
param([string]$Only = '')
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'game.ps1')

$root = Split-Path $PSScriptRoot
$game = Get-GameFolder
$build = Join-Path $root '.build'
New-Item -ItemType Directory -Force $build | Out-Null

$source = Join-Path $PSScriptRoot 'KahluaRunner.java'
$class = Join-Path $build 'KahluaRunner.class'
if (-not (Test-Path $class) -or (Get-Item $class).LastWriteTime -lt (Get-Item $source).LastWriteTime) {
    & javac --release 17 -encoding UTF-8 -d $build $source
    if ($LASTEXITCODE -ne 0) { exit 1 }
}

# The VM reads stdlib.lua from the current folder, so it gets its own copy. Another run may be reading it right now.
$library, $copy = (Join-Path $game 'stdlib.lua'), (Join-Path $build 'stdlib.lua')
if (-not (Test-Path $copy) -or (Get-FileHash $library).Hash -ne (Get-FileHash $copy).Hash) {
    Copy-Item $library $copy -Force
}
Push-Location $build
try {
    & (Join-Path $game 'jre64\bin\java.exe') "-Dpz.home=$game" '-Dstdout.encoding=UTF-8' -cp "$build;$game\projectzomboid.jar" KahluaRunner $root $Only
    $code = $LASTEXITCODE
} finally {
    Pop-Location
}
exit $code
