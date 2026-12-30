param([switch]$InterfaceOnly)
$ErrorActionPreference = 'Stop'
Set-Location -LiteralPath $PSScriptRoot
$paths = Get-Content -LiteralPath 'data/runtime.json' -Encoding UTF8 -Raw | ConvertFrom-Json
$node = $env:RIFT_NODE
if (-not $node) { $node = $paths.node }
if (-not (Test-Path -LiteralPath $node)) { $node = (Get-Command node).Source }
$python = $env:RIFT_PYTHON
if (-not $python) { $python = $paths.python }
if (-not (Test-Path -LiteralPath $python)) { $python = (Get-Command python).Source }
$godot = $env:GODOT
if (-not $godot) { $godot = 'D:\Godot_v4.8-stable_win64.exe\Godot_v4.8-stable_win64_console.exe' }
if (-not (Test-Path -LiteralPath $godot)) { $godot = (Get-Command godot).Source }
$env:RIFT_PYTHON = $python
$env:RIFT_NODE = $node
$env:PYTHONUTF8 = '1'
& $python validate_catalog.py
if ($LASTEXITCODE) { throw 'Invalid catalog' }
if ($InterfaceOnly) {
    $files = Get-ChildItem -Path tests/*.test.mjs | Where-Object { $_.Name -notin 'sim.test.mjs','vanilla.test.mjs' } | ForEach-Object { $_.FullName }
    & $node --test --test-isolation=none --test-reporter=spec $files | Tee-Object -FilePath reports/ui-regression.log
} else {
    & $node --test --test-isolation=none --test-reporter=spec | Tee-Object -FilePath reports/tests.log
}
if ($LASTEXITCODE) { throw 'Rule tests failed' }
if (-not $InterfaceOnly) {
    & $node sim/audit.mjs
    if ($LASTEXITCODE) { throw 'Audit failed' }
}
& $godot --headless --path . --log-file "$PWD\reports\bridge.log" --script res://tests/bridge.gd
if ($LASTEXITCODE -or -not (Select-String -Path reports/bridge.log -Pattern 'BRIDGE OK')) { throw 'Bridge failed' }
& $godot --headless --path . --log-file "$PWD\reports\smoke.log" --quit-after 480 -- --smoke --sweep
if ($LASTEXITCODE -or -not (Select-String -Path reports/smoke.log -Pattern 'GODOT UI SMOKE OK') -or (Select-String -Path reports/smoke.log -Pattern 'ERROR')) { throw 'UI failed' }
$replays = @('client-replay.json')
if (-not $InterfaceOnly) { $replays += 'replay.json','baseline/replay.json' }
foreach ($file in $replays) {
    & $node sim/replay.mjs "reports/$file"
    if ($LASTEXITCODE) { throw "Replay failed $file" }
}
Write-Output 'ALL CHECKS PASSED'
