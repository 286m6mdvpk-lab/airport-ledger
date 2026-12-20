param(
    [switch]$SelfTest
)

Add-Type -AssemblyName PresentationFramework
Add-Type -AssemblyName PresentationCore
Add-Type -AssemblyName WindowsBase
Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Speech

Add-Type @"
using System;
using System.Runtime.InteropServices;

public static class RecorderNative
{
    [DllImport("user32.dll")]
    public static extern bool SetWindowDisplayAffinity(IntPtr hWnd, uint dwAffinity);

    [DllImport("user32.dll")]
    public static extern bool SetWindowPos(
        IntPtr hWnd,
        IntPtr hWndInsertAfter,
        int X,
        int Y,
        int cx,
        int cy,
        uint uFlags
    );
}
"@

$ffmpeg = 'D:\ppt\out\py-tools\imageio_ffmpeg\binaries\ffmpeg-win-x86_64-v9.0.2.exe'
$python = 'C:\Users\楚少陵\AppData\Local\Python\bin\python.exe'
$audioScript = 'D:\ppt\airport_ledger\tool\record_game_audio.py'
$outputDirectory = 'D:\ppt\out\game-recordings'
New-Item -ItemType Directory -Force -Path $outputDirectory | Out-Null
$diagnosticLog = Join-Path $outputDirectory 'recorder-diagnostic.log'

function Write-RecorderLog {
    param([string]$Message)
    try {
        Add-Content -LiteralPath $diagnosticLog -Value ("{0:HH:mm:ss} {1}" -f (Get-Date), $Message) -Encoding UTF8
    } catch {}
}

$xaml = @'
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation"
        xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
        Title="语音录制状态" Width="348" Height="174"
        WindowStyle="None" AllowsTransparency="True" Background="Transparent"
        Topmost="True" ResizeMode="NoResize" ShowInTaskbar="True">
  <Border Background="#F0121923" CornerRadius="18" BorderBrush="#80596878" BorderThickness="1">
    <Border.Effect>
      <DropShadowEffect BlurRadius="22" ShadowDepth="6" Opacity="0.48" Color="#000000"/>
    </Border.Effect>
    <Grid Margin="16,13,13,12">
      <Grid.RowDefinitions>
        <RowDefinition Height="Auto"/>
        <RowDefinition Height="Auto"/>
        <RowDefinition Height="*"/>
        <RowDefinition Height="Auto"/>
      </Grid.RowDefinitions>
      <Grid Grid.Row="0">
        <Grid.ColumnDefinitions>
          <ColumnDefinition Width="Auto"/>
          <ColumnDefinition Width="*"/>
          <ColumnDefinition Width="Auto"/>
        </Grid.ColumnDefinitions>
        <Ellipse x:Name="StateDot" Grid.Column="0" Width="13" Height="13" Fill="#F3C85A" Margin="0,1,9,0"/>
        <TextBlock x:Name="StatusText" Grid.Column="1" Text="待机" Foreground="#F5F7FA"
                   FontFamily="Microsoft YaHei UI" FontSize="16" FontWeight="Bold"/>
        <Button x:Name="CloseButton" Grid.Column="2" Content="×" Width="27" Height="27"
                Foreground="#AEBBCD" Background="Transparent" BorderThickness="0"
                FontSize="18" Cursor="Hand"/>
      </Grid>
      <TextBlock x:Name="TimerText" Grid.Row="1" Text="00:00" Margin="22,4,0,0"
                 Foreground="#F3CF7A" FontFamily="Consolas" FontSize="25" FontWeight="Bold"/>
      <TextBlock x:Name="DetailText" Grid.Row="2" Margin="22,0,4,4"
                 Text="说“开始录制”或“停止录制”"
                 Foreground="#91A2B6" FontFamily="Microsoft YaHei UI"
                 FontSize="10" TextWrapping="Wrap" VerticalAlignment="Top"/>
      <Grid Grid.Row="3">
        <Grid.ColumnDefinitions>
          <ColumnDefinition Width="*"/>
          <ColumnDefinition Width="8"/>
          <ColumnDefinition Width="*"/>
        </Grid.ColumnDefinitions>
        <Button x:Name="StartButton" Grid.Column="0" Content="开始录制" Height="31"
                Foreground="#171108" Background="#E4BD61" BorderThickness="0"
                FontFamily="Microsoft YaHei UI" FontSize="11" FontWeight="Bold" Cursor="Hand"/>
        <Button x:Name="StopButton" Grid.Column="2" Content="停止并保存" Height="31"
                Foreground="#D5DEE8" Background="#2C3848" BorderThickness="0"
                FontFamily="Microsoft YaHei UI" FontSize="11" FontWeight="Bold"
                IsEnabled="False" Cursor="Hand"/>
      </Grid>
    </Grid>
  </Border>
</Window>
'@

$reader = New-Object System.Xml.XmlNodeReader ([xml]$xaml)
$window = [Windows.Markup.XamlReader]::Load($reader)
$stateDot = $window.FindName('StateDot')
$statusText = $window.FindName('StatusText')
$timerText = $window.FindName('TimerText')
$detailText = $window.FindName('DetailText')
$startButton = $window.FindName('StartButton')
$stopButton = $window.FindName('StopButton')
$closeButton = $window.FindName('CloseButton')

$script:recognizer = $null
$script:recording = $false
$script:ffmpegProcess = $null
$script:audioProcess = $null
$script:audioStopFile = $null
$script:rawVideo = $null
$script:audioWav = $null
$script:finalVideo = $null
$script:startedAt = $null
$script:currentStatus = 'idle'
$script:closing = $false
$script:windowHandle = [IntPtr]::Zero
$script:topmostTimer = $null

function Set-UiState {
    param(
        [string]$Status,
        [string]$Detail,
        [string]$Color
    )
    if ($window.Dispatcher.CheckAccess()) {
        $statusText.Text = $Status
        $detailText.Text = $Detail
        $stateDot.Fill = New-Object System.Windows.Media.SolidColorBrush (
            [System.Windows.Media.ColorConverter]::ConvertFromString($Color)
        )
    } else {
        $window.Dispatcher.Invoke([Action]{
            $statusText.Text = $Status
            $detailText.Text = $Detail
            $stateDot.Fill = New-Object System.Windows.Media.SolidColorBrush (
                [System.Windows.Media.ColorConverter]::ConvertFromString($Color)
            )
        })
    }
}

function Quote-ProcessArgument {
    param([string]$Value)
    if ($Value -match '[\s"]') {
        return '"' + ($Value -replace '"', '\"') + '"'
    }
    return $Value
}

function Start-DirectProcess {
    param(
        [string]$FilePath,
        [string[]]$Arguments
    )
    $quoted = ($Arguments | ForEach-Object { Quote-ProcessArgument $_ }) -join ' '
    $info = New-Object System.Diagnostics.ProcessStartInfo
    $info.FileName = $FilePath
    $info.Arguments = $quoted
    $info.UseShellExecute = $false
    $info.CreateNoWindow = $true
    $info.WindowStyle = [System.Diagnostics.ProcessWindowStyle]::Hidden
    $info.RedirectStandardInput = $true
    return [System.Diagnostics.Process]::Start($info)
}

function Start-Recording {
    if ($script:recording) {
        Set-UiState '正在录制' '已经处于录制状态' '#FF5A66'
        return
    }
    if (-not (Test-Path -LiteralPath $ffmpeg)) {
        Set-UiState '无法录制' '未找到本机录屏组件' '#FF5A66'
        return
    }

    $stamp = Get-Date -Format 'yyyy-MM-dd_HH-mm-ss'
    $script:rawVideo = Join-Path $outputDirectory "raw_$stamp.mkv"
    $script:audioWav = Join-Path $outputDirectory "audio_$stamp.wav"
    $script:audioStopFile = Join-Path $outputDirectory "audio_$stamp.stop"
    $script:finalVideo = Join-Path $outputDirectory "game_$stamp.mp4"
    Remove-Item -LiteralPath $script:rawVideo, $script:audioWav, $script:audioStopFile -ErrorAction SilentlyContinue

    $videoArgs = @(
        '-hide_banner', '-loglevel', 'warning', '-y',
        '-f', 'lavfi', '-i', 'ddagrab=framerate=30',
        '-vf', 'hwdownload,format=bgra',
        '-c:v', 'libx264', '-preset', 'veryfast', '-crf', '18',
        '-pix_fmt', 'yuv420p', '-f', 'matroska', $script:rawVideo
    )
    try {
        $script:ffmpegProcess = Start-DirectProcess -FilePath $ffmpeg -Arguments $videoArgs
        $audioArgs = @(
            $audioScript,
            $script:audioWav,
            '--stop-file',
            $script:audioStopFile
        )
        $audioQuoted = ($audioArgs | ForEach-Object { Quote-ProcessArgument $_ }) -join ' '
        $script:audioProcess = Start-Process -FilePath $python -ArgumentList $audioQuoted -WindowStyle Hidden -PassThru
    } catch {
        if ($script:ffmpegProcess -and -not $script:ffmpegProcess.HasExited) {
            $script:ffmpegProcess.Kill()
        }
        Set-UiState '启动失败' $_.Exception.Message '#FF5A66'
        return
    }

    $script:recording = $true
    $script:startedAt = Get-Date
    $script:currentStatus = 'recording'
    $startButton.IsEnabled = $false
    $stopButton.IsEnabled = $true
    Set-UiState '正在录制' '说“停止录制”，或点“停止并保存”' '#FF4B5C'
}

function Stop-Recording {
    if (-not $script:recording) {
        Set-UiState '待机' '说“开始录制”或“停止录制”' '#F3C85A'
        return
    }

    $script:recording = $false
    $script:currentStatus = 'saving'
    $startButton.IsEnabled = $false
    $stopButton.IsEnabled = $false
    Set-UiState '正在保存' '正在停止录像、合并游戏声音…' '#61B7FF'

    if ($script:audioStopFile) {
        New-Item -ItemType File -Path $script:audioStopFile -Force | Out-Null
    }
    if ($script:ffmpegProcess -and -not $script:ffmpegProcess.HasExited) {
        try {
            $script:ffmpegProcess.StandardInput.WriteLine('q')
            $script:ffmpegProcess.StandardInput.Flush()
            [void]$script:ffmpegProcess.WaitForExit(10000)
        } catch {}
        if (-not $script:ffmpegProcess.HasExited) {
            $script:ffmpegProcess.Kill()
        }
    }
    if ($script:audioProcess -and -not $script:audioProcess.HasExited) {
        if (-not $script:audioProcess.WaitForExit(6000)) {
            $script:audioProcess.Kill()
        }
    }

    $saved = $false
    if ((Test-Path -LiteralPath $script:rawVideo) -and (Get-Item -LiteralPath $script:rawVideo).Length -gt 1000) {
        if ((Test-Path -LiteralPath $script:audioWav) -and (Get-Item -LiteralPath $script:audioWav).Length -gt 1000) {
            $muxArgs = @(
                '-hide_banner', '-loglevel', 'error', '-y',
                '-i', $script:rawVideo,
                '-i', $script:audioWav,
                '-c:v', 'copy',
                '-c:a', 'aac', '-b:a', '192k',
                '-shortest',
                '-movflags', '+faststart',
                $script:finalVideo
            )
            $mux = Start-Process -FilePath $ffmpeg -ArgumentList (($muxArgs | ForEach-Object { Quote-ProcessArgument $_ }) -join ' ') -WindowStyle Hidden -PassThru -Wait
            $saved = ($mux.ExitCode -eq 0) -and (Test-Path -LiteralPath $script:finalVideo)
        }
        if (-not $saved) {
            Copy-Item -LiteralPath $script:rawVideo -Destination $script:finalVideo -Force
            $saved = Test-Path -LiteralPath $script:finalVideo
        }
    }

    if ($saved) {
        Remove-Item -LiteralPath $script:rawVideo, $script:audioWav, $script:audioStopFile -ErrorAction SilentlyContinue
        $script:currentStatus = 'saved'
        $script:lastSaved = $script:finalVideo
        Set-UiState '录制完成' ("已保存：" + [System.IO.Path]::GetFileName($script:finalVideo)) '#67D492'
    } else {
        $script:currentStatus = 'idle'
        Set-UiState '保存失败' '没有获得有效画面，请重新录制' '#FF5A66'
    }
    $timerText.Text = '00:00'
    $startButton.IsEnabled = $true
    $stopButton.IsEnabled = $false
}

$timer = New-Object System.Windows.Threading.DispatcherTimer
$timer.Interval = [TimeSpan]::FromMilliseconds(250)
$timer.add_Tick({
    if ($script:recording -and $script:startedAt) {
        $elapsed = (Get-Date) - $script:startedAt
        $timerText.Text = '{0:00}:{1:00}' -f [math]::Floor($elapsed.TotalMinutes), $elapsed.Seconds
    }
})
$timer.Start()

$startButton.Add_Click({ Start-Recording })
$stopButton.Add_Click({ Stop-Recording })
$closeButton.Add_Click({
    if ($script:recording) {
        Stop-Recording
    }
    $window.Close()
})

$window.Add_Loaded({
    $helper = New-Object Windows.Interop.WindowInteropHelper($window)
    $script:windowHandle = $helper.Handle
    [void][RecorderNative]::SetWindowDisplayAffinity($script:windowHandle, 0x11)
    $area = [System.Windows.Forms.Screen]::PrimaryScreen.WorkingArea
    $window.Left = $area.Right - $window.Width - 18
    $window.Top = $area.Top + 18
    [void][RecorderNative]::SetWindowPos(
        $script:windowHandle,
        [IntPtr](-1),
        0,
        0,
        0,
        0,
        0x13
    )
    $script:topmostTimer = New-Object System.Windows.Threading.DispatcherTimer
    $script:topmostTimer.Interval = [TimeSpan]::FromMilliseconds(450)
    $script:topmostTimer.add_Tick({
        if ($script:windowHandle -ne [IntPtr]::Zero) {
            [void][RecorderNative]::SetWindowPos(
                $script:windowHandle,
                [IntPtr](-1),
                0,
                0,
                0,
                0,
                0x13
            )
        }
    })
    $script:topmostTimer.Start()

    try {
        $culture = New-Object System.Globalization.CultureInfo('zh-CN')
        $script:recognizer = New-Object System.Speech.Recognition.SpeechRecognitionEngine($culture)
        $script:recognizer.SetInputToDefaultAudioDevice()
        $choices = New-Object System.Speech.Recognition.Choices
        @(
            '开始录制', '开始录', '现在开始', '录一下',
            '停止录制', '停止录', '现在停止', '结束录制', '录好了'
        ) | ForEach-Object { [void]$choices.Add([string]$_) }
        $builder = New-Object System.Speech.Recognition.GrammarBuilder
        $builder.Culture = $culture
        $builder.Append($choices)
        $grammar = New-Object System.Speech.Recognition.Grammar($builder)
        $script:recognizer.LoadGrammar($grammar)
        $script:recognizer.add_SpeechRecognized({
            param($sender, $eventArgs)
            if ($eventArgs.Result.Confidence -lt 0.55) {
                return
            }
            $heard = $eventArgs.Result.Text
            if ($heard -match '停止|结束|好了') {
                $window.Dispatcher.Invoke([Action]{ Stop-Recording })
            } elseif ($heard -match '开始|录一下') {
                $window.Dispatcher.Invoke([Action]{ Start-Recording })
            }
        })
        $script:recognizer.RecognizeAsync([System.Speech.Recognition.RecognizeMode]::Multiple)
        Set-UiState '待机' '麦克风已开启 · 说“开始录制”或“停止录制”' '#F3C85A'
    } catch {
        Write-RecorderLog ("voice setup failed: " + $_.Exception.ToString())
        Set-UiState '语音不可用' ('请点按钮控制录制：' + $_.Exception.Message) '#FF5A66'
    }

    if ($SelfTest) {
        Write-RecorderLog 'self-test scheduled'
        $script:startTimer = New-Object System.Windows.Threading.DispatcherTimer
        $script:startTimer.Interval = [TimeSpan]::FromMilliseconds(600)
        $script:startTimer.add_Tick({
            $script:startTimer.Stop()
            Write-RecorderLog 'self-test start'
            Start-Recording
        })
        $script:startTimer.Start()
        $script:stopTimer = New-Object System.Windows.Threading.DispatcherTimer
        $script:stopTimer.Interval = [TimeSpan]::FromSeconds(2.6)
        $script:stopTimer.add_Tick({
            $script:stopTimer.Stop()
            Write-RecorderLog 'self-test stop'
            Stop-Recording
        })
        $script:stopTimer.Start()
        $script:closeTimer = New-Object System.Windows.Threading.DispatcherTimer
        $script:closeTimer.Interval = [TimeSpan]::FromSeconds(5.5)
        $script:closeTimer.add_Tick({
            $script:closeTimer.Stop()
            Write-RecorderLog 'self-test close'
            $window.Close()
        })
        $script:closeTimer.Start()
    }
})

$window.Add_Closing({
    $script:closing = $true
    if ($script:recording) {
        Stop-Recording
    }
    if ($script:recognizer) {
        try { $script:recognizer.Dispose() } catch {}
    }
})

[void]$window.ShowDialog()
