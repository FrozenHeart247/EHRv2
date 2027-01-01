# Finds the game folder: the PZ_HOME variable, else the Steam libraries of this computer. Nothing is written there.
function Get-GameFolder {
    if ($env:PZ_HOME) { return $env:PZ_HOME }
    $steam = (Get-ItemProperty 'HKCU:\Software\Valve\Steam' -ErrorAction SilentlyContinue).SteamPath
    if ($steam) {
        $vdf = Join-Path $steam 'steamapps\libraryfolders.vdf'
        if (Test-Path $vdf) {
            foreach ($match in [regex]::Matches((Get-Content $vdf -Raw), '"path"\s+"([^"]+)"')) {
                $folder = Join-Path ($match.Groups[1].Value -replace '\\\\', '\') 'steamapps\common\ProjectZomboid'
                if (Test-Path (Join-Path $folder 'projectzomboid.jar')) { return $folder }
            }
        }
    }
    throw 'Project Zomboid not found. Set PZ_HOME to the folder with projectzomboid.jar.'
}
