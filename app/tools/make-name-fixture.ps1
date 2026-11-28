# Run with Windows PowerShell. Generate only the public test utterance, offline.
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Speech
$s = New-Object System.Speech.Synthesis.SpeechSynthesizer
$outDir = Join-Path $PSScriptRoot '../entry/src/ohosTest/resources/rawfile'
[void](New-Item -ItemType Directory -Force $outDir)
try {
  $s.SelectVoice('Microsoft Huihui Desktop')
  $format = [System.Speech.AudioFormat.SpeechAudioFormatInfo]::new(16000,
    [System.Speech.AudioFormat.AudioBitsPerSample]::Sixteen, [System.Speech.AudioFormat.AudioChannel]::Mono)
  $inputs = @{
    'spoken_name.pcm' = ([string][char]0x6E29 + [char]0x5B81)
    'spoken_long_name.pcm' = ([string][char]0x738B + [char]0x6842 + [char]0x5170)
    'spoken_note.pcm' = ([string][char]0x697C + [char]0x4E0A + [char]0x90BB + [char]0x5C45)
  }
  foreach ($item in $inputs.GetEnumerator()) {
    $stream = [IO.MemoryStream]::new()
    try {
      $s.SetOutputToAudioStream($stream, $format)
      $s.Speak($item.Value)
      [IO.File]::WriteAllBytes((Join-Path $outDir $item.Key), $stream.ToArray())
    } finally { $s.SetOutputToNull(); $stream.Dispose() }
  }
} finally { $s.Dispose() }
