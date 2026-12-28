param([ValidateSet('start','test','key','stop')][string]$Action = 'start')

$ErrorActionPreference = 'Stop'
trap { Write-Host "$_" -ForegroundColor Red; if (-not [Console]::IsInputRedirected) { Read-Host 'กด Enter เพื่อปิด' | Out-Null }; exit 1 }
[Console]::OutputEncoding = [Text.Encoding]::UTF8
[Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
$env:Path = 'C:\Program Files\Docker\Docker\resources\bin;' + $env:Path
$compose = Join-Path $PSScriptRoot 'compose.yml'
$portFile = Join-Path $PSScriptRoot 'port.txt'
$port = if ($env:PANEL_PORT) { $env:PANEL_PORT } elseif (Test-Path $portFile) { "$(Get-Content $portFile -TotalCount 1)".Trim() } else { '8787' }
if ($port -notmatch '^\d{2,5}$') { throw 'port.txt ต้องมีแค่ตัวเลขพอร์ต เช่น 8790' }
$env:PANEL_PORT = $port
$base = "http://127.0.0.1:$port"
$modelUrl = if ($env:MODEL_URL) { $env:MODEL_URL } else { 'https://api.bananaspagetti.dev/v1' }
$modelUrlHere = $modelUrl.Replace('host.docker.internal', '127.0.0.1')

function Invoke-Docker { $ErrorActionPreference = 'Continue'; $out = $null | & docker @args 2>&1 | ForEach-Object { "$_" }; return @{ Ok = ($LASTEXITCODE -eq 0); Out = $out } }
function Invoke-Box { return Invoke-Docker compose -f $compose exec -T engine @args }
function Assert-Ok($r) { if (-not $r.Ok) { throw (($r.Out | Select-Object -Last 15) -join [Environment]::NewLine) } }

function Read-Secret([string]$Prompt) {
  if ([Console]::IsInputRedirected) { return [Console]::In.ReadLine() }
  $p = [Runtime.InteropServices.Marshal]::SecureStringToBSTR((Read-Host $Prompt -AsSecureString))
  try { [Runtime.InteropServices.Marshal]::PtrToStringBSTR($p) } finally { [Runtime.InteropServices.Marshal]::ZeroFreeBSTR($p) }
}

function Read-Line([string]$Prompt) {
  if ([Console]::IsInputRedirected) { Write-Host $Prompt; return [Console]::In.ReadLine() }
  return Read-Host $Prompt
}

function Invoke-Api([string]$Method, [string]$Path, $Body, [string]$Token) {
  $a = @{ Method = $Method; Uri = $base + $Path; Headers = @{}; TimeoutSec = 30; UseBasicParsing = $true }
  if ($Token) { $a.Headers.Authorization = "Bearer $Token" }
  if ($null -ne $Body) { $a.Body = [Text.Encoding]::UTF8.GetBytes(($Body | ConvertTo-Json -Depth 8 -Compress)); $a.ContentType = 'application/json' }
  Invoke-RestMethod @a
}

function Wait-Panel {
  for ($i = 0; $i -lt 180; $i++) {
    try { return Invoke-Api GET '/api/auth/status' $null $null } catch { Start-Sleep 1 }
  }
  throw 'ARTEX ไม่ตอบภายใน 3 นาที'
}

function Get-Login {
  $p = Read-Secret 'รหัสผ่าน ARTEX'
  try { return (Invoke-Api POST '/api/auth/login' @{ username = 'ARTEX'; password = $p } $null).token } catch {
    $code = 0
    if ($_.Exception.Response) { $code = [int]$_.Exception.Response.StatusCode }
    if ($code -eq 401) { throw 'รหัสผ่านไม่ถูก' }
    if ($code -eq 429) { throw 'ลองรหัสผิดหลายครั้งเกินไป รอสักพักแล้วลองใหม่' }
    throw "ล็อกอินไม่ได้ (รหัส $code)"
  }
}

function Read-Key {
  while ($true) {
    $key = "$(Read-Secret 'วาง AI key ของคุณ (ตอนวางจะไม่เห็นตัวอักษร)')".Trim()
    if (-not $key) { throw 'ยังไม่ได้ใส่ key' }
    try {
      $body = @{ model = 'local-main'; max_tokens = 16; messages = @(@{ role = 'user'; content = 'hi' }) } | ConvertTo-Json -Depth 5 -Compress
      Invoke-RestMethod -Method POST -Uri "$modelUrlHere/chat/completions" -Headers @{ Authorization = "Bearer $key" } -ContentType 'application/json' -Body $body -TimeoutSec 180 -UseBasicParsing | Out-Null
      return $key
    } catch {
      $code = 0
      if ($_.Exception.Response) { $code = [int]$_.Exception.Response.StatusCode }
      if ($code -eq 401) { Write-Host 'key ไม่ถูกหรือถูกปิด ลองใหม่'; if ([Console]::IsInputRedirected) { throw 'key ไม่ถูก' }; continue }
      if ($code -eq 429) { Write-Host 'key ใช้ได้ แต่ตอนนี้มีงานอื่นใช้อยู่'; return $key }
      throw "ต่อ AI ไม่ได้ (รหัส $code) เครื่องสมองอาจปิดอยู่ ลองใหม่ทีหลัง"
    }
  }
}

function Save-Key([string]$Token, [string]$Key) {
  Invoke-Api POST '/api/llm' @{ provider = 'openai'; model = 'local-main'; base_url = $modelUrl; api_key = $Key; context_window_k = 120 } $Token | Out-Null
  Invoke-Api POST '/api/llm/retry-policy' @{ connect = @{ attempts = 20; interval_ms = 6000 }; stream = @{ attempts = 5; interval_ms = 6000 }; intent = @{ attempts = 5; interval_ms = 20000 } } $Token | Out-Null
  Invoke-Api PUT '/api/settings' @{ traffic_capture = $true; agent_traffic_binding = $true; traffic_retention_days = 30; web_search_enabled = $false; workers = 1; task_concurrency_enabled = $true; task_concurrency_limit = 1 } $Token | Out-Null
  Assert-Ok (Invoke-Box touch /opt/artex/.keyset)
  Write-Host 'ตั้ง key แล้ว'
}

function Start-Box {
  if (-not (Get-Command docker -ErrorAction SilentlyContinue)) { throw 'ยังไม่มี Docker Desktop ติดตั้งจาก https://www.docker.com/products/docker-desktop/ แล้วเปิดใหม่' }
  if (-not (Invoke-Docker info).Ok) {
    Write-Host 'เปิด Docker Desktop ...'
    $desktop = Join-Path $env:ProgramFiles 'Docker\Docker\Docker Desktop.exe'
    if (-not (Test-Path $desktop)) { throw 'เปิด Docker Desktop เองก่อน แล้วลองใหม่' }
    Start-Process $desktop
    for ($i = 0; $i -lt 120 -and -not (Invoke-Docker info).Ok; $i++) { Start-Sleep 2 }
    if (-not (Invoke-Docker info).Ok) { throw 'Docker Desktop ไม่ขึ้นภายใน 4 นาที' }
  }
  Write-Host 'เปิดกล่อง ARTEX ...'
  $mine = (Invoke-Docker compose -f $compose ps -q --status running engine).Out
  if (-not $mine -and (Get-NetTCPConnection -LocalPort $port -State Listen -ErrorAction SilentlyContinue)) { throw "พอร์ต $port มีโปรแกรมอื่นใช้อยู่ สร้างไฟล์ port.txt ในโฟลเดอร์นี้ ใส่เลขอื่น เช่น 8790 แล้วลองใหม่" }
  Assert-Ok (Invoke-Docker compose -f $compose up -d)
  for ($i = 0; $i -lt 90 -and -not (Invoke-Box docker info).Ok; $i++) { Start-Sleep 1 }
  if ((Invoke-Box test -f /opt/artex/.installed).Ok) {
    Assert-Ok (Invoke-Box docker compose up -d --no-build)
  } else {
    Write-Host 'ครั้งแรก: สร้างโปรแกรมจากโค้ด ใช้เวลา 15-40 นาที ปิดหน้าต่างนี้ได้ เปิดใหม่จะทำต่อ'
    $log = Join-Path $PSScriptRoot 'install.log'
    $ErrorActionPreference = 'Continue'
    $null | & docker compose -f $compose exec -T engine sh /box/install.sh 2>&1 | ForEach-Object { "$_" } | Tee-Object -FilePath $log | ForEach-Object { if ($_ -match '^#\d+ \[(.+?)\]') { Write-Host "  $($Matches[1])" } }
    $code = $LASTEXITCODE
    $ErrorActionPreference = 'Stop'
    if ($code -ne 0) { throw "สร้างไม่สำเร็จ ส่งไฟล์นี้ให้เจ้าของชุด: $log" }
  }
}

switch ($Action) {
  'start' {
    Start-Box
    $s = Wait-Panel
    if (-not $s.initialized) {
      Write-Host ''
      Write-Host 'ตั้งรหัสผ่านหน้าเว็บ ARTEX ของคุณเอง (อย่างน้อย 12 ตัว)'
      while ($true) {
        $a = Read-Secret 'รหัสผ่านใหม่'
        $b = Read-Secret 'พิมพ์ซ้ำ'
        if ($a -ceq $b -and "$a".Length -ge 12 -and [Text.Encoding]::UTF8.GetByteCount("$a") -le 72) { break }
        Write-Host 'ไม่ตรงกัน สั้นไป หรือยาวไป (อังกฤษไม่เกิน 72 ตัว ไทยไม่เกิน 24 ตัว) ลองใหม่'
        if ([Console]::IsInputRedirected) { throw 'รหัสผ่านใช้ไม่ได้' }
      }
      $key = Read-Key
      $m = (Invoke-Box docker compose logs --no-log-prefix artex).Out | Select-String 'Setup token for the /setup page: *(\S+)' | Select-Object -Last 1
      if (-not $m) { throw 'หา setup token ไม่เจอ' }
      $token = (Invoke-Api POST '/api/auth/init' @{ password = $a; setup_token = $m.Matches[0].Groups[1].Value } $null).token
      Save-Key $token $key
      Write-Host 'ชื่อผู้ใช้หน้าเว็บคือ ARTEX'
    } elseif (-not (Invoke-Box test -f /opt/artex/.keyset).Ok) {
      Write-Host 'ยังไม่ได้ตั้ง key ให้เสร็จ'
      $token = Get-Login
      Save-Key $token (Read-Key)
    }
    if (-not [Console]::IsInputRedirected) { Start-Process $base }
    Write-Host "พร้อมใช้: $base"
  }
  'key' {
    Start-Box
    Wait-Panel | Out-Null
    $token = Get-Login
    Save-Key $token (Read-Key)
  }
  'test' {
    Start-Box
    Wait-Panel | Out-Null
    if (-not (Invoke-Box test -f /opt/artex/.keyset).Ok) { throw 'ยังไม่ได้ตั้ง key เปิด 1-start.cmd ก่อน' }
    $token = Get-Login
    $url = "$(Read-Line 'ลิงก์เว็บที่จะเทส (กด Enter เปล่า = ร้านจำลองในเครื่องคุณ)')".Trim()
    $note = ''
    if (-not $url) {
      $url = 'http://172.31.78.10:8080/'
      $note = 'Mock shop made for practice. Test account: demo / demo1234.'
    } else {
      if ($url -notmatch '^https?://') { $url = "https://$url" }
      $u = $null
      if (-not [Uri]::TryCreate($url, [UriKind]::Absolute, [ref]$u)) { throw 'ลิงก์ไม่ถูก' }
      if ($u.UserInfo) { throw 'อย่าใส่รหัสผ่านในลิงก์ เพราะจะถูกส่งไปเครื่องเจ้าของ key' }
      $h = $u.IdnHost
      if ($u.HostNameType -eq 'IPv4') {
        if ($h -match '^(0|10|127)\.|^192\.168\.|^169\.254\.|^172\.(1[6-9]|2\d|3[01])\.|^100\.(6[4-9]|[7-9]\d|1[01]\d|12[0-7])\.|^(22[4-9]|2[3-5]\d)\.') { throw 'เทสเครื่องในวงแลนไม่ได้ ใช้ได้เฉพาะเว็บที่เปิดจากเน็ต' }
      } elseif ($u.HostNameType -ne 'Dns' -or $h -notmatch '\.' -or $h -match '\.(local|localhost|internal|lan|test)$') { throw 'ใช้ได้เฉพาะชื่อเว็บที่เปิดจากเน็ต เช่น https://example.com' }
      $b = New-Object UriBuilder $u
      $b.Host = $h
      $b.Fragment = ''
      $url = $b.Uri.AbsoluteUri
      Write-Host "ขอบเขต: $h ทุกพอร์ต และโดเมนย่อยของชื่อนี้"
      $yes = Read-Line "$url เป็นเว็บของคุณเอง หรือเจ้าของอนุญาตเป็นลายลักษณ์อักษรแล้ว? พิมพ์ YES เพื่อยืนยัน"
      if ($yes -cne 'YES') { throw 'ยกเลิก ไม่ได้เทสอะไร' }
    }
    $u = [Uri]$url
    $isIp = $u.HostNameType -eq 'IPv4'
    $kind = if ($isIp) { 'exact_ip' } else { 'exact_domain' }
    $scope = if ($isIp) { 'ip' } else { 'subdomain' }
    $body = @{
      name = "test: $($u.Host)"
      description = "Authorised test of one system only: $url . Stay on this host and port. No denial of service, no data deletion. For word lists and many-value probes use ffuf, never a shell loop that starts curl once per value; keep every command under 60 seconds. $note"
      goal = "Target: $url only. Objective: find the security weaknesses of this system. Success: each weakness is proven by the exact request and the response that shows the harm."
      timeout_seconds = 3600
      turbo = $false
      target_gate = $true
      intercept_rules = @(@{ enabled = $true; action = 'allow'; kind = $kind; pattern = $u.Host; note = 'confirmed by the user' })
    }
    $t = Invoke-Api POST '/api/tasks' $body $token
    $id = if ($t.id) { $t.id } elseif ($t.task_id) { $t.task_id } else { $t.task.id }
    if (-not $id) { throw 'ARTEX ไม่ได้ให้เลขงานกลับมา' }
    try { Invoke-Api POST "/api/tasks/$id/scope" @{ kind = $scope; value = $u.Host; reason = 'confirmed by the user' } $token | Out-Null }
    catch { Invoke-Api POST "/api/tasks/$id/control" @{ action = 'pause' } $token | Out-Null; throw "ตั้งขอบเขตไม่ได้ หยุดงาน $id แล้ว" }
    Write-Host "เริ่มงาน $id เทส $url ไม่เกิน 1 ชั่วโมง ดูผลที่ $base"
    if (-not [Console]::IsInputRedirected) { Start-Process $base }
  }
  'stop' {
    Assert-Ok (Invoke-Docker compose -f $compose stop)
    Write-Host 'ปิด ARTEX แล้ว งานที่ยังไม่จบจะทำต่อเองตอนเปิดครั้งหน้า ถ้ายังไม่เกินเวลาของงาน'
  }
}
if (-not [Console]::IsInputRedirected) { Read-Host 'กด Enter เพื่อปิดหน้าต่าง' | Out-Null }
