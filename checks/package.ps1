param(
 [Parameter(Mandatory=$true)][ValidateSet('x64','arm64')][string]$Arch,
 [Parameter(Mandatory=$true)][string]$Identity,
 [Parameter(Mandatory=$true)][string]$Publisher,
 [Parameter(Mandatory=$true)][string]$PublisherDisplayName,
 [string]$BuildDir='dist',
 [string]$IconDir='assets'
)
$ErrorActionPreference='Stop'
$build=(Resolve-Path $BuildDir).Path
$folder=Join-Path $build ("msix-"+[guid]::NewGuid().ToString())
New-Item -ItemType Directory -Path "$folder\Assets" -Force | Out-Null
Copy-Item "$build\AFK-Clicker-Windows-$Arch\*" -Destination $folder
foreach($n in 44,50,150) {Copy-Item "$IconDir\icon-$n.png" "$folder\Assets\logo$n.png"}
$identityEsc=[Security.SecurityElement]::Escape($Identity)
$publisherEsc=[Security.SecurityElement]::Escape($Publisher)
$nameEsc=[Security.SecurityElement]::Escape($PublisherDisplayName)
@"
<?xml version="1.0" encoding="utf-8"?>
<Package xmlns="http://schemas.microsoft.com/appx/manifest/foundation/windows10" xmlns:uap="http://schemas.microsoft.com/appx/manifest/uap/windows10" xmlns:rescap="http://schemas.microsoft.com/appx/manifest/foundation/windows10/restrictedcapabilities" IgnorableNamespaces="uap rescap">
<Identity Name="$identityEsc" Publisher="$publisherEsc" Version="1.0.0.2" ProcessorArchitecture="$Arch"/>
<Properties><DisplayName>AFK Clicker</DisplayName><PublisherDisplayName>$nameEsc</PublisherDisplayName><Logo>Assets\logo50.png</Logo></Properties>
<Resources><Resource Language="en-us"/></Resources>
<Dependencies><TargetDeviceFamily Name="Windows.Desktop" MinVersion="10.0.19045.0" MaxVersionTested="10.0.26100.0"/></Dependencies>
<Applications>
<Application Id="Taplark" Executable="AFKClicker.exe" EntryPoint="Windows.FullTrustApplication">
<uap:VisualElements DisplayName="AFK Clicker" Description="Free auto clicker and Keep Awake" BackgroundColor="transparent" Square44x44Logo="Assets\logo44.png" Square150x150Logo="Assets\logo150.png"/>
</Application>
</Applications>
<Capabilities><rescap:Capability Name="runFullTrust"/></Capabilities>
</Package>
"@ | Set-Content -Path "$folder\AppxManifest.xml" -Encoding UTF8
$makeappx=Get-ChildItem "${env:ProgramFiles(x86)}\Windows Kits\10\bin\*\x64\makeappx.exe" | Sort-Object FullName -Descending | Select-Object -First 1
if (!$makeappx) {throw 'Install the Windows SDK packaging tools'}
& $makeappx.FullName pack /d $folder /p "$build\AFK-Clicker-$Arch.msix" /o
if($LASTEXITCODE) {throw 'Failed to validate the MSIX package'}
