$ErrorActionPreference = 'Stop'
if ($env:GITHUB_ACTIONS -ne 'true') {throw 'Run only on a clean hosted Windows runner'}
Add-Type -AssemblyName UIAutomationClient,UIAutomationTypes,System.Windows.Forms,System.Drawing
$dir = "$env:LOCALAPPDATA\Taplark"
if (Test-Path $dir) {throw 'Expected a fresh VM'}
$exe = (Resolve-Path .\Taplark-Windows-x64\Taplark.exe).Path
$env:WEBVIEW2_ADDITIONAL_BROWSER_ARGUMENTS="--force-renderer-accessibility"
function Wait-For($condition, $label) {
  for ($n=0;$n -lt 60;$n++){
    if (& $condition) { Write-Host "PASS $label"; return }
    Start-Sleep -Milliseconds 250
  }
  Get-Process Taplark -ErrorAction SilentlyContinue | Format-List Id,MainWindowTitle,Responding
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
      $pattern=$item.GetCurrentPattern([Windows.Automation.InvokePattern]::Pattern)
      $pattern.Invoke()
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
  Invoke-Button '*three*'
  Wait-For {$process.Refresh();$process.MainWindowTitle -like '*Practice*'} 'Practice'
  Wait-For {$process.Refresh();$process.MainWindowTitle -eq 'Taplark'} 'Three actions complete'
  Invoke-Button 'Back to setup'
  Invoke-Button 'Keep Awake'
  Invoke-Button 'Start Keep Awake*'
  Wait-For {$process.Refresh();$process.MainWindowTitle -like '*Keep Awake*'} 'Keep Awake'
  Invoke-Button 'Stop'
  Wait-For {$process.Refresh();$process.MainWindowTitle -eq 'Taplark'} 'Power session stopped'
} finally {
  if (!$process.HasExited) { $process.CloseMainWindow() | Out-Null; $process.WaitForExit(3000) | Out-Null }
}
if(!$process.HasExited -or $process.ExitCode -ne 0){throw 'Process did not exit cleanly'}
