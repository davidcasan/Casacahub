$ErrorActionPreference = 'Stop'
$node = 'C:\Users\Casaca Server\Apps\node22'
$env:PATH = "$node;$env:PATH"
$env:CI = 'true'
$env:CYPRESS_INSTALL_BINARY = '0'
$env:COMMIT_TAG = 'v3.5.2'
$env:NEXT_TELEMETRY_DISABLED = '1'
Set-Location 'C:\Users\Casaca Server\Apps\Seerr'

"== node $(node -v)"
if (-not (Test-Path "$node\pnpm.cmd")) { npm install -g pnpm@10.24.0 --prefix $node; if ($LASTEXITCODE) { throw 'pnpm install failed' } }
"== pnpm $(pnpm -v)"

$ErrorActionPreference = 'Continue'   # stderr warnings from node must not abort; rely on exit codes
if (-not (Test-Path node_modules\.bin\next.cmd)) {
    "== pnpm install"
    pnpm.cmd install --frozen-lockfile 2>&1 | ForEach-Object { "$_" }
    if ($LASTEXITCODE) { throw "pnpm install failed ($LASTEXITCODE)" }
}

"== pnpm build"
pnpm.cmd build 2>&1 | ForEach-Object { "$_" }
if ($LASTEXITCODE) { throw "pnpm build failed ($LASTEXITCODE)" }

'{"commitTag": "v3.5.2"}' | Set-Content committag.json -Encoding ASCII
"== BUILD OK"
