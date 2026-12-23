$ErrorActionPreference = 'Stop'
if ($env:GITHUB_ACTIONS -ne 'true') {throw 'Run only on a clean hosted Windows runner'}
Add-Type -AssemblyName UIAutomationClient,UIAutomationTypes,System.Windows.Forms,System.Drawing
$dir = "$env:LOCALAPPDATA\Taplark"
if (Test-Path $dir) {throw 'Expected a fresh VM'}
$exe = (Resolve-Path .\AFK-Clicker-Windows-$env:ARCH\AFKClicker.exe).Path
$env:WEBVIEW2_ADDITIONAL_BROWSER_ARGUMENTS="--force-renderer-accessibility"
function Wait-For($condition, $label) {
  for ($n=0;$n -lt 150;$n++){
    if (& $condition) { Write-Host "PASS $label"; return }
    Start-Sleep -Milliseconds 250
  }
  Get-Process AFKClicker -ErrorAction SilentlyContinue | Format-List Id,MainWindowTitle,Responding
  Get-ChildItem $dir | Select-Object Name
  Get-Process msedgewebview2 -ErrorAction SilentlyContinue | Select-Object Id,Responding
  Invoke-Button 'Missing diagnostic control'
  throw "Timeout waiting for $label"
}
function Invoke-Button($name) {
  $script:process.Refresh()
  $root = [Windows.Automation.AutomationElement]::FromHandle($script:process.MainWindowHandle)
  $list = $root.FindAll([Windows.Automation.TreeScope]::Descendants,[Windows.Automation.Condition]::TrueCondition)
  $names=@()
  foreach($item in $list) {
    $nameNow=$item.Current.Name
    if ($nameNow) { $names += $nameNow }
    if(($nameNow -like $name -or ($name -eq '*three*' -and $nameNow -eq 'Practice run')) -and $item.Current.ControlType -eq [Windows.Automation.ControlType]::Button){
      Write-Host "Found $nameNow"
      if ($item.Current.IsEnabled -and $item.GetCurrentPropertyValue([Windows.Automation.AutomationElement]::IsTogglePatternAvailableProperty)) {
        $item.GetCurrentPattern([Windows.Automation.TogglePattern]::Pattern).Toggle()
      } else { $item.GetCurrentPattern([Windows.Automation.InvokePattern]::Pattern).Invoke() }
      Start-Sleep -Milliseconds 450
      return
    }
  }
  Write-Host ($names -join ' / ')
  throw "Missing button $name"
}
$process=Start-Process $exe -PassThru
try {
  Wait-For {Test-Path "$dir\settings.json"} 'WebView2 bridge and local settings'
  $settings=Get-Content "$dir\settings.json" -Raw | ConvertFrom-Json
  if($settings.config.interval -ne 1000) { throw 'Unexpected defaults' }
  Start-Sleep -Seconds 2
  $process.Refresh()
  $element=[Windows.Automation.AutomationElement]::FromHandle($process.MainWindowHandle)
  $rect=$element.Current.BoundingRectangle
  $rect.X+=8
  $rect.Y+=32
  $rect.Width-=16
  $rect.Height-=40
  if ($env:ARCH -eq "x64" -and $rect.Width -gt 300 -and $rect.Width -le 900 -and $rect.Height -gt 400 -and $rect.Height -le 1440) {
    $img=New-Object Drawing.Bitmap([int]$rect.Width,[int]$rect.Height)
    $g=[Drawing.Graphics]::FromImage($img)
    $g.CopyFromScreen([Drawing.Point]::new($rect.X,$rect.Y),[Drawing.Point]::Empty,$img.Size)
    $img.Save("$pwd/AFK-Clicker-Windows.png",[Drawing.Imaging.ImageFormat]::Png)
    $g.Dispose()
    $img.Dispose()
  }
  Invoke-Button '*three*'
  Wait-For {$process.Refresh();$process.MainWindowTitle -like '*Practice*'} 'Practice'
  Wait-For {$process.Refresh();$process.MainWindowTitle -eq 'AFK Clicker'} 'Three actions complete'
  Invoke-Button 'Back to setup'
  Invoke-Button 'Keep Awake'
  Invoke-Button 'Start Keep Awake*'
  Wait-For {$process.Refresh();$process.MainWindowTitle -like '*Keep Awake*'} 'Keep Awake'
  Invoke-Button 'Stop'
  Wait-For {$process.Refresh();$process.MainWindowTitle -eq 'AFK Clicker'} 'Power session stopped'
} finally {
  if (!$process.HasExited) { $process.CloseMainWindow() | Out-Null; $process.WaitForExit(3000) | Out-Null }
}
if(!$process.HasExited -or $process.ExitCode -ne 0){throw 'Process did not exit cleanly'}
# Real input test confined to an ephemeral runner and a dedicated, empty target.
$settings.config.mode='click'
$settings.config.end.type='actions'
$settings.config.end.count=3
$settings.config.interval=250
$settings.config.seconds=3
[IO.File]::WriteAllText("$dir\settings.json",($settings|ConvertTo-Json -Depth 10),[Text.UTF8Encoding]::new($false))
Add-Type -ReferencedAssemblies @("System.Windows.Forms","System.Drawing") -TypeDefinition @"
using System;
using System.Windows.Forms;
using System.Drawing;
using System.Runtime.InteropServices;
public class TestButton : Button {
  public int Hits=0;
  public int Downs=0;
  [DllImport("user32.dll")] static extern IntPtr WindowFromPoint(Point pt);
  public bool IsTarget() { return WindowFromPoint(System.Windows.Forms.Cursor.Position)==Handle; }
  protected override void OnClick(EventArgs args){Hits++;base.OnClick(args);}
  protected override void OnMouseDown(MouseEventArgs args){Downs++;base.OnMouseDown(args);}
}
"@
$form=New-Object Windows.Forms.Form
$form.Text="AFK Clicker CI target"
$form.TopMost=$true
$form.StartPosition='Manual'
$form.Location=[Drawing.Point]::new(10,120)
$form.Size=New-Object Drawing.Size(220,220)
$button=New-Object TestButton
$button.Text="Test"
$button.Dock='Fill'

$form.Controls.Add($button)
$process=Start-Process $exe -PassThru
try {
  Start-Sleep -Seconds 10
  $form.Show()
  $form.BringToFront();$form.Activate()
  [Windows.Forms.Application]::DoEvents()
  [Windows.Forms.Cursor]::Position=$button.PointToScreen([Drawing.Point]::new(80,80))
  if (!$button.IsTarget()) {throw 'Runner desktop obscures test button. No clicks authorized.'}
  Invoke-Button 'Start*'
  $form.BringToFront();$form.Activate()
  [Windows.Forms.Application]::DoEvents()
  [Windows.Forms.Cursor]::Position=$button.PointToScreen([Drawing.Point]::new(80,80))
  $pos=$button.PointToScreen([Drawing.Point]::new(80,80))
  [Windows.Forms.Application]::DoEvents()
  Write-Host "Target $pos, cursor $([Windows.Forms.Cursor]::Position) on button $($button.IsTarget())"
  if (!$button.IsTarget()) { throw "Target button is obscured" }
  $until=[DateTime]::Now.AddSeconds(6)
  while([DateTime]::Now -lt $until){[Windows.Forms.Application]::DoEvents();Start-Sleep -Milliseconds 15}
  Write-Host "Button clicks $($button.Hits), downs $($button.Downs), still on button $($button.IsTarget())"
  if($button.Hits -ne 3){Write-Host "Received $button.Hits at $([Windows.Forms.Cursor]::Position)";Invoke-Button "Read result";throw "Expected exactly 3 button clicks. Got $button.Hits"}
  Write-Host 'PASS three real Windows button clicks and bounded stop'
  Invoke-Button 'Back to setup'
  if (!$button.IsTarget()) {throw 'Runner desktop obscures test button. No clicks authorized.'}
  Invoke-Button 'Start*'
  $form.BringToFront();$form.Activate()
  [Windows.Forms.Application]::DoEvents()
  [Windows.Forms.Cursor]::Position=$pos
  $until=[DateTime]::Now.AddSeconds(4)
  while([DateTime]::Now -lt $until -and $button.Hits -lt 4){[Windows.Forms.Application]::DoEvents();Start-Sleep -Milliseconds 5}
  if ($button.Hits -ne 4) {throw 'Could not start second session'}
  [Windows.Forms.SendKeys]::SendWait('^+%x')
  $until=[DateTime]::Now.AddSeconds(1)
  while([DateTime]::Now -lt $until){[Windows.Forms.Application]::DoEvents();Start-Sleep -Milliseconds 10}
  $process.Refresh()
  if ($button.Hits -ne 4 -or $process.MainWindowTitle -ne 'AFK Clicker') {throw "Global stop failed at $button.Hits clicks"}
  Write-Host 'PASS global stop with another window focused' 
} finally {
  if (!$process.HasExited) { $process.CloseMainWindow() | Out-Null; $process.WaitForExit(3000) | Out-Null }
  $form.Close()
}
