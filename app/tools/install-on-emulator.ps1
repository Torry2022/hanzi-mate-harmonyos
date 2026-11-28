param([Parameter(Mandatory)][string]$Target)
$ErrorActionPreference = 'Stop'
if ($Target -notmatch '^127\.0\.0\.1:\d+$') { throw 'Only a loopback emulator is allowed.' }
$model = hdc -t $Target shell param get const.product.model
if ($LASTEXITCODE -ne 0 -or ($model -join ' ').Trim() -ne 'emulator') { throw 'Not a connected emulator.' }
$hap = (Resolve-Path (Join-Path $PSScriptRoot '../entry/build/default/outputs/default/entry-default-unsigned.hap')).Path
$reply = hdc -t $Target install -r $hap
if ($LASTEXITCODE -ne 0 -or ($reply -join ' ') -notmatch 'install bundle successfully') {
  throw ('Installation did not succeed; do not test the previous build. ' + ($reply -join ' '))
}
Write-Output 'Installed on the specified emulator.'
