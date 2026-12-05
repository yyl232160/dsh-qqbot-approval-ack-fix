# Re-apply the interaction-ack fix after upgrading @tencent-connect/dsh-qqbot.
# The npm package is overwritten on upgrade; this script re-applies the patch.
param(
  [string]$PluginPath = $(if ($env:DSH_HOME) { Join-Path $env:DSH_HOME 'profiles\desktop\node_modules\@tencent-connect\dsh-qqbot' } else { '' }),
  [switch]$WhatIf
)

$ErrorActionPreference = 'Stop'
$patch = Join-Path $PSScriptRoot 'fix-approval-ack.patch'
if (-not (Test-Path -LiteralPath $patch)) { throw "patch not found: $patch" }
if (-not $PluginPath -or -not (Test-Path -LiteralPath $PluginPath)) { throw "plugin not found; set -PluginPath" }

$version = (Get-Content -LiteralPath (Join-Path $PluginPath 'package.json') -Raw -Encoding UTF8 | ConvertFrom-Json).version
if ($version -ne '0.5.5') { throw "expected plugin 0.5.5, found $version" }

Push-Location $PluginPath
try {
  git apply --check $patch
  if ($LASTEXITCODE -ne 0) { throw 'patch does not apply cleanly (already patched or modified?)' }
  if ($WhatIf) { Write-Host "would apply: $patch"; return }
  git apply $patch
  foreach ($f in @('lib\gateway\bootstrap.js','lib\features\approval-channel.js')) {
    $tmp = Join-Path $env:TEMP ("chk-" + [IO.Path]::GetFileName($f) + ".mjs")
    Copy-Item -LiteralPath (Join-Path $PluginPath $f) -Destination $tmp -Force
    node --check $tmp
    $code = $LASTEXITCODE
    Remove-Item -LiteralPath $tmp -Force -ErrorAction SilentlyContinue
    if ($code -ne 0) { throw "syntax check failed: $f" }
  }
  Write-Host 'patched. restart DeepSeek Harness to take effect.'
}
finally { Pop-Location }
