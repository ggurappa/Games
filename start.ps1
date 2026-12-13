# Family Dots & Boxes server - run with:  powershell -ExecutionPolicy Bypass -File .\start.ps1
$ErrorActionPreference = 'Stop'
$port = 8080
$root = $PSScriptRoot
$dataDir = Join-Path $root 'data'
$profDir = Join-Path $dataDir 'profiles'
foreach ($d in @($dataDir, $profDir)) { if (-not (Test-Path $d)) { New-Item -ItemType Directory $d | Out-Null } }

# Needs admin once so other devices on the network can connect
$isAdmin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
if (-not $isAdmin) {
  Start-Process powershell -Verb RunAs -ArgumentList "-NoExit -ExecutionPolicy Bypass -File `"$PSCommandPath`""
  exit
}
if (-not (Get-NetFirewallRule -DisplayName 'DotsAndBoxes' -ErrorAction SilentlyContinue)) {
  New-NetFirewallRule -DisplayName 'DotsAndBoxes' -Direction Inbound -Protocol TCP -LocalPort $port -Action Allow | Out-Null
}

# Two collections, each stored as files: {"v":<version>,"data":<json>}
#   games    -> data\<id>.json
#   profiles -> data\profiles\<id>.json   (name, emoji, photo as small image data)
$cols = @{
  games    = @{ dir = $dataDir; store = @{} }
  profiles = @{ dir = $profDir; store = @{} }
}
foreach ($name in $cols.Keys) {
  $c = $cols[$name]
  Get-ChildItem $c.dir -Filter *.json -File | ForEach-Object { $c.store[$_.BaseName] = [IO.File]::ReadAllText($_.FullName) }
}
function Get-Ver($store, $id) { if ($store.ContainsKey($id)) { [int][regex]::Match($store[$id], '^\{"v":(\d+),').Groups[1].Value } else { 0 } }

function Send($ctx, $code, $body, $type = 'application/json') {
  $bytes = [Text.Encoding]::UTF8.GetBytes($body)
  $ctx.Response.StatusCode = $code
  $ctx.Response.ContentType = "$type; charset=utf-8"
  $ctx.Response.Headers.Add('Cache-Control', 'no-store')
  $ctx.Response.OutputStream.Write($bytes, 0, $bytes.Length)
  $ctx.Response.Close()
}

$listener = New-Object Net.HttpListener
$listener.Prefixes.Add("http://+:$port/")
$listener.Start()
Write-Host "`nDots & Boxes running. Open one of these on any device on your network:" -ForegroundColor Green
Write-Host "  http://localhost:$port"
Get-NetIPAddress -AddressFamily IPv4 | Where-Object { $_.IPAddress -notmatch '^(127|169\.254)' } | ForEach-Object { Write-Host "  http://$($_.IPAddress):$port" }
Write-Host "`nSaved data: $dataDir"
Write-Host "Press Ctrl+C to stop.`n"

try {
  while ($listener.IsListening) {
    $task = $listener.GetContextAsync()
    while (-not $task.AsyncWaitHandle.WaitOne(500)) { }
    $ctx = $task.GetAwaiter().GetResult()
    try {
      $req = $ctx.Request
      $path = $req.Url.AbsolutePath
      $m = $req.HttpMethod
      if ($m -eq 'GET' -and ($path -eq '/' -or $path -eq '/index.html')) {
        Send $ctx 200 ([IO.File]::ReadAllText((Join-Path $root 'index.html'))) 'text/html'
      }
      elseif ($m -eq 'GET' -and $path -match '^/api/(games|profiles)$') {
        $store = $cols[$Matches[1]].store
        $items = foreach ($k in $store.Keys) { '"' + $k + '":' + $store[$k] }
        Send $ctx 200 ('{' + ($items -join ',') + '}')
      }
      elseif ($m -eq 'PUT' -and $path -match '^/api/(games|profiles)/([a-z0-9]{1,40})$') {
        $c = $cols[$Matches[1]]; $id = $Matches[2]
        $body = (New-Object IO.StreamReader($req.InputStream, [Text.Encoding]::UTF8)).ReadToEnd()
        if ($body.Length -gt 300000 -or -not $body.TrimStart().StartsWith('{')) { Send $ctx 400 '{"error":"bad body"}'; continue }
        $base = 0; [void][int]::TryParse($req.Headers['X-Base-Version'], [ref]$base)
        $cur = Get-Ver $c.store $id
        if ($base -ne $cur) { Send $ctx 409 '{"error":"conflict"}'; continue }
        $n = $cur + 1
        $text = '{"v":' + $n + ',"data":' + $body + '}'
        [IO.File]::WriteAllText((Join-Path $c.dir "$id.json"), $text, (New-Object Text.UTF8Encoding($false)))
        $c.store[$id] = $text
        Send $ctx 200 ('{"v":' + $n + '}')
      }
      elseif ($m -eq 'DELETE' -and $path -match '^/api/(games|profiles)/([a-z0-9]{1,40})$') {
        $c = $cols[$Matches[1]]; $id = $Matches[2]
        Remove-Item (Join-Path $c.dir "$id.json") -ErrorAction SilentlyContinue
        $c.store.Remove($id)
        Send $ctx 200 '{"ok":true}'
      }
      else { Send $ctx 404 '{"error":"not found"}' }
    } catch { try { Send $ctx 500 '{"error":"server"}' } catch {} }
  }
} finally { $listener.Stop() }
