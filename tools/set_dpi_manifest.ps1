<#
.SYNOPSIS
  Zet in een geexporteerde Godot-exe een manifest met DPI-awareness PerMonitorV2 (Godot zet zelf alleen
  "system aware" op runtime). Vervangt de bestaande RT_MANIFEST (id 1, zelfde taal) en laat de rest staan.
  Vlak na de export is de exe soms nog even vergrendeld (EndUpdateResource 110): dan een paar keer opnieuw.
#>
param([Parameter(Mandatory = $true)][string]$Exe, [int]$Tries = 6, [double]$WaitSecs = 10)
$ErrorActionPreference = "Stop"
Add-Type -TypeDefinition @"
using System;
using System.Collections.Generic;
using System.Runtime.InteropServices;
public static class ManifestTool {
  delegate bool EnumLangProc(IntPtr hModule, IntPtr type, IntPtr name, ushort lang, IntPtr lParam);
  [DllImport("kernel32.dll", SetLastError=true, CharSet=CharSet.Unicode)] static extern IntPtr LoadLibraryEx(string f, IntPtr h, uint flags);
  [DllImport("kernel32.dll", SetLastError=true)] static extern bool FreeLibrary(IntPtr h);
  [DllImport("kernel32.dll", SetLastError=true)] static extern bool EnumResourceLanguages(IntPtr h, IntPtr type, IntPtr name, EnumLangProc p, IntPtr l);
  [DllImport("kernel32.dll", SetLastError=true, CharSet=CharSet.Unicode)] static extern IntPtr BeginUpdateResource(string f, bool del);
  [DllImport("kernel32.dll", SetLastError=true)] static extern bool UpdateResource(IntPtr h, IntPtr type, IntPtr name, ushort lang, byte[] data, uint cb);
  [DllImport("kernel32.dll", SetLastError=true)] static extern bool EndUpdateResource(IntPtr h, bool discard);
  public static ushort[] Languages(string file) {
    IntPtr m = LoadLibraryEx(file, IntPtr.Zero, 0x2); // LOAD_LIBRARY_AS_DATAFILE
    if (m == IntPtr.Zero) throw new Exception("LoadLibraryEx " + Marshal.GetLastWin32Error());
    var list = new List<ushort>();
    EnumResourceLanguages(m, (IntPtr)24, (IntPtr)1, (h, t, n, l, p) => { list.Add(l); return true; }, IntPtr.Zero);
    FreeLibrary(m);
    return list.ToArray();
  }
  public static void Set(string file, ushort lang, byte[] data) {
    IntPtr h = BeginUpdateResource(file, false);
    if (h == IntPtr.Zero) throw new Exception("BeginUpdateResource " + Marshal.GetLastWin32Error());
    if (!UpdateResource(h, (IntPtr)24, (IntPtr)1, lang, data, (uint)data.Length)) { EndUpdateResource(h, true); throw new Exception("UpdateResource " + Marshal.GetLastWin32Error()); }
    if (!EndUpdateResource(h, false)) throw new Exception("EndUpdateResource " + Marshal.GetLastWin32Error());
  }
}
"@
$manifest = @'
<?xml version="1.0" encoding="utf-8"?>
<assembly xmlns="urn:schemas-microsoft-com:asm.v1" manifestVersion="1.0">
	<application xmlns="urn:schemas-microsoft-com:asm.v3">
		<windowsSettings xmlns:ws2="http://schemas.microsoft.com/SMI/2016/WindowsSettings" xmlns:ws3="http://schemas.microsoft.com/SMI/2005/WindowsSettings">
			<ws2:longPathAware>true</ws2:longPathAware>
			<ws3:dpiAware>true/pm</ws3:dpiAware>
			<ws2:dpiAwareness>PerMonitorV2, PerMonitor</ws2:dpiAwareness>
		</windowsSettings>
	</application>
	<compatibility xmlns="urn:schemas-microsoft-com:compatibility.v1">
		<application>
			<supportedOS Id="{8e0f7a12-bfb3-4fe8-b9a5-48fd50a15a9a}"/>
		</application>
	</compatibility>
	<dependency>
		<dependentAssembly>
			<assemblyIdentity
				type='win32'
				name='Microsoft.Windows.Common-Controls'
				version='6.0.0.0' processorArchitecture='*'
				publicKeyToken='6595b64144ccf1df'
				language='*'/>
		</dependentAssembly>
	</dependency>
</assembly>
'@
$exePath = (Resolve-Path $Exe).Path
$bytes = (New-Object Text.UTF8Encoding($false)).GetBytes($manifest)
$size = (Get-Item $exePath).Length
for ($n = 1; ; $n++) {
  try {
    $langs = [ManifestTool]::Languages($exePath)
    if ($langs.Count -ne 1) { throw "verwacht precies een bestaand manifest, gevonden: $($langs.Count)" }
    [ManifestTool]::Set($exePath, $langs[0], $bytes)
    break
  } catch {
    Write-Host "  DPI-manifest, poging $n van ${Tries}: $($_.Exception.Message)" -ForegroundColor Yellow
    if ((Get-Item $exePath).Length -ne $size) { throw "de exe is half bijgewerkt; opnieuw exporteren" }
    if ($n -ge $Tries) { throw "DPI-manifest niet gezet na $Tries pogingen" }
    Start-Sleep -Milliseconds ([int]($WaitSecs * 1000))
  }
}
Write-Host "DPI-manifest (PerMonitorV2) gezet in $(Split-Path $exePath -Leaf)"
