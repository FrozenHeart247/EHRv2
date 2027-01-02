# Starts the real dedicated server with the mods of this folder, waits until the world is up, stops it and checks its log.
#
#   tools\server-check.cmd                 all three cases below at the same time, about a minute, up to 6 GB of memory
#   tools\server-check.cmd -Mods both      EHR V2 with Indoor Climate V2
#   tools\server-check.cmd -Mods ehr       EHR V2 alone
#   tools\server-check.cmd -Mods climate   only Indoor Climate V2 is in the server's mod list: the game must add EHR V2 itself
#
# The server keeps all its data in .build\server and listens on this computer only (127.0.0.1, no UPnP, no Steam).
# Your own saves, settings and server configs are not touched, the game folder is only read.
param(
    [ValidateSet('all', 'both', 'ehr', 'climate')][string]$Mods = 'all',
    [int]$Port = 0,
    [int]$TimeoutSeconds = 180
)
$ErrorActionPreference = 'Stop'

if ($Mods -eq 'all') {
    $script = $PSCommandPath
    $jobs = foreach ($case in 'both', 'ehr', 'climate') {
        Start-Job -Name $case -ArgumentList $script, $case, $TimeoutSeconds {
            param($script, $case, $seconds)
            & powershell -NoProfile -ExecutionPolicy Bypass -File $script -Mods $case -TimeoutSeconds $seconds
            "exit code $LASTEXITCODE"
        }
    }
    $failed = $false
    foreach ($job in $jobs) {
        $text = @($job | Wait-Job | Receive-Job)
        "== $($job.Name)"
        $text | Select-Object -SkipLast 1
        if ($text[-1] -ne 'exit code 0') { $failed = $true }
        Remove-Job $job
    }
    if ($failed) { exit 1 }
    exit 0
}

. (Join-Path $PSScriptRoot 'game.ps1')

$root = Split-Path $PSScriptRoot
$game = Get-GameFolder
$data = Join-Path $root ".build\server\$Mods"
if (Test-Path $data) { Remove-Item $data -Recurse -Force }
New-Item -ItemType Directory -Force (Join-Path $data 'Server'), (Join-Path $data 'mods') | Out-Null
$case = @{
    both    = @{ Port = 27361; List = '\ExtensiveHealthReworkV2;\IndoorClimateV2;\EhrContentCheck'; Air = 'indoor_climate'; Check = $true }
    ehr     = @{ Port = 27371; List = '\ExtensiveHealthReworkV2;\EhrContentCheck'; Air = 'game'; Check = $true }
    climate = @{ Port = 27381; List = '\IndoorClimateV2'; Air = 'indoor_climate' }
}[$Mods]
if ($Port) { $case.Port = $Port }
Copy-Item (Join-Path $root 'Contents\mods\*'), (Join-Path $root 'tests\servercheck\*') (Join-Path $data 'mods') -Recurse
@"
DefaultPort=$($case.Port)
UDPPort=$($case.Port + 1)
UPnP=false
Public=false
Open=false
MaxPlayers=1
RCONPort=$($case.Port + 2)
RCONPassword=
Mods=$($case.List)
WorkshopItems=
Map=Muldraugh, KY
"@ | Out-File (Join-Path $data 'Server\ehr2check.ini') -Encoding ascii

$output = Join-Path $data 'output.txt'
$start = New-Object System.Diagnostics.ProcessStartInfo
$start.FileName = Join-Path $game 'jre64\bin\java.exe'
$start.Arguments = '--enable-native-access=ALL-UNNAMED --add-exports=java.base/jdk.internal.misc=ALL-UNNAMED ' +
    '-XX:+UseZGC -XX:-CreateCoredumpOnCrash -XX:-OmitStackTraceInFastThrow -Xmx2048m ' +
    "-Djava.library.path=./natives/;./natives/win64/;./ `"-Duser.home=$data`" -cp ./;projectzomboid.jar " +
    "zombie.network.GameServer -nosteam `"-cachedir=$data`" -servername ehr2check -ip 127.0.0.1 " +
    "-port $($case.Port) -udpport $($case.Port + 1) -adminpassword $([guid]::NewGuid().ToString('N'))"
$start.WorkingDirectory = $game
$start.UseShellExecute = $false
$start.CreateNoWindow = $true
$start.RedirectStandardInput = $true
$start.RedirectStandardOutput = $true
$start.RedirectStandardError = $true

$lines = [System.Collections.Generic.List[string]]::new()
$server = [System.Diagnostics.Process]::Start($start)
$errors = $server.StandardError.ReadToEndAsync()
$clock = [System.Diagnostics.Stopwatch]::StartNew()
$isUp = $false
try {
    $next = $server.StandardOutput.ReadLineAsync()
    while ($clock.Elapsed.TotalSeconds -lt $TimeoutSeconds) {
        if (-not $next.Wait(500)) { continue }
        if ($null -eq $next.Result) { break }
        $lines.Add($next.Result)
        if ($next.Result -match 'SERVER STARTED') {
            $isUp = $true
            $server.StandardInput.WriteLine('quit')
        }
        $next = $server.StandardOutput.ReadLineAsync()
    }
    [void]$server.WaitForExit(20000)
} finally {
    if (-not $server.HasExited) { $server.Kill() }
}
$lines.AddRange([string[]]($errors.Result -split "`r?`n"))
$lines | Out-File $output -Encoding utf8

$failures = @()
if (-not $isUp) { $failures += 'the server did not start' }
$ready = "role: server, air: $($case.Air)"
if (-not ($lines | Where-Object { $_.Contains($ready) })) { $failures += "no log line with: $ready" }

# tests\servercheck: the game's own view of our items and traits.
if ($case.Check -and -not ($lines | Where-Object { $_.Contains('[EHR2][Check] finished') })) { $failures += 'no content check' }

# Every problem that names our mods counts, except the game's own complaint that a mod has no animation
# folders and its note about translations, which it writes for every such mod. Texts of all mods are merged.
$ours = 'ExtensiveHealth|EHR2|IndoorClimate2|ExtensiveHealthReworkV2|IndoorClimateV2|Extensive Health Rework Evolved V2|Indoor Climate V2'
$noise = 'NoSuchFileException: .*\\media\\(AnimSets|actiongroups) |overrides media/lua/shared/translate/'
$named = @($lines | Where-Object { $_ -match $ours -and $_ -notmatch $noise })
$failures += @($named | Where-Object { $_ -match 'ERROR|WARN|Exception|not found|broken modid|overrides' })

$named | ForEach-Object { "  $_" }
"{0:n0} s, {1} log lines, full log: {2}" -f $clock.Elapsed.TotalSeconds, $lines.Count, $output
if ($failures) { 'FAILED'; $failures | ForEach-Object { "  $_" }; exit 1 }
'PASSED'
