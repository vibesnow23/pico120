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

# tar.exe (bsdtar) writes '/' separators. Compress-Archive in PowerShell 5.1
# writes '\' and such a zip unpacks incorrectly on Android.
$items = @("module.prop", "customize.sh", "action.sh", "service.sh",
           "service.d.sh", "uninstall.sh", "README.md",
           "bin", "preset", "webroot")
& tar.exe --format zip -cf $out -C $module @items
if ($LASTEXITCODE -ne 0) { throw "tar.exe failed: $LASTEXITCODE" }

# Windows files have no unix mode; set sane modes inside the zip.
Add-Type -AssemblyName System.IO.Compression.FileSystem
Add-Type -AssemblyName System.IO.Compression
$zip = [System.IO.Compression.ZipFile]::Open($out, [System.IO.Compression.ZipArchiveMode]::Update)
$exec = (0x81ED -shl 16)   # regular file, 0755
$file = (0x81A4 -shl 16)   # regular file, 0644
try {
    foreach ($e in $zip.Entries) {
        if ($e.FullName.EndsWith('/')) {
            $e.ExternalAttributes = (0x41ED -shl 16)   # dir 0755
        } elseif ($e.FullName -like '*.sh' -or $e.FullName -like 'bin/*') {
            $e.ExternalAttributes = $exec
        } else {
            $e.ExternalAttributes = $file
        }
    }
} finally {
    $zip.Dispose()
}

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
