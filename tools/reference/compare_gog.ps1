# Executes the shipped game scripts against a deterministic board fixture.
[CmdletBinding()]
param([Parameter(Mandatory=$true)][string]$GameRoot, [switch]$EnemyPlanning)
$ErrorActionPreference = 'Stop'
$game = (Resolve-Path -LiteralPath $GameRoot).Path
$library = Join-Path $game 'lua5.1.dll'
foreach ($required in @($library, (Join-Path $game 'scripts/global.lua'))) {
    if (!(Test-Path -LiteralPath $required -PathType Leaf)) { throw "Missing $required" }
}
if ([Environment]::Is64BitProcess) {
    $host32 = Join-Path $env:SystemRoot 'SysWOW64/WindowsPowerShell/v1.0/powershell.exe'
    $arguments = @('-NoProfile','-ExecutionPolicy','Bypass','-File',$PSCommandPath,'-GameRoot',$game)
    if ($EnemyPlanning) { $arguments += '-EnemyPlanning' }
    & $host32 @arguments
    exit $LASTEXITCODE
}

Add-Type -TypeDefinition @'
using System;
using System.ComponentModel;
using System.Runtime.InteropServices;
public static class RiftWatchGogReference
{
    const string Lua = "lua5.1.dll";
    [DllImport("kernel32.dll", CharSet=CharSet.Unicode, SetLastError=true)]
    static extern IntPtr LoadLibraryW(string path);
    [DllImport(Lua, CallingConvention=CallingConvention.Cdecl)] static extern IntPtr luaL_newstate();
    [DllImport(Lua, CallingConvention=CallingConvention.Cdecl)] static extern void luaL_openlibs(IntPtr state);
    [DllImport(Lua, CallingConvention=CallingConvention.Cdecl, CharSet=CharSet.Ansi)] static extern int luaL_loadfile(IntPtr state, string path);
    [DllImport(Lua, CallingConvention=CallingConvention.Cdecl)] static extern int lua_pcall(IntPtr state, int nargs, int nresults, int errfunc);
    [DllImport(Lua, CallingConvention=CallingConvention.Cdecl)] static extern IntPtr lua_tolstring(IntPtr state, int index, out UIntPtr length);
    [DllImport(Lua, CallingConvention=CallingConvention.Cdecl)] static extern void lua_close(IntPtr state);

    public static string Run(string library, string fixture)
    {
        if (LoadLibraryW(library) == IntPtr.Zero) throw new Win32Exception(Marshal.GetLastWin32Error());
        IntPtr state = luaL_newstate();
        if (state == IntPtr.Zero) throw new OutOfMemoryException();
        try {
            luaL_openlibs(state);
            int status = luaL_loadfile(state, fixture);
            if (status == 0) status = lua_pcall(state, 0, 1, 0);
            UIntPtr length;
            IntPtr result = lua_tolstring(state, -1, out length);
            string output = Marshal.PtrToStringAnsi(result, checked((int)length.ToUInt32()));
            if (status != 0) throw new InvalidOperationException(output);
            return output;
        } finally {
            lua_close(state);
        }
    }
}
'@
$previousGame = $env:RIFTWATCH_GOG_GAME
$previousAnalysis = $env:RIFTWATCH_GOG_AI
try {
    $env:RIFTWATCH_GOG_GAME = $game
    if ($EnemyPlanning) { $env:RIFTWATCH_GOG_AI = Join-Path $PSScriptRoot 'ai_reference.lua' }
    [RiftWatchGogReference]::Run($library, (Join-Path $PSScriptRoot 'compare_gog.lua'))
} finally {
    $env:RIFTWATCH_GOG_GAME = $previousGame
    $env:RIFTWATCH_GOG_AI = $previousAnalysis
}
