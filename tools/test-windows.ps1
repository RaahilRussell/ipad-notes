# Builds and tests NotesCore on this Windows PC. On a Mac, just run: swift test
$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot
$swift = "$env:LOCALAPPDATA\Programs\Swift"
$chain = (Get-ChildItem "$swift\Toolchains" -Directory | Sort-Object Name | Select-Object -Last 1).FullName
$version = (Split-Path $chain -Leaf) -replace '\+.*', ''
$env:Path = "$chain\usr\bin;$swift\Runtimes\$version\usr\bin;$env:Path"
$env:SDKROOT = "$swift\Platforms\$version\Windows.platform\Developer\SDKs\Windows.sdk\"
$extra = @()

# Older Windows SDKs lack two small C headers that Swift expects. Swift has its own copies:
# show those in the right place without changing any system folder.
$kits = "${env:ProgramFiles(x86)}\Windows Kits\10\Include"
$kit = Get-ChildItem $kits -Directory | Sort-Object { [version]$_.Name } | Select-Object -Last 1
$ucrt = "$($kit.FullName)\ucrt"
$missing = @('stdalign.h', 'stdnoreturn.h' | Where-Object { -not (Test-Path "$ucrt\$_") })
if ($missing) {
    $from = (Get-ChildItem "$chain\usr\lib\clang" -Directory | Select-Object -Last 1).FullName + '\include'
    $files = @($missing | ForEach-Object { @{ type = 'file'; name = $_; 'external-contents' = "$from\$_" } })
    $overlay = @{ version = 0; 'case-sensitive' = 'false'; roots = @(@{ type = 'directory'; name = $ucrt; contents = $files }) }
    New-Item -ItemType Directory -Force "$root\.build" | Out-Null
    $path = "$root\.build\headers.yaml"
    [IO.File]::WriteAllText($path, ($overlay | ConvertTo-Json -Depth 8))
    $extra = '-Xswiftc', '-Xcc', '-Xswiftc', '-ivfsoverlay', '-Xswiftc', '-Xcc', '-Xswiftc', $path
}
$ErrorActionPreference = 'Continue'
Set-Location $root
& swift test @extra @args
exit $LASTEXITCODE
