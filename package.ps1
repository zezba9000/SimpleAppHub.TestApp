param([switch]$SmokeTest)

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
$app = 'SimpleAppHub.TestApp'
$project = Join-Path $PSScriptRoot "$app/$app.csproj"
$version = ([xml](Get-Content -LiteralPath $project -Raw)).Project.PropertyGroup.Version
$runtime = '10.0.16'
$assets = [ordered]@{
    'win-x64'     = 'winX-x64.zip'
    'win-arm64'   = 'winX-arm64.zip'
    'linux-x64'   = 'linuxX-x64.zip'
    'linux-arm64' = 'linuxX-arm64.zip'
}

# Python's zipfile explicitly supports Unix file modes even on a Windows host.
$hasPyLauncher = $null -ne (Get-Command py -ErrorAction SilentlyContinue)
$helper = Join-Path $PSScriptRoot 'scripts/package_zip.py'
$output = Join-Path $PSScriptRoot "artifacts/$version"
$work = Join-Path $PSScriptRoot ('artifacts/build-' + [Guid]::NewGuid().ToString('N'))
[void][IO.Directory]::CreateDirectory($work)

try {
    foreach ($rid in $assets.Keys) {
        $publish = Join-Path $work $rid
        $zip = Join-Path $work $assets[$rid]
        & dotnet publish $project -c Release -r $rid --self-contained true -o $publish `
            "-p:RuntimeFrameworkVersion=$runtime" -p:IncludeSourceRevisionInInformationalVersion=false `
            -p:DebugType=None -p:DebugSymbols=false
        if ($LASTEXITCODE -ne 0) { throw "Publish failed for $rid." }
        $assembly = [Reflection.AssemblyName]::GetAssemblyName((Join-Path $publish "$app.dll"))
        if ($assembly.Version.ToString(3) -ne $version) { throw "$rid assembly version is $($assembly.Version), expected $version." }
        if ($hasPyLauncher) { & py -3 $helper $rid $version $runtime $publish $zip }
        else { & python3 $helper $rid $version $runtime $publish $zip }
        if ($LASTEXITCODE -ne 0) { throw "ZIP creation or validation failed for $rid." }
    }

    if ($SmokeTest) {
        if ($env:OS -ne 'Windows_NT') { throw '-SmokeTest needs an interactive Windows x64 desktop.' }
        $test = Join-Path $work 'launch-test'
        Expand-Archive -LiteralPath (Join-Path $work $assets['win-x64']) -DestinationPath $test
        $launch = ([xml](Get-Content -LiteralPath (Join-Path $test 'metadata.xml') -Raw)).metadata.launch
        $process = Start-Process (Join-Path $test $launch) -WorkingDirectory $test -PassThru
        try {
            $deadline = [DateTime]::UtcNow.AddSeconds(30)
            do {
                $process.Refresh()
                if ($process.HasExited) { throw "App exited before opening a window: $($process.ExitCode)" }
                if ($process.MainWindowHandle -ne 0 -and $process.MainWindowTitle -eq $app) { break }
                Start-Sleep -Milliseconds 100
            } while ([DateTime]::UtcNow -lt $deadline)
            if ($process.MainWindowHandle -eq 0 -or $process.MainWindowTitle -ne $app) {
                throw 'Expected app window did not appear.'
            }
            Write-Host "Verified packaged Windows x64 window: $($process.MainWindowTitle)"
        } finally {
            if (!$process.HasExited) {
                [void]$process.CloseMainWindow()
                if (!$process.WaitForExit(5000)) { $process.Kill(); $process.WaitForExit() }
            }
            $process.Dispose()
        }
    }

    [void][IO.Directory]::CreateDirectory($output)
    foreach ($name in $assets.Values) {
        Move-Item -LiteralPath (Join-Path $work $name) -Destination (Join-Path $output $name) -Force
    }
    Write-Host "Release ZIPs: $output"
} finally {
    Remove-Item -LiteralPath $work -Recurse -Force
}
