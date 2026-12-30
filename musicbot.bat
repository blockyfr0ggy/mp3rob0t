<# : batch part
@echo off
set "SELF=%~f0"
powershell -NoProfile -ExecutionPolicy Bypass -Command "iex (([IO.File]::ReadAllText($env:SELF) -split ('::PA' + 'RT::'))[0])" & pause & exit /b
#>

$ErrorActionPreference = 'Stop'
Start-Sleep -Seconds 2   # gives the launcher time to close
$desktop = [Environment]::GetFolderPath('Desktop')
$dir = Join-Path $desktop 'mp3rob0t'
$songs = Join-Path $dir 'songs'
$backup = Join-Path $dir ('backup\' + (Get-Date -Format 'yyyyMMdd-HHmmss'))
New-Item -ItemType Directory -Force -Path $songs, $backup | Out-Null

# bring songs over from the old MusicBot folder, without overwriting
$old = Join-Path $desktop 'MusicBot\songs'
if (Test-Path -LiteralPath $old) {
    foreach ($f in Get-ChildItem -LiteralPath $old -Filter *.txt) {
        $to = Join-Path $songs $f.Name
        if (-not (Test-Path -LiteralPath $to)) { Copy-Item -LiteralPath $f.FullName -Destination $to }
    }
}

$target = Join-Path $dir 'mp3rob0t.bat'
if (Test-Path -LiteralPath $target) { Copy-Item -LiteralPath $target -Destination $backup }
$parts = [IO.File]::ReadAllText($env:SELF) -split ('::PA' + 'RT::')
[IO.File]::WriteAllText($target, $parts[1].TrimStart())

# make old song files compatible: UTF-8, plain quotes, a delay line
$utf8 = New-Object Text.UTF8Encoding($false, $true)
foreach ($file in Get-ChildItem -LiteralPath $songs -Filter *.txt) {
    $bytes = [IO.File]::ReadAllBytes($file.FullName)
    if ($bytes.Length -ge 2 -and $bytes[0] -eq 255 -and $bytes[1] -eq 254) {
        $text = [Text.Encoding]::Unicode.GetString($bytes)
    } else {
        try { $text = $utf8.GetString($bytes) }
        catch { $text = [Text.Encoding]::Default.GetString($bytes) }
    }
    $new = $text.TrimStart([char]0xFEFF) -replace '[\u2018\u2019]', "'" -replace '[\u201C\u201D]', '"' -replace '[\u2013\u2014]', '-'
    if ($new -notmatch '(?im)^\s*\[?\s*delay\s*:\s*\d+(\.\d+)?\s*\]\s*$') { $new = "delay:2.5]`r`n" + $new }
    if ($new -cne $text) {
        Copy-Item -LiteralPath $file.FullName -Destination $backup
        [IO.File]::WriteAllText($file.FullName, $new, $utf8)
        Write-Host "Updated $($file.Name)"
    }
}

Write-Host "Done. Opening the launcher."
Start-Process -FilePath ($target)
return
::PART::
<# : batch part
@echo off
set "SELF=%~f0"
powershell -NoProfile -STA -WindowStyle Hidden -ExecutionPolicy Bypass -Command "iex ([IO.File]::ReadAllText($env:SELF))" & exit /b
#>

Add-Type -AssemblyName System.Windows.Forms, System.Drawing, Microsoft.VisualBasic
$dir = Split-Path $env:SELF
$songs = Join-Path $dir 'songs'

$form = New-Object Windows.Forms.Form
$form.Text = 'mp3rob0t'
$form.ClientSize = New-Object Drawing.Size(260, 420)
$form.StartPosition = 'CenterScreen'

function Add-Button($text, $top, $action) {
    $b = New-Object Windows.Forms.Button
    $b.Text = $text
    $b.SetBounds(20, $top, 220, 40)
    $b.Add_Click($action)
    $form.Controls.Add($b)
}

$list = New-Object Windows.Forms.ListBox
$list.SetBounds(20, 15, 220, 190)
$form.Controls.Add($list)

function Update-List {
    $selected = $list.SelectedItem
    $list.Items.Clear()
    foreach ($f in Get-ChildItem -LiteralPath $songs -Filter *.txt) { [void]$list.Items.Add($f.BaseName) }
    if ($selected) { $list.SelectedItem = $selected }
}
$form.Add_Activated({ Update-List })

Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;
using System.Threading;
public static class Kb {
    [StructLayout(LayoutKind.Sequential)] struct KEYBDINPUT { public ushort vk; public ushort scan; public uint flags; public uint time; public IntPtr extra; }
    [StructLayout(LayoutKind.Sequential)] struct MOUSEINPUT { public int dx; public int dy; public uint data; public uint flags; public uint time; public IntPtr extra; }
    [StructLayout(LayoutKind.Explicit)] struct UNION { [FieldOffset(0)] public MOUSEINPUT mi; [FieldOffset(0)] public KEYBDINPUT ki; }
    [StructLayout(LayoutKind.Sequential)] struct INPUT { public uint type; public UNION u; }
    [DllImport("user32.dll")] static extern uint SendInput(uint n, INPUT[] inputs, int size);
    [DllImport("user32.dll")] public static extern IntPtr GetForegroundWindow();
    [DllImport("user32.dll")] public static extern bool SetForegroundWindow(IntPtr h);
    [DllImport("user32.dll")] public static extern bool IsIconic(IntPtr h);
    [DllImport("user32.dll")] public static extern bool ShowWindow(IntPtr h, int cmd);
    [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern short VkKeyScanW(char c);
    [DllImport("user32.dll")] static extern uint MapVirtualKeyW(uint code, uint type);
    public static void Type(char c) {
        short k = VkKeyScanW(c);
        int mods = (k >> 8) & 0xFF;
        if (k == -1 || mods > 1) return;   // not on this keyboard layout
        ushort scan = (ushort)MapVirtualKeyW((uint)(k & 0xFF), 0);
        if (mods == 1) { Send(0x2A, false); Thread.Sleep(5); }
        Send(scan, false); Thread.Sleep(10); Send(scan, true);
        if (mods == 1) Send(0x2A, true);
    }
    static void Send(ushort scan, bool up) {
        INPUT[] i = new INPUT[1];
        i[0].type = 1;
        i[0].u.ki.scan = scan;
        i[0].u.ki.flags = up ? 0x000Au : 0x0008u;
        SendInput(1, i, Marshal.SizeOf(typeof(INPUT)));
    }
    public static void Tap(ushort scan) { Send(scan, false); Thread.Sleep(60); Send(scan, true); }
    public static void Paste() { Send(0x1D, false); Thread.Sleep(60); Tap(0x2F); Thread.Sleep(60); Send(0x1D, true); }
}
'@

function Wait-Ms($ms) {
    $w = [Diagnostics.Stopwatch]::StartNew()
    do {
        [Windows.Forms.Application]::DoEvents()
        Start-Sleep -Milliseconds ([Math]::Max(0, [Math]::Min(15, $ms - $w.ElapsedMilliseconds)))
    } while ($w.ElapsedMilliseconds -lt $ms -and -not $script:stop)
}

function Start-Song {
    if (-not $list.SelectedItem -or $script:playing) { return }
    $name = [string]$list.SelectedItem
    $path = Join-Path $songs "$name.txt"
    $roblox = Get-Process RobloxPlayerBeta -ErrorAction SilentlyContinue |
        Where-Object { $_.MainWindowHandle -ne 0 } | Select-Object -First 1
    if (-not $roblox) { [void][Windows.Forms.MessageBox]::Show("Roblox isn't running."); return }
    $window = $roblox.MainWindowHandle

    $script:playing = $true
    $script:stop = $false
    $win = New-Object Windows.Forms.Form
    $win.Text = "mp3rob0t - $name"
    $win.ClientSize = New-Object Drawing.Size(320, 140)
    $win.TopMost = $true
    $win.StartPosition = 'Manual'
    $win.Location = New-Object Drawing.Point(20, 20)
    $status = New-Object Windows.Forms.Label
    $status.SetBounds(15, 15, 290, 60)
    $status.Text = 'Starting...'
    $status.UseMnemonic = $false
    $win.Controls.Add($status)
    $button = New-Object Windows.Forms.Button
    $button.Text = 'Stop'
    $button.SetBounds(15, 85, 290, 40)
    $button.Add_Click({ $script:stop = $true })
    $win.Controls.Add($button)
    $win.Add_FormClosing({ $script:stop = $true })
    $win.Show()

    if ([Kb]::IsIconic($window)) { [void][Kb]::ShowWindow($window, 9) }
    [void][Kb]::SetForegroundWindow($window)
    Wait-Ms 2000
    $delay = 2.5

    foreach ($line in Get-Content -LiteralPath $path -Encoding UTF8) {
        $line = $line.Trim()
        if (-not $line) { continue }
        # delay:5] or [delay:5] sets the wait for the lines after it
        if ($line -match '^\[?\s*delay\s*:\s*(\d+(\.\d+)?)\s*\]$') {
            $delay = [Math]::Max(1.5, [double]::Parse($Matches[1], [Globalization.CultureInfo]::InvariantCulture))
            continue
        }
        if ($line.Length -gt 180) { $line = $line.Substring(0, 180) }
        if ($script:stop -or [Kb]::GetForegroundWindow() -ne $window) {
            $status.Text = "Stopped"
            break
        }
        $status.Text = $line
        $clock = [Diagnostics.Stopwatch]::StartNew()
        # make curly quotes and long dashes typeable
        $line = $line -replace '[\u2018\u2019]', "'" -replace '[\u201C\u201D]', '"' -replace '[\u2013\u2014]', '-'
        [Kb]::Tap(0x35)        # the / key opens chat
        Wait-Ms 300

        # random gap per letter, shrunk if the line would take too long
        $gaps = @(foreach ($c in $line.ToCharArray()) { Get-Random -Minimum 20 -Maximum 180 })
        $total = ($gaps | Measure-Object -Sum).Sum
        $budget = $delay * 1000 - 700
        $scale = [Math]::Min(1.0, $budget / $total)

        if ($budget / $line.Length -lt 20) {
            Set-Clipboard -Value $line     # too long to type in time, so paste
            [Kb]::Paste()
        } else {
            $typing = [Diagnostics.Stopwatch]::StartNew()
            $due = 0
            for ($i = 0; $i -lt $line.Length; $i++) {
                if ($script:stop -or [Kb]::GetForegroundWindow() -ne $window) { break }
                [Kb]::Type($line[$i])
                $due += $gaps[$i] * $scale
                $wait = [int]($due - $typing.ElapsedMilliseconds)
                if ($wait -gt 0) { Wait-Ms $wait }
            }
        }
        if ($script:stop -or [Kb]::GetForegroundWindow() -ne $window) {
            $status.Text = "Stopped"
            break
        }
        [Kb]::Tap(0x1C)        # Enter
        $rest = [int]($delay * 1000 - $clock.ElapsedMilliseconds)
        if ($rest -gt 0) { Wait-Ms $rest }
    }

    if (-not $win.IsDisposed) {
        if ($status.Text -ne 'Stopped') { $status.Text = if ($script:stop) { 'Stopped' } else { 'Finished' } }
        $button.Text = 'Close'
        $button.Add_Click({ $this.FindForm().Close() })
    }
    $script:playing = $false
}
$list.Add_DoubleClick({ Start-Song })

Add-Button 'Play selected song' 215 { Start-Song }
Add-Button 'New song file' 265 {
    $name = [Microsoft.VisualBasic.Interaction]::InputBox('Song name:', 'New song')
    $name = ($name -replace '[\\/:*?"<>|]', '').Trim()
    if ($name) {
        $path = Join-Path $songs "$name.txt"
        if (-not (Test-Path -LiteralPath $path)) { Set-Content -LiteralPath $path -Value 'delay:2.5]' -Encoding UTF8 }
        Start-Process notepad.exe -ArgumentList "`"$path`""
    }
}
Add-Button 'Open songs folder' 315 { Start-Process explorer.exe -ArgumentList "`"$songs`"" }
Add-Button 'Install update' 365 {
    $pick = New-Object Windows.Forms.OpenFileDialog
    $pick.Filter = 'mp3rob0t update (*.bat)|mp3rob0t-Update*.bat'
    if ($pick.ShowDialog() -eq 'OK') {
        Start-Process -FilePath $pick.FileName
        $form.Close()
    }
}
[void]$form.ShowDialog()
