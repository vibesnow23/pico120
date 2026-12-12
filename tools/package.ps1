param(
    [string]$Version = "1.1"
)

$ErrorActionPreference = "Stop"
$root   = Split-Path -Parent $PSScriptRoot
$module = Join-Path $root "module"
$out    = Join-Path $root "pico120-v$Version.zip"

if (-not (Test-Path (Join-Path $module "module.prop"))) {
    throw "module.prop not found in $module"
}
if (Test-Path $out) { Remove-Item $out -Force }

# tar.exe (bsdtar) пишет пути через '/' — Compress-Archive в PowerShell 5.1
# кладёт '\' и такой zip на Android распаковывается криво.
$items = @("module.prop", "customize.sh", "action.sh", "service.sh",
           "service.d.sh", "uninstall.sh", "README.md",
           "bin", "preset", "webroot")
& tar.exe --format zip -cf $out -C $module @items
if ($LASTEXITCODE -ne 0) { throw "tar.exe failed: $LASTEXITCODE" }

Add-Type -AssemblyName System.IO.Compression.FileSystem
$zip = [System.IO.Compression.ZipFile]::OpenRead($out)
try {
    Write-Output ("entries: " + $zip.Entries.Count)
    $bad = $zip.Entries | Where-Object { $_.FullName -like "*\*" }
    if ($bad) { throw "zip contains backslash paths" }
    if (-not ($zip.Entries | Where-Object { $_.FullName -eq "module.prop" })) {
        throw "module.prop is not at zip root - KernelSU will not see it"
    }
    $zip.Entries | Where-Object { $_.Length -gt 0 } |
        ForEach-Object { "{0,9}  {1}" -f $_.Length, $_.FullName }
} finally {
    $zip.Dispose()
}

Write-Output ("built: {0} ({1:N0} bytes)" -f $out, (Get-Item $out).Length)
