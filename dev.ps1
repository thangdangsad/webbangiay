# Chạy toàn bộ môi trường dev trên Windows (không cần WSL) bằng một lệnh:  .\dev.cmd   (Ctrl+C để dừng tất cả)
#   API Laravel :8000 (+ queue + scheduler) → Storefront :3000 → Admin :5173
#   MySQL/Redis bằng Docker chỉ khởi động khi api/.env trỏ tới máy local (127.0.0.1 / localhost).
# Tùy chọn:  .\dev.cmd -Fresh     xóa sạch DB rồi migrate + seed lại
#            .\dev.cmd -Stop      dừng MySQL + Redis (Docker)
#            .\dev.cmd -ResetDb   XÓA dữ liệu MySQL Docker rồi tạo lại (sửa lỗi 'Access denied for user')
# Yêu cầu: PHP >= 8.3 + Composer, Node.js + npm; Docker Desktop nếu dùng MySQL/Redis local.
param([switch]$Fresh, [switch]$Stop, [switch]$ResetDb)

$ErrorActionPreference = 'Stop'
[Console]::OutputEncoding = [System.Text.Encoding]::UTF8
$Root = $PSScriptRoot
$Api  = Join-Path $Root 'api'
$Logs = Join-Path $Root '.logs'
New-Item -ItemType Directory -Force $Logs | Out-Null

function Ok($m)   { Write-Host "✔ $m" -ForegroundColor Green }
function Info($m) { Write-Host "➜ $m" -ForegroundColor Cyan }
function Fail($m) { Write-Host "✘ $m" -ForegroundColor Red; exit 1 }
function Need($c) { if (-not (Get-Command $c -ErrorAction SilentlyContinue)) { Fail "Thiếu '$c' — hãy cài trước." } }

# Chạy lệnh ngoài qua cmd, ghi log; trả về $true nếu exit code = 0
function Invoke-Logged($cmd, $dir, $log, [switch]$Append) {
  $redir = if ($Append) { '>>' } else { '>' }
  Push-Location $dir
  try { cmd /c "$cmd $redir `"$log`" 2>&1"; return ($LASTEXITCODE -eq 0) } finally { Pop-Location }
}

if ($Stop) { Push-Location $Api; docker compose down; Pop-Location; exit 0 }
if ($ResetDb) { $Fresh = $true }

Need php; Need composer; Need node; Need npm
$phpMods = (php -m 2>$null) | ForEach-Object { $_.Trim().ToLower() }
$missing = @('openssl', 'curl', 'mbstring', 'fileinfo', 'pdo_mysql', 'gd', 'intl', 'zip') | Where-Object { $phpMods -notcontains $_ }
if ($missing) {
  $ini = (php -r 'echo php_ini_loaded_file() ?: "(chưa có php.ini)";')
  Fail "PHP thiếu extension: $($missing -join ', '). Bật 'extension=...' và đặt extension_dir tuyệt đối trong $ini"
}

# 1. Đọc api/.env
$envFile = Join-Path $Api '.env'
if (-not (Test-Path $envFile)) { Copy-Item (Join-Path $Api '.env.example') $envFile; Info 'Đã tạo api/.env từ .env.example' }
function EnvGet($k, $def) {
  $line = Get-Content $envFile | Where-Object { $_ -match "^$k=" } | Select-Object -First 1
  if ($line) { $v = ($line -split '=', 2)[1].Trim().Trim('"') } else { $v = '' }
  if ($v) { $v } else { $def }
}
$localHosts = @('127.0.0.1', 'localhost', 'mysql', 'redis')
$DbHost = EnvGet 'DB_HOST' '127.0.0.1'; $DbName = EnvGet 'DB_DATABASE' 'shoe'
$DbUser = EnvGet 'DB_USERNAME' 'shoe'; $DbPass = EnvGet 'DB_PASSWORD' 'password'
$RedisHost = EnvGet 'REDIS_HOST' '127.0.0.1'
$DbPort = [int](EnvGet 'DB_PORT' '3306'); $RedisPort = [int](EnvGet 'REDIS_PORT' '6379')

# 2. Kiểm tra cổng
function PortBusy($p) {
  $c = New-Object System.Net.Sockets.TcpClient
  try { $c.Connect('127.0.0.1', $p); return $true } catch { return $false } finally { $c.Dispose() }
}
foreach ($p in 8000, 3000, 5173) { if (PortBusy $p) { Fail "Cổng $p đang bị chiếm — hãy tắt tiến trình đang chạy rồi chạy lại." } }

# MySQL/Redis local đã chạy sẵn (cài thẳng trên Windows: MySQL, Laragon, Memurai...) → không cần Docker cho phần đó
$LocalDb = ($localHosts -contains $DbHost) -and -not (PortBusy $DbPort)
$LocalRedis = ($localHosts -contains $RedisHost) -and -not (PortBusy $RedisPort)
if (($localHosts -contains $DbHost) -and -not $LocalDb) { Info "MySQL đã chạy sẵn ở cổng $DbPort → dùng luôn, không qua Docker" }
if (($localHosts -contains $RedisHost) -and -not $LocalRedis) { Info "Redis đã chạy sẵn ở cổng $RedisPort → dùng luôn, không qua Docker" }

# 3. Hạ tầng Docker (chỉ cho phần MySQL/Redis local chưa chạy)
$services = @(); if ($LocalDb) { $services += 'mysql' }; if ($LocalRedis) { $services += 'redis' }
if ($services.Count -gt 0) {
  if (-not (Get-Command docker -ErrorAction SilentlyContinue)) {
    if ($LocalDb) { Write-Host "✘ MySQL chưa chạy ở 127.0.0.1:$DbPort (theo api/.env). Hãy bật service MySQL (services.msc) hoặc sửa DB_PORT, hoặc cài Docker để script tự chạy MySQL." -ForegroundColor Red }
    if ($LocalRedis) { Write-Host "✘ Redis chưa chạy ở 127.0.0.1:$RedisPort (theo api/.env). Hãy bật Memurai (Start-Service Memurai) hoặc cài Docker." -ForegroundColor Red }
    exit 1
  }
  cmd /c "docker info >nul 2>&1"; if ($LASTEXITCODE -ne 0) { Fail 'Docker chưa chạy — hãy mở Docker Desktop rồi chạy lại.' }
  if ($ResetDb -and $LocalDb) {
    Info 'Reset MySQL: xóa volume dữ liệu...'
    Invoke-Logged 'docker compose down -v' $Api "$Logs\docker.log" | Out-Null
  }
  Info "Khởi động $($services -join ' + ') (Docker)..."
  if (-not (Invoke-Logged "docker compose up -d $($services -join ' ')" $Api "$Logs\docker.log")) { Fail 'docker compose lỗi, xem .logs\docker.log' }
  if ($LocalDb) {
    $ready = $false
    for ($i = 0; $i -lt 60; $i++) {
      Push-Location $Api; cmd /c "docker compose exec -T mysql mysqladmin ping -h127.0.0.1 -uroot -p$DbPass --silent >nul 2>&1"; $rc = $LASTEXITCODE; Pop-Location
      if ($rc -eq 0) { $ready = $true; break }; Start-Sleep 2
    }
    if (-not $ready) { Fail 'MySQL không sẵn sàng' }
    Push-Location $Api; cmd /c "docker compose exec -T mysql mysql -h127.0.0.1 -u$DbUser -p$DbPass $DbName -e `"select 1`" >nul 2>&1"; $rc = $LASTEXITCODE; Pop-Location
    if ($rc -ne 0) { Fail "MySQL từ chối user '$DbUser' (dữ liệu cũ tạo với thông tin khác). Chạy:  .\dev.cmd -ResetDb" }
  }
  Ok 'Hạ tầng Docker sẵn sàng'
} else {
  Info 'Không cần Docker'
}

# 4. API: composer, key, storage, migrate, seed
if (-not (Test-Path "$Api\vendor")) {
  Info 'composer install...'
  if (-not (Invoke-Logged 'composer install --no-interaction --ignore-platform-req=ext-pcntl --ignore-platform-req=ext-posix' $Api "$Logs\composer.log")) { Fail 'composer lỗi, xem .logs\composer.log' }
}
if (-not (EnvGet 'APP_KEY' '')) { Invoke-Logged 'php artisan key:generate --force' $Api "$Logs\migrate.log" | Out-Null }
if (-not (Test-Path "$Api\public\storage")) { Invoke-Logged 'php artisan storage:link' $Api "$Logs\migrate.log" -Append | Out-Null }

if ($Fresh) {
  Info 'migrate:fresh --seed...'
  if (-not (Invoke-Logged 'php artisan migrate:fresh --seed --force' $Api "$Logs\migrate.log")) { Fail 'migrate lỗi, xem .logs\migrate.log' }
} else {
  if (-not (Invoke-Logged 'php artisan migrate --force' $Api "$Logs\migrate.log")) {
    if (Select-String -Path "$Logs\migrate.log" -Pattern 'Access denied' -Quiet) { Fail 'MySQL từ chối user/mật khẩu trong api/.env. Nếu dùng MySQL Docker, chạy:  .\dev.cmd -ResetDb' }
    Fail 'migrate lỗi, xem .logs\migrate.log'
  }
  Push-Location $Api
  $roles = (php artisan tinker --execute='echo \App\Modules\User\Models\Role::count();' 2>$null) -join '' -replace '[^0-9]', ''
  Pop-Location
  if (-not $roles -or [int]$roles -eq 0) {
    Info 'DB trống → seed dữ liệu mẫu...'
    if (-not (Invoke-Logged 'php artisan db:seed --force' $Api "$Logs\migrate.log" -Append)) { Fail 'seed lỗi, xem .logs\migrate.log' }
  }
}

# 5. Dữ liệu sản phẩm thật (chỉ tự nhập khi dùng MySQL Docker local)
$sqlImport = Join-Path $Root 'data-migration\import_products.sql'
if (Test-Path $sqlImport) {
  $lastImg = (Select-String -Path $sqlImport -Pattern 'products/[0-9]+/[0-9a-f-]+\.webp' -AllMatches | Select-Object -Last 1).Matches | Select-Object -Last 1
  $imgPath = if ($lastImg) { Join-Path $Api "storage\app\public\$($lastImg.Value)" } else { $null }
  if ($imgPath -and -not (Test-Path $imgPath)) {
    $py = if (Get-Command py -ErrorAction SilentlyContinue) { 'py' } elseif (Get-Command python -ErrorAction SilentlyContinue) { 'python' } else { $null }
    if ($py) {
      cmd /c "$py -c `"import PIL`" >nul 2>&1"
      if ($LASTEXITCODE -eq 0) {
        Info 'Tạo ảnh sản phẩm từ Scraping/data (lần đầu, vài phút)...'
        if (Invoke-Logged "$py data-migration\build.py --src Scraping\data" $Root "$Logs\build-data.log") { Ok 'Đã tạo ảnh' } else { Write-Host '✘ Tạo ảnh lỗi, xem .logs\build-data.log' -ForegroundColor Red }
      } else { Write-Host "✘ Thiếu Pillow → chạy '$py -m pip install pillow' rồi chạy lại để có ảnh sản phẩm" -ForegroundColor Red }
    }
  }
  if ($LocalDb) {
    Push-Location $Api
    $real = (cmd /c "docker compose exec -T mysql mysql -uroot -p$DbPass -N $DbName -e `"SELECT COUNT(*) FROM products WHERE id >= 1000`" 2>nul") -join '' -replace '[^0-9]', ''
    Pop-Location
    if ((-not $real -or [int]$real -eq 0) -and $imgPath -and (Test-Path $imgPath)) {
      Info 'Nhập dữ liệu sản phẩm thật (import_products.sql)...'
      if (Invoke-Logged "docker compose exec -T mysql mysql -uroot -p$DbPass --default-character-set=utf8mb4 $DbName < `"$sqlImport`"" $Api "$Logs\import-products.log") { Ok 'Đã nhập sản phẩm' } else { Write-Host '✘ Nhập sản phẩm lỗi, xem .logs\import-products.log' -ForegroundColor Red }
    }
  }
}
Ok 'Database sẵn sàng'

# 6. Chạy nền các tiến trình
$procs = @()
function Spawn($name, $dir, $cmd) {
  $log = Join-Path $Logs "$name.log"
  $p = Start-Process -FilePath 'cmd.exe' -ArgumentList '/c', "$cmd > `"$log`" 2>&1" -WorkingDirectory $dir -WindowStyle Hidden -PassThru
  $script:procs += [pscustomobject]@{ Name = $name; Proc = $p }
}

try {
  Info 'Khởi động API :8000 (+ queue, scheduler)...'
  Spawn 'api'      $Api 'php artisan serve --host=127.0.0.1 --port=8000'
  Spawn 'queue'    $Api 'php artisan queue:work --tries=3 --sleep=2'
  Spawn 'schedule' $Api 'php artisan schedule:work'

  foreach ($fe in 'storefront', 'admin-panel') {
    if (-not (Test-Path (Join-Path $Root "$fe\node_modules"))) {
      Info "npm install ($fe)..."
      if (-not (Invoke-Logged 'npm install' (Join-Path $Root $fe) "$Logs\npm-$fe.log")) { throw "npm install lỗi ($fe), xem .logs\npm-$fe.log" }
    }
  }
  Info 'Khởi động Storefront :3000 và Admin :5173...'
  Spawn 'storefront' (Join-Path $Root 'storefront')  'npx nuxt dev --port 3000'
  Spawn 'admin'      (Join-Path $Root 'admin-panel') 'npx vite --port 5173 --host localhost'

  # 7. Chờ sẵn sàng
  foreach ($t in @(@('API', 'http://localhost:8000/up'), @('Storefront', 'http://localhost:3000/'), @('Admin', 'http://localhost:5173/'))) {
    $up = $false
    for ($i = 0; $i -lt 90; $i++) {
      try { Invoke-WebRequest $t[1] -UseBasicParsing -TimeoutSec 2 | Out-Null; $up = $true; break }
      catch { if ($_.Exception.Response) { $up = $true; break } }
      Start-Sleep 1
    }
    if ($up) { Ok "$($t[0]) → $($t[1])" } else { Write-Host "✘ $($t[0]) chưa lên sau 90s — xem .logs\" -ForegroundColor Red }
  }

  Write-Host @"

  Storefront   http://localhost:3000
  Admin        http://localhost:5173   admin@solehouse.vn / Admin@123
  API          http://localhost:8000/api/v1
  Khách mẫu    khach@solehouse.vn / Khach@123
  Log          $Logs\*.log
  Nhấn Ctrl+C để dừng tất cả.

"@
  while ($true) {
    Start-Sleep 2
    foreach ($x in $procs) { if ($x.Proc.HasExited -and -not $x.Reported) { $x | Add-Member Reported $true; Write-Host "✘ '$($x.Name)' đã dừng — xem .logs\$($x.Name).log" -ForegroundColor Red } }
  }
} catch {
  Write-Host "✘ $($_.Exception.Message)" -ForegroundColor Red
} finally {
  Write-Host ''; Info 'Đang dừng các tiến trình...'
  foreach ($x in $procs) { if (-not $x.Proc.HasExited) { cmd /c "taskkill /T /F /PID $($x.Proc.Id) >nul 2>&1" } }
  Ok 'Đã dừng (MySQL/Redis Docker vẫn chạy nền; dừng bằng .\dev.cmd -Stop)'
}
