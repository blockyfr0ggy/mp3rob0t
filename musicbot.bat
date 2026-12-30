<# : batch part
@echo off
set "SELF=%~f0"
powershell -NoProfile -ExecutionPolicy Bypass -Command "iex ([IO.File]::ReadAllText($env:SELF))"
pause
exit /b
#>

$delay = 4   # seconds between lines
$songDir = Join-Path (Split-Path $env:SELF) 'songs'

if (-not (Test-Path -LiteralPath $songDir)) {
    New-Item -ItemType Directory -Path $songDir | Out-Null
    Set-Content -LiteralPath (Join-Path $songDir 'twinkle.txt') -Value @(
        'Twinkle, twinkle, little star,',
        'How I wonder what you are!',
        'Up above the world so high,',
        'Like a diamond in the sky.'
    )
}

Add-Type -AssemblyName System.Windows.Forms
Add-Type -Namespace Win -Name Api -MemberDefinition @'
[DllImport("user32.dll")] public static extern System.IntPtr GetForegroundWindow();
[DllImport("user32.dll")] public static extern bool SetForegroundWindow(System.IntPtr h);
'@

Write-Host "MusicBot ready. Songs folder: $songDir"
Write-Host "Type:  musicbot play <song>   or   exit"
Write-Host "To stop a song, click any window other than Roblox."

while ($true) {
    $command = Read-Host "`n>"
    if ($command -eq 'exit') { break }
    if ($command -notmatch '^\s*musicbot\s+play\s+(.+?)\s*$') {
        Write-Host "Use: musicbot play <song>"
        continue
    }

    $name = $Matches[1]
    $file = Get-ChildItem -LiteralPath $songDir -Filter *.txt |
        Where-Object { $_.BaseName -eq $name } | Select-Object -First 1
    if (-not $file) {
        Write-Host "No '$name.txt' in the songs folder."
        continue
    }

    $roblox = Get-Process RobloxPlayerBeta -ErrorAction SilentlyContinue |
        Where-Object { $_.MainWindowHandle -ne 0 } | Select-Object -First 1
    if (-not $roblox) {
        Write-Host "Roblox isn't running."
        continue
    }
    $window = $roblox.MainWindowHandle
    [void][Win.Api]::SetForegroundWindow($window)
    Start-Sleep -Seconds 2

    foreach ($line in Get-Content -LiteralPath $file.FullName -Encoding UTF8) {
        $line = $line.Trim()
        if (-not $line) { continue }
        if ($line.Length -gt 180) { $line = $line.Substring(0, 180) }

        if ([Win.Api]::GetForegroundWindow() -ne $window) {
            Write-Host "Stopped: Roblox is no longer the active window."
            break
        }

        # Escape characters that SendKeys treats as commands
        $keys = $line -replace '([+^%~(){}\[\]])', '{$1}'

        [System.Windows.Forms.SendKeys]::SendWait('/')
        Start-Sleep -Milliseconds 300
        [System.Windows.Forms.SendKeys]::SendWait($keys)
        Start-Sleep -Milliseconds 200
        [System.Windows.Forms.SendKeys]::SendWait('{ENTER}')
        Start-Sleep -Seconds $delay
    }
}
