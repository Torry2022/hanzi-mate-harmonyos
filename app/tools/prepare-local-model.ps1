# Prepare local, reproducible inputs. No network, signing or device access.
param([Parameter(Mandatory)][string]$MnnSource, [Parameter(Mandatory)][string]$Arm64Library,
      [Parameter(Mandatory)][string]$EmulatorLibrary, [Parameter(Mandatory)][Alias('PocketModel')][string]$ModelDir)
$ErrorActionPreference = 'Stop'
$entry = Join-Path $PSScriptRoot '../entry'
$headers = Join-Path $entry 'src/main/cpp/vendor'
$raw = Join-Path $entry 'src/main/resources/rawfile/local-model'
$tokenizer = if (Test-Path -LiteralPath (Join-Path $ModelDir 'tokenizer.mtok')) { 'tokenizer.mtok' } else { 'tokenizer.txt' }
$files = @('config.json','llm_config.json','llm.mnn','llm.mnn.weight',$tokenizer)
$config = Get-Content -Raw -LiteralPath (Join-Path $ModelDir 'config.json') | ConvertFrom-Json
if ($config.embedding_file) {
  $embedding = [string]$config.embedding_file
  if ($embedding -notmatch '^[A-Za-z0-9_-]+\.bin$') { throw 'Expected a local embedding filename.' }
  $files += $embedding
}
foreach ($part in $files) { if (!(Test-Path -LiteralPath (Join-Path $ModelDir $part) -PathType Leaf)) { throw "Missing model file: $part" } }
foreach ($arch in 'arm64-v8a','x86_64') {
  $dest = Join-Path $entry "libs/$arch"
  [void](New-Item -Force -ItemType Directory $dest)
  $lib = if ($arch -eq 'x86_64') { $EmulatorLibrary } else { $Arm64Library }
  Copy-Item -LiteralPath $lib -Destination (Join-Path $dest 'libMNN.so')
}
[void](New-Item -ItemType Directory -Force $headers,$raw)
Copy-Item -LiteralPath (Join-Path $MnnSource 'include/MNN') -Destination $headers -Recurse -Force
Copy-Item -LiteralPath (Join-Path $MnnSource 'transformers/llm/engine/include/llm') -Destination $headers -Recurse -Force
Copy-Item -LiteralPath (Join-Path $MnnSource 'LICENSE.txt') -Destination (Join-Path $raw 'MNN-LICENSE.txt')
$license = Join-Path $ModelDir 'LICENSE.txt'
if (Test-Path -LiteralPath $license) {
  Copy-Item -LiteralPath $license -Destination (Join-Path $raw 'MODEL-LICENSE.txt')
} elseif ((Get-Content -Raw -LiteralPath (Join-Path $ModelDir 'README.md')) -match 'license: Apache License 2.0') {
  Copy-Item -LiteralPath (Join-Path $MnnSource 'LICENSE.txt') -Destination (Join-Path $raw 'MODEL-LICENSE.txt')
} else { throw 'The model package needs an identified license.' }
Copy-Item -LiteralPath (Join-Path $ModelDir 'README.md') -Destination (Join-Path $raw 'MODEL-README.md')
$manifest = @()
foreach ($part in $files) {
  $full = Join-Path $ModelDir $part
  $stream = [IO.File]::OpenRead($full)
  try {
    $buffer = [byte[]]::new(4MB)
    $n = 0
    while (($read = $stream.Read($buffer,0,$buffer.Length)) -gt 0) {
      $chunk = [IO.File]::Create((Join-Path $raw "$part.$n"))
      try { $chunk.Write($buffer,0,$read) } finally { $chunk.Dispose() }
      $n++
    }
    $manifest += @{name=$part; chunks=$n; size=$stream.Length; hash=(Get-FileHash $full).Hash}
  } finally { $stream.Dispose() }
}
$json = ConvertTo-Json -InputObject $manifest -Compress
[IO.File]::WriteAllText((Join-Path $raw 'manifest.json'), $json, [Text.UTF8Encoding]::new($false))
