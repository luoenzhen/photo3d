# Runs the Photo3D page on this PC and passes its requests on to Meshy.
# Meshy refuses calls made directly from a web page, so the page needs this helper.
# Works with the PowerShell that comes with Windows. Keep this file plain ASCII.
param(
    [int]$Port = 8330,
    [string]$Api = 'https://api.meshy.ai',
    [switch]$NoBrowser
)
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Net.Http
[Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12

$address = "http://localhost:$Port/"
$client = New-Object System.Net.Http.HttpClient
$client.Timeout = [TimeSpan]::FromMinutes(5)

$files = @{
    '/'                              = @('index.html', 'text/html; charset=utf-8')
    '/sample.glb'                    = @('sample.glb', 'model/gltf-binary')
    '/vendor/model-viewer.min.js'    = @('vendor/model-viewer.min.js', 'text/javascript; charset=utf-8')
}

function Send-Bytes($response, [int]$status, [string]$type, [byte[]]$bytes) {
    $response.StatusCode = $status
    $response.ContentType = $type
    $response.Headers['Cache-Control'] = 'no-store'
    $response.ContentLength64 = $bytes.Length
    $response.OutputStream.Write($bytes, 0, $bytes.Length)
}

function Send-Message($response, [int]$status, [string]$message) {
    $json = @{ message = $message } | ConvertTo-Json -Compress
    Send-Bytes $response $status 'application/json' ([Text.Encoding]::UTF8.GetBytes($json))
}

# Calls Meshy with the key the page sent. The key is never stored or printed here.
function Invoke-Meshy([string]$method, [string]$path, [string]$authorization, $body) {
    $request = New-Object System.Net.Http.HttpRequestMessage ((New-Object System.Net.Http.HttpMethod $method), "$Api/openapi/v2/$path")
    [void]$request.Headers.TryAddWithoutValidation('Authorization', $authorization)
    if ($null -ne $body) {
        $request.Content = New-Object System.Net.Http.StreamContent $body
        $request.Content.Headers.ContentType = 'application/json'
    }
    $client.SendAsync($request).GetAwaiter().GetResult()
}

function Send-Reply($response, $reply) {
    $bytes = $reply.Content.ReadAsByteArrayAsync().GetAwaiter().GetResult()
    Send-Bytes $response ([int]$reply.StatusCode) 'application/json' $bytes
}

function Send-Model($response, [string]$id, [string]$authorization) {
    $reply = Invoke-Meshy 'GET' "tasks/$id" $authorization $null
    if (-not $reply.IsSuccessStatusCode) { Send-Reply $response $reply; return }
    $task = $reply.Content.ReadAsStringAsync().GetAwaiter().GetResult() | ConvertFrom-Json
    $link = $task.output.model_urls.glb
    if (-not $link) { Send-Message $response 404 'Meshy has no GLB file for this model.'; return }
    # This is a pre-signed link, so the API key must not be sent with it.
    $file = $client.GetAsync([string]$link).GetAwaiter().GetResult()
    if (-not $file.IsSuccessStatusCode) { Send-Message $response 502 'The 3D model could not be downloaded from Meshy.'; return }
    Send-Bytes $response 200 'model/gltf-binary' ($file.Content.ReadAsByteArrayAsync().GetAwaiter().GetResult())
}

function Invoke-Route($request, $response) {
    $route = "$($request.HttpMethod) $($request.Url.AbsolutePath)"
    $authorization = $request.Headers['Authorization']
    if ($request.HttpMethod -eq 'GET' -and $files.ContainsKey($request.Url.AbsolutePath)) {
        $name, $type = $files[$request.Url.AbsolutePath]
        Send-Bytes $response 200 $type ([IO.File]::ReadAllBytes((Join-Path $PSScriptRoot $name)))
    } elseif ($route -eq 'POST /api/image-to-3d') {
        Send-Reply $response (Invoke-Meshy 'POST' 'image-to-3d' $authorization $request.InputStream)
    } elseif ($route -match '^GET /api/tasks/([\w-]+)$') {
        Send-Reply $response (Invoke-Meshy 'GET' "tasks/$($Matches[1])" $authorization $null)
    } elseif ($route -match '^GET /api/tasks/([\w-]+)/model\.glb$') {
        Send-Model $response $Matches[1] $authorization
    } else {
        Send-Message $response 404 'Not found.'
    }
}

$listener = New-Object System.Net.HttpListener
$listener.Prefixes.Add($address)
try {
    $listener.Start()
} catch {
    Write-Host "Could not start at $address"
    Write-Host 'If Photo3D is already running in another window, use that one or close it first.'
    Write-Host $_.Exception.GetBaseException().Message
    exit 1
}

Write-Host "Photo3D is running at $address"
Write-Host 'Keep this window open while you use it. Close it to stop.'
if (-not $NoBrowser) { Start-Process $address }

while ($listener.IsListening) {
    $context = $listener.GetContext()
    try {
        Invoke-Route $context.Request $context.Response
    } catch {
        $problem = $_.Exception.GetBaseException().Message
        Write-Host "Request failed: $problem"
        try { Send-Message $context.Response 502 "Could not reach Meshy. $problem" } catch { }
    } finally {
        try { $context.Response.Close() } catch { }
    }
}
