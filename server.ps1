$ErrorActionPreference = "Stop"

$Port = if ($env:PORT) { [int]$env:PORT } else { 3000 }
$StoreUrl = "https://desarrolloweb4.mitiendanube.com/productos/"
$BaseUrl = "https://desarrolloweb4.mitiendanube.com"
$Root = Split-Path -Parent $MyInvocation.MyCommand.Path
$CacheProducts = @()
$CacheExpiresAt = Get-Date "2000-01-01"

function Decode-Html($Value) {
    if (-not $Value) { return "" }
    Add-Type -AssemblyName System.Web
    return ([System.Web.HttpUtility]::HtmlDecode($Value) -replace "\s+", " ").Trim()
}

function ConvertTo-AbsoluteUrl($Url) {
    if (-not $Url) { return "" }
    if ($Url.StartsWith("//")) { return "https:$Url" }
    if ($Url.StartsWith("/")) { return "$BaseUrl$Url" }
    return $Url
}

function Get-FirstMatch($Text, $Pattern) {
    $match = [regex]::Match($Text, $Pattern, [System.Text.RegularExpressions.RegexOptions]::Singleline)
    if ($match.Success) { return $match.Groups[1].Value }
    return ""
}

function Get-BestSrcFromSrcset($Srcset) {
    $bestUrl = ""
    $bestWidth = 0

    foreach ($entry in $Srcset -split ",") {
        $parts = $entry.Trim() -split "\s+"
        if ($parts.Count -eq 0 -or -not $parts[0]) { continue }

        $width = 0
        if ($parts.Count -gt 1) {
            [void][int]::TryParse(($parts[1] -replace "\D", ""), [ref]$width)
        }

        if ($width -ge $bestWidth) {
            $bestWidth = $width
            $bestUrl = ConvertTo-AbsoluteUrl $parts[0]
        }
    }

    return $bestUrl
}

function Get-ProductsFromHtml($Html) {
    $products = @()
    $blocks = [regex]::Matches(
        $Html,
        '<div class="js-item-product[\s\S]*?(?=<div class="js-item-product|\n\s*</section>|<footer)',
        [System.Text.RegularExpressions.RegexOptions]::Singleline
    )

    foreach ($blockMatch in $blocks) {
        $block = $blockMatch.Value
        $link = Get-FirstMatch $block '<a[^>]+href="([^"]+)"[^>]+class="[^"]*item-link[^"]*"'
        if (-not $link) {
            $link = Get-FirstMatch $block '<a[^>]+class="[^"]*item-link[^"]*"[^>]+href="([^"]+)"'
        }
        $link = ConvertTo-AbsoluteUrl $link

        $imageLink = Get-FirstMatch $block '<a[^>]+href="([^"]+)"[^>]+class="[^"]*js-product-item-image-link-private[^"]*"'
        if (-not $imageLink) {
            $imageLink = Get-FirstMatch $block '<a[^>]+class="[^"]*js-product-item-image-link-private[^"]*"[^>]+href="([^"]+)"'
        }
        $imageLink = ConvertTo-AbsoluteUrl $imageLink
        $name = Decode-Html (Get-FirstMatch $block '<div[^>]+class="[^"]*js-item-name[^"]*"[^>]*>([\s\S]*?)</div>')
        $price = Decode-Html (Get-FirstMatch $block '<span[^>]+class="[^"]*js-price-display[^"]*"[^>]*>([\s\S]*?)</span>')
        $srcset = Get-FirstMatch $block 'srcset="([^"]+)"'
        if (-not $srcset) {
            $srcset = Get-FirstMatch $block 'data-srcset="([^"]+)"'
        }
        $srcset = Decode-Html $srcset
        $image = Get-BestSrcFromSrcset $srcset

        if ($name -and ($link -or $imageLink)) {
            $products += [ordered]@{
                name = $name
                price = if ($price) { $price } else { "Consultar" }
                image = $image
                link = if ($link) { $link } else { $imageLink }
            }
        }
    }

    return $products
}

function Get-Products {
    if ((Get-Date) -lt $script:CacheExpiresAt -and $script:CacheProducts.Count -gt 0) {
        return [ordered]@{ products = @($script:CacheProducts); cached = $true; source = $StoreUrl }
    }

    $html = (Invoke-WebRequest -Uri $StoreUrl -UseBasicParsing).Content
    $products = Get-ProductsFromHtml $html
    $script:CacheProducts = $products
    $script:CacheExpiresAt = (Get-Date).AddMinutes(5)

    return [ordered]@{ products = @($products); cached = $false; source = $StoreUrl }
}

function Send-Bytes($Stream, $StatusCode, $Reason, $ContentType, [byte[]]$Bytes) {
    $header = "HTTP/1.1 $StatusCode $Reason`r`nContent-Type: $ContentType`r`nContent-Length: $($Bytes.Length)`r`nConnection: close`r`n`r`n"
    $headerBytes = [System.Text.Encoding]::ASCII.GetBytes($header)
    $Stream.Write($headerBytes, 0, $headerBytes.Length)
    $Stream.Write($Bytes, 0, $Bytes.Length)
}

function Send-Text($Stream, $StatusCode, $Reason, $ContentType, $Text) {
    $bytes = [System.Text.Encoding]::UTF8.GetBytes($Text)
    Send-Bytes $Stream $StatusCode $Reason $ContentType $bytes
}

function Get-ContentType($Path) {
    switch ([System.IO.Path]::GetExtension($Path).ToLowerInvariant()) {
        ".html" { "text/html; charset=utf-8" }
        ".css" { "text/css; charset=utf-8" }
        ".js" { "text/javascript; charset=utf-8" }
        ".json" { "application/json; charset=utf-8" }
        default { "application/octet-stream" }
    }
}

$listener = [System.Net.Sockets.TcpListener]::new([System.Net.IPAddress]::Loopback, $Port)
$listener.Start()
Write-Host "Product showcase running at http://localhost:$Port"

try {
    while ($true) {
        $client = $listener.AcceptTcpClient()
        $stream = $client.GetStream()

        try {
            $buffer = New-Object byte[] 8192
            $read = $stream.Read($buffer, 0, $buffer.Length)
            if ($read -le 0) {
                $client.Close()
                continue
            }

            $requestText = [System.Text.Encoding]::ASCII.GetString($buffer, 0, $read)
            $requestLine = ($requestText -split "`r?`n")[0]
            $parts = $requestLine -split " "
            $path = if ($parts.Count -gt 1) { ($parts[1] -split "\?")[0] } else { "/" }
            $path = [System.Uri]::UnescapeDataString($path)

            if ($path -eq "/api/products") {
                $json = Get-Products | ConvertTo-Json -Depth 8
                Send-Text $stream 200 "OK" "application/json; charset=utf-8" $json
                continue
            }

            $relativePath = if ($path -eq "/") { "index.html" } else { $path.TrimStart("/") }
            $relativePath = $relativePath -replace "/", [System.IO.Path]::DirectorySeparatorChar
            $fullPath = [System.IO.Path]::GetFullPath((Join-Path $Root $relativePath))

            if (-not $fullPath.StartsWith($Root)) {
                Send-Text $stream 403 "Forbidden" "text/plain; charset=utf-8" "Forbidden"
                continue
            }

            if (-not (Test-Path -LiteralPath $fullPath -PathType Leaf)) {
                Send-Text $stream 404 "Not Found" "text/plain; charset=utf-8" "Not found"
                continue
            }

            $bytes = [System.IO.File]::ReadAllBytes($fullPath)
            Send-Bytes $stream 200 "OK" (Get-ContentType $fullPath) $bytes
        } catch {
            $errorJson = @{ error = "No se pudieron obtener los productos."; detail = $_.Exception.Message } | ConvertTo-Json
            Send-Text $stream 502 "Bad Gateway" "application/json; charset=utf-8" $errorJson
        } finally {
            $stream.Close()
            $client.Close()
        }
    }
} finally {
    $listener.Stop()
}
