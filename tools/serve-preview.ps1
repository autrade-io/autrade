# Part of AuTrade.io and AurumCoin.com: see NOTICE for the vision and license terms.
# Serves the AuTrade web build on this computer only, at http://localhost:8080
# Usage, after `flutter build web` (see docs/AUTRADE.md):
#   powershell -ExecutionPolicy Bypass -File .\tools\serve-preview.ps1
# Serves build/web by default; pass -Root <folder> to serve another folder.
# Press Ctrl+C in this window to stop.

param([string]$Root = (Join-Path $PSScriptRoot '..\build\web'))
$ErrorActionPreference = 'Stop'
$root = [IO.Path]::GetFullPath($Root)
if (-not (Test-Path (Join-Path $root 'index.html'))) { throw "No index.html in $root. Build the web app first." }
$port = 8080
$prefix = "http://localhost:$port/"

$types = @{
  '.html' = 'text/html; charset=utf-8'; '.js' = 'text/javascript'; '.mjs' = 'text/javascript'
  '.json' = 'application/json'; '.wasm' = 'application/wasm'; '.css' = 'text/css'
  '.png' = 'image/png'; '.jpg' = 'image/jpeg'; '.webp' = 'image/webp'; '.svg' = 'image/svg+xml'
  '.ico' = 'image/x-icon'; '.ttf' = 'font/ttf'; '.otf' = 'font/otf'; '.woff2' = 'font/woff2'
  '.txt' = 'text/plain; charset=utf-8'; '.md' = 'text/markdown; charset=utf-8'; '.bin' = 'application/octet-stream'
}

$listener = New-Object System.Net.HttpListener
$listener.Prefixes.Add($prefix)
$listener.Start()
Write-Host "AuTrade is running at $prefix (only on this computer). Press Ctrl+C to stop."
Start-Process $prefix

try {
  while ($listener.IsListening) {
    $ctx = $listener.GetContext()
    $res = $ctx.Response
    try {
      $path = [Uri]::UnescapeDataString($ctx.Request.Url.AbsolutePath).TrimStart('/')
      if ($path -eq '' -or $path.EndsWith('/')) { $path = $path + 'index.html' }
      $file = [IO.Path]::GetFullPath((Join-Path $root $path))
      if (-not $file.StartsWith([IO.Path]::GetFullPath($root))) { $res.StatusCode = 403; $res.Close(); continue }
      # A folder asked for without its closing slash, such as /help, goes to
      # /help/ so the folder's own index.html is served and its relative
      # links work, instead of falling back to the app.
      if ((Test-Path $file -PathType Container) -and (Test-Path (Join-Path $file 'index.html') -PathType Leaf)) {
        $res.StatusCode = 301
        $res.RedirectLocation = $ctx.Request.Url.AbsolutePath + '/' + $ctx.Request.Url.Query
        continue
      }
      if (-not (Test-Path $file -PathType Leaf)) {
        if ([IO.Path]::GetExtension($path) -eq '') { $file = Join-Path $root 'index.html' }
        else { $res.StatusCode = 404; $res.Close(); continue }
      }
      $ext = [IO.Path]::GetExtension($file).ToLower()
      $res.ContentType = if ($types.ContainsKey($ext)) { $types[$ext] } else { 'application/octet-stream' }
      $res.Headers.Add('Cache-Control', 'no-cache')
      $bytes = [IO.File]::ReadAllBytes($file)
      $res.ContentLength64 = $bytes.Length
      $res.OutputStream.Write($bytes, 0, $bytes.Length)
    } catch {
      $res.StatusCode = 500
    } finally {
      $res.Close()
    }
  }
} finally {
  $listener.Stop()
}
