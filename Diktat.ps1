# Spracheingabe: öffnet das Windows-Diktat (Win+H) im Eingabefeld und merkt, wann es endet. Wird von Questleiste.ps1 geladen.
# Abgeschickt wird, sobald das Diktat ausgeschaltet ist, egal ob in der Leiste, im Fenster von Windows oder mit Win+H.
# Bleibt es an, geht der Befehl nach 4 Sekunden Sprechpause los.

# Windows nennt zu jedem Mikrofon die Programme, die es benutzen. Gelesen wird nur dieser Zustand, kein Ton.
$script:AufnahmeCode = @'
using System; using System.Collections.Generic; using System.Runtime.InteropServices;
namespace Questleiste {
  [ComImport, Guid("BCDE0395-E52F-467C-8E3D-C4579291692E")] class GeraeteListe { }
  [ComImport, Guid("A95664D2-9614-4F35-A746-DE8DB63617E6"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
  interface IMMDeviceEnumerator { [PreserveSig] int EnumAudioEndpoints(int fluss, int maske, out IMMDeviceCollection liste); }
  [ComImport, Guid("0BD7A1BE-7A1A-44DB-8397-CC5392387B5E"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
  interface IMMDeviceCollection { [PreserveSig] int GetCount(out int n); [PreserveSig] int Item(int i, out IMMDevice g); }
  [ComImport, Guid("D666063F-1587-4E43-81F1-B948E807363F"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
  interface IMMDevice { [PreserveSig] int Activate(ref Guid iid, int ctx, IntPtr p, [MarshalAs(UnmanagedType.IUnknown)] out object o); }
  [ComImport, Guid("77AA99A0-1BD6-484F-8BC7-2C654C9A9B6F"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
  interface IAudioSessionManager2 { [PreserveSig] int A(IntPtr a, int b, out IntPtr c); [PreserveSig] int B(IntPtr a, int b, out IntPtr c); [PreserveSig] int GetSessionEnumerator(out IAudioSessionEnumerator e); }
  [ComImport, Guid("E2F5BB11-0570-40CA-ACDD-3AA01277DEE8"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
  interface IAudioSessionEnumerator { [PreserveSig] int GetCount(out int n); [PreserveSig] int GetSession(int i, [MarshalAs(UnmanagedType.IUnknown)] out object s); }
  [ComImport, Guid("BFB7FF88-7239-4FC9-8FA2-07C950BE9C6D"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
  interface IAudioSessionControl2 { [PreserveSig] int GetState(out int z);
    [PreserveSig] int a1(out IntPtr p); [PreserveSig] int a2(IntPtr p, IntPtr q); [PreserveSig] int a3(out IntPtr p); [PreserveSig] int a4(IntPtr p, IntPtr q); [PreserveSig] int a5(out Guid g); [PreserveSig] int a6(IntPtr p, IntPtr q); [PreserveSig] int a7(IntPtr p); [PreserveSig] int a8(IntPtr p);
    [PreserveSig] int b1(out IntPtr p); [PreserveSig] int b2(out IntPtr p); [PreserveSig] int GetProcessId(out int pid); }
  public static class Aufnahme {
    // Wer benutzt gerade ein Mikrofon? Liefert "Prozessnummer:Zustand", 1 heißt aktiv. Hört selbst nichts mit.
    public static string[] Sitzungen() {
      var r = new List<string>(); IMMDeviceCollection l; int n;
      var e = (IMMDeviceEnumerator)(object)new GeraeteListe();
      if (e.EnumAudioEndpoints(1, 1, out l) != 0 || l.GetCount(out n) != 0) return r.ToArray();
      for (int i = 0; i < n; i++) {
        IMMDevice g; object o; IAudioSessionEnumerator se; int m; var iid = typeof(IAudioSessionManager2).GUID;
        if (l.Item(i, out g) != 0 || g.Activate(ref iid, 23, IntPtr.Zero, out o) != 0) continue;
        if (((IAudioSessionManager2)o).GetSessionEnumerator(out se) != 0 || se.GetCount(out m) != 0) continue;
        for (int k = 0; k < m; k++) { object s; int z, pid; if (se.GetSession(k, out s) != 0) continue; var c = (IAudioSessionControl2)s; c.GetProcessId(out pid); if (c.GetState(out z) == 0) r.Add(pid + ":" + z); }
      }
      return r.ToArray();
    }
  }
}
'@
function Test-Diktat {
    # Im Test bleibt das Mikrofon aus, eine Datei spielt das Diktat.
    if ($env:QUEST_DATEI) { return Test-Path -LiteralPath (Join-Path (Split-Path $script:QuestDatei) 'diktat.an') }
    if ($script:diktatUnbekannt) { return $false }
    try {
        if (-not ('Questleiste.Aufnahme' -as [type])) { Add-Type -TypeDefinition $script:AufnahmeCode }
        foreach ($e in [Questleiste.Aufnahme]::Sitzungen()) {
            $nr, $zustand = $e -split ':'
            if ($zustand -eq '1' -and [int]$nr -and (Get-Process -Id $nr -ErrorAction SilentlyContinue).ProcessName -match '^(TextInputHost|SpeechRuntime)$') { return $true }
        }
    } catch { $script:diktatUnbekannt = $true }   # dann bleibt es bei der Sprechpause
    $false
}

$script:diktatUnbekannt = $false
$script:hoert = $false
$script:diktatWar = $false        # Windows hat bei diesem Diktat schon zugehört
$script:diktatEnde = $null        # seit wann es aus ist, der letzte Text kann noch kommen
$script:letzteEingabe = Get-Date
function Set-Mikro([bool]$an) {
    $script:hoert = $an; $script:letzteEingabe = Get-Date; $script:diktatWar = $false; $script:diktatEnde = $null
    Set-Farbe $ui.Mikro $(if ($an) { 'Fehler' } else { 'Akzent' })
    $ui.Hinweis.Text = if ($an) { (L 'Ich höre zu …') } else { (L 'Sag oder schreib, was ich tun soll') }
    if ($an) { $sprechuhr.Start() } elseif (-not $ui.Eingabe.IsKeyboardFocused) { $sprechuhr.Stop() }
}
function Send-WinH {
    if ($env:QUEST_DATEI) { return }   # im Test kein Mikrofon einschalten
    if (-not ('Questleiste.Tasten' -as [type])) {
        Add-Type -Namespace Questleiste -Name Tasten -MemberDefinition '[DllImport("user32.dll")] public static extern void keybd_event(byte vk, byte scan, uint flags, UIntPtr extra);'
    }
    foreach ($taste in @(0x5B, 0), @(0x48, 0), @(0x48, 2), @(0x5B, 2)) { [Questleiste.Tasten]::keybd_event($taste[0], 0, $taste[1], [UIntPtr]::Zero) }
}
$sprechuhr = New-Object Windows.Threading.DispatcherTimer
$sprechuhr.Interval = [timespan]::FromMilliseconds(300)
$sprechuhr.Add_Tick({
    $jetzt = Get-Date; $text = $ui.Eingabe.Text -match '\w'
    if (Test-Diktat) {
        # Auch ein mit Win+H gestartetes Diktat zählt, wenn es ins Eingabefeld schreibt.
        if (-not $script:hoert) { if (-not $ui.Eingabe.IsKeyboardFocused) { return }; Set-Mikro $true }
        $script:diktatWar = $true; $script:diktatEnde = $null
    } elseif ($script:diktatWar -and -not $script:diktatEnde) { $script:diktatEnde = $jetzt }
    if (-not $script:hoert) { return }
    $pause = ($jetzt - $script:letzteEingabe).TotalSeconds
    if ($script:diktatEnde) {
        $aus = ($jetzt - $script:diktatEnde).TotalSeconds
        if ($text) { if ($aus -ge 0.8 -and $pause -ge 0.8) { Set-Mikro $false; Submit-Eingabe } } elseif ($aus -ge 2.5) { Set-Mikro $false }
    }
    elseif ($text) { if ($pause -ge 4) { $script:letzteEingabe = $jetzt; Submit-Eingabe } }
    elseif ($pause -ge 20) { Set-Mikro $false }
})
function Switch-Mikro {
    [void]$fenster.Activate(); [void]$ui.Eingabe.Focus()
    try { Send-WinH; if ($script:hoert) { $script:diktatEnde = Get-Date } else { Set-Mikro $true } } catch { Show-Meldung (L "Diktat ließ sich nicht öffnen: {0}" $($_.Exception.Message)) }
}
function Register-Diktat {
    $ui.Mikro.Add_Click({ Switch-Mikro })
    $ui.Eingabe.Add_GotKeyboardFocus({ $sprechuhr.Start() })
    $ui.Eingabe.Add_LostKeyboardFocus({ if (-not $script:hoert) { $sprechuhr.Stop() } })
}