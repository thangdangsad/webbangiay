# Chạy toàn bộ môi trường dev trên Windows (không cần WSL, không cần Docker) bằng một lệnh:  .\dev.cmd   (Ctrl+C để dừng tất cả)
#   API Laravel :8000 (+ queue + scheduler) → Storefront :3000 → Admin :5173
# Yêu cầu (cài thẳng trên Windows): PHP >= 8.3 + Composer, Node.js + npm, MySQL 8 (service), Redis (Memurai), Python + Pillow (ảnh sản phẩm).
# Tùy chọn:  .\dev.cmd -Fresh        xóa sạch DB rồi migrate + seed lại
#            .\dev.cmd -ImportData   sau khi crawl: backup DB → build.py (ảnh + SQL) → nạp sản phẩm → xóa cache, rồi thoát
#            .\dev.cmd -Demo         chạy mượt để demo: build Nuxt/Vite (production), ảnh qua server tĩnh Node :8001,
#                                    cache config/route Laravel, tắt debug. Lần đầu build mất 1–2 phút, các lần sau chỉ build khi code đổi.
#            .\dev.cmd -Stop         dừng mọi tiến trình của lần chạy trước (API, queue, scheduler, frontend, ảnh) rồi thoát
#            .\dev.cmd -Restart      như -Stop rồi chạy lại luôn (kết hợp được: .\dev.cmd -Restart -Demo)
param([switch]$Fresh, [switch]$ImportData, [switch]$Demo, [switch]$Stop, [switch]$Restart)

$ErrorActionPreference = 'Stop'
[Console]::OutputEncoding = [System.Text.Encoding]::UTF8
$Root = $PSScriptRoot
$Api  = Join-Path $Root 'api'
$Logs = Join-Path $Root '.logs'
New-Item -ItemType Directory -Force $Logs | Out-Null

# 0. Nạp lại biến môi trường: terminal (nhất là VS Code) giữ PATH/PHPRC cũ từ lúc mở → không thấy php/py/node/mysql vừa cài.
#    Lấy PATH mới nhất từ Windows (Machine + User), giữ phần của phiên hiện tại, thêm thư mục cài mặc định nếu có.
$pathParts = @([Environment]::GetEnvironmentVariable('Path', 'Machine'), [Environment]::GetEnvironmentVariable('Path', 'User'), $env:Path) -join ';' -split ';'
$defaultDirs = @('C:\php', "$env:ProgramFiles\nodejs", "$env:LOCALAPPDATA\Programs\Python\Launcher", "$env:APPDATA\Composer\vendor\bin", "$env:ProgramData\ComposerSetup\bin") +
  @(Get-ChildItem "$env:LOCALAPPDATA\Programs\Python\Python3*", "$env:ProgramFiles\Python3*", "$env:ProgramFiles\MySQL\MySQL Server *\bin", "$env:ProgramFiles\Memurai*" -Directory -ErrorAction SilentlyContinue | Sort-Object FullName -Descending | ForEach-Object FullName)
$env:Path = (($pathParts + ($defaultDirs | Where-Object { Test-Path $_ })) | Where-Object { $_ } | ForEach-Object { $_.TrimEnd('\') } | Select-Object -Unique) -join ';'
# Python luôn dùng UTF-8 (máy có bảng mã GBK/cp1252 sẽ lỗi khi in tiếng Việt)
$env:PYTHONUTF8 = '1'; $env:PYTHONIOENCODING = 'utf-8'
# PHPRC (thư mục chứa php.ini): lấy từ biến User/Machine; chưa đặt mà có C:\php\php.ini thì dùng luôn
if (-not $env:PHPRC) {
  $env:PHPRC = [Environment]::GetEnvironmentVariable('PHPRC', 'User')
  if (-not $env:PHPRC) { $env:PHPRC = [Environment]::GetEnvironmentVariable('PHPRC', 'Machine') }
  if (-not $env:PHPRC -and (Test-Path 'C:\php\php.ini')) { $env:PHPRC = 'C:\php' }
}
# php.ini của PHPRC chỉ khớp với php.exe cùng thư mục (DLL extension theo đúng phiên bản).
# Máy có nhiều bản PHP (winget, XAMPP, Laragon...) → ưu tiên php.exe nằm cạnh php.ini đó, tránh lỗi "Unable to initialize module".
foreach ($d in @($env:PHPRC, 'C:\php')) {
  if ($d -and (Test-Path (Join-Path $d 'php.exe'))) { $env:Path = "$($d.TrimEnd('\'));$env:Path"; break }
}

function Ok($m)   { Write-Host "✔ $m" -ForegroundColor Green }
function Info($m) { Write-Host "➜ $m" -ForegroundColor Cyan }
function Warn($m) { Write-Host "✘ $m" -ForegroundColor Red }
function Fail($m) { Warn $m; exit 1 }
function Need($c) { if (-not (Get-Command $c -ErrorAction SilentlyContinue)) { Fail "Thiếu '$c' — hãy cài trước." } }

# Chạy lệnh ngoài qua cmd, ghi log; trả về $true nếu exit code = 0
function Invoke-Logged($cmd, $dir, $log, [switch]$Append) {
  $redir = if ($Append) { '>>' } else { '>' }
  Push-Location $dir
  try { cmd /c "$cmd $redir `"$log`" 2>&1"; return ($LASTEXITCODE -eq 0) } finally { Pop-Location }
}
function Show-LogTail($name, $n = 8) {
  $f = Join-Path $Logs "$name.log"
  if (Test-Path $f) { Get-Content $f -Tail $n -ErrorAction SilentlyContinue | ForEach-Object { Write-Host "    │ $($_ -replace '\x1b\[[0-9;]*m', '')" -ForegroundColor DarkGray } }
}
function PortBusy($p) {
  $c = New-Object System.Net.Sockets.TcpClient
  try { $c.Connect('127.0.0.1', $p); return $true } catch { return $false } finally { $c.Dispose() }
}

# Dừng các tiến trình của lần chạy trước (cửa sổ bị đóng ngang, Ctrl+C không dọn hết...).
#   1) PID do chính dev.ps1 ghi lại (.logs\dev-pids.txt) — gồm cả queue/scheduler vốn không giữ cổng nào
#   2) tiến trình đang nghe cổng của dự án (8000, 3000, 5173, 8001) — phòng khi không có file PID
$PidFile = Join-Path $Logs 'dev-pids.txt'
function Stop-DevProcesses {
  $n = 0
  if (Test-Path $PidFile) {
    foreach ($id in Get-Content $PidFile) {
      # chỉ tắt nếu PID vẫn là cmd.exe do Spawn mở (PID có thể đã được Windows cấp lại cho chương trình khác)
      if ($id -match '^\d+$' -and (Get-Process -Id $id -ErrorAction SilentlyContinue).ProcessName -eq 'cmd') { cmd /c "taskkill /T /F /PID $id >nul 2>&1"; $n++ }
    }
    Remove-Item $PidFile -Force -ErrorAction SilentlyContinue
  }
  foreach ($port in 8000, 3000, 5173, 8001) {
    $owners = @(Get-NetTCPConnection -LocalPort $port -State Listen -ErrorAction SilentlyContinue | Select-Object -ExpandProperty OwningProcess -Unique)
    foreach ($id in $owners) {
      if ($id -gt 4) {
        $name = (Get-Process -Id $id -ErrorAction SilentlyContinue).ProcessName
        cmd /c "taskkill /T /F /PID $id >nul 2>&1"; $n++
        Info "Đã dừng $name (PID $id) đang chiếm cổng $port"
      }
    }
  }
  if ($n) { Start-Sleep 1; Ok "Đã dừng $n tiến trình của lần chạy trước" } else { Info 'Không có tiến trình nào của dự án đang chạy' }
}
if ($Stop) { Stop-DevProcesses; exit 0 }
if ($Restart) { Stop-DevProcesses }

# 1. Công cụ + extension PHP
Need php; Need composer
if (-not $ImportData) { Need node; Need npm }
# Lệnh ngoài in ra stderr (vd. PHP Warning) sẽ làm PowerShell 5.1 dừng script khi ErrorActionPreference=Stop → gọi qua cmd
function Get-NativeOutput($cmd) { @(cmd /c "$cmd 2>nul") }
$phpExe = (Get-Command php).Source
$phpDir = Split-Path $phpExe
# PHP in cảnh báo khởi động ra cả stdout lẫn stderr → chỉ lấy dòng kết quả cuối
$phpVer = Get-NativeOutput 'php -r "echo PHP_EOL, PHP_VERSION;"' | Select-Object -Last 1
Info "PHP $phpVer — $phpExe"
# Cảnh báo lúc khởi động PHP (extension hỏng / không khớp phiên bản) → hiện ra để biết mà sửa
$phpWarn = @(cmd /c 'php -m 2>&1') | Where-Object { $_ -match '^\s*(PHP )?(Warning|Fatal)|Unable to|blocked' } | ForEach-Object { ($_ -replace '^\s*PHP\s+', '' -replace '\s+', ' ').Trim() } | Select-Object -Unique
# "Module ... is already loaded" = extension khai báo 2 lần trong php.ini → vô hại, chỉ nhắc một dòng
$dupMods = @($phpWarn | Where-Object { $_ -match 'already loaded' })
$phpWarn = @($phpWarn | Where-Object { $_ -notmatch 'already loaded' })
if ($dupMods) { Info "php.ini khai báo trùng $($dupMods.Count) extension (vô hại). Dọn: xem mục 'Lỗi thường gặp' trong setup-window.md" }
if ($phpWarn) {
  $phpWarn | ForEach-Object { Warn $_.Trim() }
  Warn "PHP báo lỗi extension ở trên. Thường do php.ini ($env:PHPRC) thuộc bản PHP khác với $phpExe, hoặc DLL bị Windows chặn (chạy: Get-ChildItem $phpDir -Recurse | Unblock-File)."
}
$phpMods = Get-NativeOutput 'php -m' | ForEach-Object { $_.Trim().ToLower() }
$missing = @('openssl', 'curl', 'mbstring', 'fileinfo', 'pdo_mysql', 'gd', 'intl', 'zip') | Where-Object { $phpMods -notcontains $_ }
if ($missing) {
  $ini = Get-NativeOutput 'php -r "echo PHP_EOL, php_ini_loaded_file();"' | Select-Object -Last 1
  if (-not $ini) { Fail "PHP thiếu extension: $($missing -join ', '). PHP không nạp php.ini nào — tạo $phpDir\php.ini hoặc đặt biến môi trường PHPRC=$phpDir" }
  Fail "PHP thiếu extension: $($missing -join ', '). Bật 'extension=...' và đặt extension_dir tuyệt đối trong $ini"
}

# Tăng tốc PHP cho dev: php.ini-development để opcache.enable_cli=0 → mỗi request biên dịch lại toàn bộ Laravel
# (~0.5–1s/request trên Windows), mà server tích hợp trên Windows chỉ xử lý 1 request/lần (PHP_CLI_SERVER_WORKERS không hỗ trợ).
# Bật OPcache bằng file .ini bổ sung qua PHP_INI_SCAN_DIR: mọi tiến trình php con (kể cả `php -S` do artisan serve tạo) đều nhận,
# không cần sửa php.ini của người dùng.
$iniDir = Join-Path $Logs 'php-ini'
New-Item -ItemType Directory -Force $iniDir | Out-Null
$speedIni = @(
  'opcache.enable=1', 'opcache.enable_cli=1', 'opcache.validate_timestamps=1', 'opcache.revalidate_freq=0',
  'opcache.memory_consumption=256', 'opcache.max_accelerated_files=20000', 'realpath_cache_size=4096K', 'realpath_cache_ttl=600'
)
if ($phpMods -notcontains 'zend opcache') {
  if (Test-Path (Join-Path $phpDir 'ext\php_opcache.dll')) { $speedIni = @('zend_extension=opcache') + $speedIni }
  else { Info 'Không có php_opcache.dll → API chạy không có OPcache (chậm hơn)' }
}
Set-Content (Join-Path $iniDir 'zz-dev-speed.ini') $speedIni -Encoding ascii
$env:PHP_INI_SCAN_DIR = if ($env:PHP_INI_SCAN_DIR) { "$env:PHP_INI_SCAN_DIR;$iniDir" } else { $iniDir }

# 2. Đọc api/.env
$envFile = Join-Path $Api '.env'
if (-not (Test-Path $envFile)) { Copy-Item (Join-Path $Api '.env.example') $envFile; Info 'Đã tạo api/.env từ .env.example — kiểm tra DB_USERNAME/DB_PASSWORD cho khớp MySQL của bạn' }
function EnvGet($k, $def) {
  $line = Get-Content $envFile | Where-Object { $_ -match "^$k=" } | Select-Object -First 1
  if ($line) { $v = ($line -split '=', 2)[1].Trim().Trim('"') } else { $v = '' }
  if ($v -and $v -ne 'null') { $v } else { $def }
}
$DbHost = EnvGet 'DB_HOST' '127.0.0.1'; $DbPort = [int](EnvGet 'DB_PORT' '3306'); $DbName = EnvGet 'DB_DATABASE' 'shoe'
$DbUser = EnvGet 'DB_USERNAME' 'root';  $DbPass = EnvGet 'DB_PASSWORD' ''
$RedisHost = EnvGet 'REDIS_HOST' '127.0.0.1'; $RedisPort = [int](EnvGet 'REDIS_PORT' '6379')
$localHosts = @('127.0.0.1', 'localhost')

# 3. MySQL + Redis phải đang chạy (cài trên Windows)
if ($localHosts -contains $DbHost) {
  if (-not (PortBusy $DbPort)) { Fail "MySQL chưa chạy ở 127.0.0.1:$DbPort (theo api/.env). Bật service MySQL (services.msc → MySQL80/MySQL84 → Start) hoặc sửa DB_PORT." }
  Ok "MySQL đang chạy ở cổng $DbPort"
} else { Info "MySQL ở máy khác: ${DbHost}:$DbPort" }
if ($localHosts -contains $RedisHost) {
  if (-not (PortBusy $RedisPort)) { Fail "Redis chưa chạy ở 127.0.0.1:$RedisPort (theo api/.env). Cài/bật Memurai:  Start-Service Memurai" }
  Ok "Redis đang chạy ở cổng $RedisPort"
} elseif ($RedisHost -eq 'redis') {
  Fail "REDIS_HOST=redis là tên trong Docker — sửa api/.env thành REDIS_HOST=127.0.0.1"
} else { Info "Redis ở máy khác: ${RedisHost}:$RedisPort" }

# mysql.exe (đi kèm MySQL MSI / Laragon) — dùng để tạo DB, backup, nạp sản phẩm
$MysqlExe = Get-Command mysql -ErrorAction SilentlyContinue | Select-Object -ExpandProperty Source -First 1
if (-not $MysqlExe) { $MysqlExe = Get-ChildItem 'C:\Program Files\MySQL\*\bin\mysql.exe', 'C:\laragon\bin\mysql\*\bin\mysql.exe' -ErrorAction SilentlyContinue | Select-Object -ExpandProperty FullName -Last 1 }
$MysqlArgs = "-h$DbHost -P$DbPort -u$DbUser" + $(if ($DbPass) { " -p$DbPass" } else { '' })
function MysqlCmd($tool = 'mysql') { "`"$(Join-Path (Split-Path $MysqlExe) "$tool.exe")`" $MysqlArgs" }
function MysqlQuery($sql, $db = '') { (cmd /c "$(MysqlCmd) -N $db -e `"$sql`" 2>nul") -join '' }

if ($MysqlExe) {
  cmd /c "$(MysqlCmd) -e `"select 1`" >nul 2>&1"
  if ($LASTEXITCODE -ne 0) { Fail "MySQL từ chối đăng nhập user '$DbUser' — sửa DB_USERNAME/DB_PASSWORD trong api/.env cho đúng tài khoản MySQL." }
  cmd /c "$(MysqlCmd) -e `"CREATE DATABASE IF NOT EXISTS ``$DbName`` CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci`" >nul 2>&1"
} else {
  Info "Không tìm thấy mysql.exe — hãy chắc database '$DbName' đã được tạo"
}

# Sinh ảnh + SQL sản phẩm từ Scraping/data bằng build.py
$sqlImport = Join-Path $Root 'data-migration\import_products.sql'
function Build-ProductData {
  # "python" của Microsoft Store chỉ là lối tắt giả → thử chạy thật
  $py = $null
  # PATH chưa cập nhật (vd. terminal VS Code mở từ trước khi cài) → thêm thư mục cài mặc định
  $cands = @('py', 'python') + @(Get-ChildItem "$env:LOCALAPPDATA\Programs\Python\Python3*\python.exe", "$env:ProgramFiles\Python3*\python.exe" -ErrorAction SilentlyContinue | Sort-Object FullName -Descending | ForEach-Object { "`"$($_.FullName)`"" })
  foreach ($c in $cands) { cmd /c "$c -c `"import sys`" >nul 2>&1"; if ($LASTEXITCODE -eq 0) { $py = $c; break } }
  if (-not $py) { Warn 'Thiếu Python (lệnh python của Microsoft Store không dùng được) → cài Python từ python.org rồi mở PowerShell mới'; return $false }
  cmd /c "$py -c `"import PIL`" >nul 2>&1"
  if ($LASTEXITCODE -ne 0) { Warn "Thiếu Pillow → chạy '$py -m pip install pillow' rồi chạy lại"; return $false }
  Info 'Tạo ảnh + SQL sản phẩm từ Scraping\data (vài phút; log: .logs\build-data.log)...'
  if (Invoke-Logged "$py data-migration\build.py --src Scraping\data" $Root "$Logs\build-data.log") { Ok 'Đã tạo ảnh + import_products.sql'; return $true }
  Warn 'build.py lỗi, xem .logs\build-data.log'; return $false
}
function Import-ProductData {
  Info 'Nạp sản phẩm vào MySQL (import_products.sql)...'
  if (Invoke-Logged "$(MysqlCmd) --default-character-set=utf8mb4 $DbName < `"$sqlImport`"" $Api "$Logs\import-products.log") {
    Invoke-Logged 'php artisan cache:clear' $Api "$Logs\migrate.log" -Append | Out-Null
    Ok 'Đã nạp sản phẩm + xóa cache'; return $true
  }
  Warn 'Nạp sản phẩm lỗi, xem .logs\import-products.log'; return $false
}

# -ImportData: luồng sau khi crawl (không khởi động web)
if ($ImportData) {
  if (-not $MysqlExe) { Fail 'Cần mysql.exe (đi kèm MySQL) để nạp dữ liệu.' }
  $backup = Join-Path $Logs ("backup-{0:yyyy-MM-dd-HHmm}.sql" -f (Get-Date))
  Info "Backup database → $backup"
  if (-not (Invoke-Logged "$(MysqlCmd 'mysqldump') --no-tablespaces --default-character-set=utf8mb4 --result-file=`"$backup`" $DbName" $Root "$Logs\backup.log")) { Fail 'Backup lỗi, xem .logs\backup.log (chưa nạp gì cả)' }
  Ok 'Đã backup'
  if (-not (Build-ProductData)) { exit 1 }
  if (-not (Import-ProductData)) { exit 1 }
  Ok "Xong. Muốn quay lại dữ liệu cũ:  cmd /c '`"$MysqlExe`" $MysqlArgs $DbName < `"$backup`"'"
  exit 0
}

# 4. Cổng web còn trống
$ports = @(8000, 3000, 5173); if ($Demo) { $ports += 8001 }
foreach ($p in $ports) { if (PortBusy $p) { Fail "Cổng $p đang bị chiếm (có thể là dev.cmd cũ chưa tắt hết). Chạy:  .\dev.cmd -Stop   hoặc chạy lại luôn:  .\dev.cmd -Restart" } }

# 5. API: composer, key, storage, migrate, seed
if (-not (Test-Path "$Api\vendor")) {
  Info 'composer install (lần đầu, vài phút; log: .logs\composer.log)...'
  if (-not (Invoke-Logged 'composer install --no-interaction --ignore-platform-req=ext-pcntl --ignore-platform-req=ext-posix' $Api "$Logs\composer.log")) { Fail 'composer lỗi, xem .logs\composer.log' }
}
if (-not (EnvGet 'APP_KEY' '')) { Invoke-Logged 'php artisan key:generate --force' $Api "$Logs\migrate.log" | Out-Null }
if (-not (Test-Path "$Api\public\storage")) { Invoke-Logged 'php artisan storage:link' $Api "$Logs\migrate.log" -Append | Out-Null }

if ($Fresh) {
  Info 'migrate:fresh --seed...'
  if (-not (Invoke-Logged 'php artisan migrate:fresh --seed --force' $Api "$Logs\migrate.log")) { Fail 'migrate lỗi, xem .logs\migrate.log' }
} else {
  if (-not (Invoke-Logged 'php artisan migrate --force' $Api "$Logs\migrate.log")) {
    if (Select-String -Path "$Logs\migrate.log" -Pattern 'Access denied' -Quiet) { Fail 'MySQL từ chối user/mật khẩu trong api/.env — sửa DB_USERNAME/DB_PASSWORD.' }
    Fail 'migrate lỗi, xem .logs\migrate.log'
  }
  Push-Location $Api
  $roles = (Get-NativeOutput 'php artisan tinker --execute="echo \App\Modules\User\Models\Role::count();"') -join '' -replace '[^0-9]', ''
  Pop-Location
  if (-not $roles -or [int]$roles -eq 0) {
    Info 'DB trống → seed dữ liệu mẫu...'
    if (-not (Invoke-Logged 'php artisan db:seed --force' $Api "$Logs\migrate.log" -Append)) { Fail 'seed lỗi, xem .logs\migrate.log' }
  }
}

# 6. Sản phẩm thật: tự tạo ảnh (nếu thiếu) và nạp khi DB chưa có sản phẩm crawl (id >= 1000)
if (Test-Path $sqlImport) {
  $lastImg = (Select-String -Path $sqlImport -Pattern 'products/[0-9]+/[0-9a-f-]+\.webp' -AllMatches | Select-Object -Last 1).Matches | Select-Object -Last 1
  $imgPath = if ($lastImg) { Join-Path $Api "storage\app\public\$($lastImg.Value)" } else { $null }
  if ($imgPath -and -not (Test-Path $imgPath)) { Build-ProductData | Out-Null }
  if (-not $MysqlExe) { Info 'Không tìm thấy mysql.exe → bỏ qua nạp sản phẩm thật' }
  elseif ($imgPath -and (Test-Path $imgPath)) {
    $real = (MysqlQuery 'SELECT COUNT(*) FROM products WHERE id >= 1000' $DbName) -replace '[^0-9]', ''
    if (-not $real -or [int]$real -eq 0) { Import-ProductData | Out-Null }
  }
}
Ok 'Database sẵn sàng'

# 6b. Chế độ chạy của API
#   -Demo: tắt debug, ảnh lấy từ server tĩnh :8001 (không qua PHP), cache config/route/view → mỗi request nhẹ hơn.
#   Thường: xóa cache đó nếu còn từ lần demo trước (nếu không, URL ảnh vẫn trỏ :8001 dù server tĩnh không chạy).
if ($Demo) {
  $env:APP_DEBUG = 'false'; $env:LOG_LEVEL = 'warning'
  $env:PUBLIC_STORAGE_URL = 'http://127.0.0.1:8001/storage'
  Info 'Demo: cache cấu hình Laravel (php artisan optimize)...'
  if (-not (Invoke-Logged 'php artisan optimize' $Api "$Logs\optimize.log")) {
    Warn 'optimize lỗi (xem .logs\optimize.log) → chạy không cache'
    Invoke-Logged 'php artisan optimize:clear' $Api "$Logs\optimize.log" -Append | Out-Null
  }
} elseif (Test-Path "$Api\bootstrap\cache\config.php") {
  Info 'Xóa cache cấu hình còn từ lần chạy -Demo trước...'
  Invoke-Logged 'php artisan optimize:clear' $Api "$Logs\optimize.log" | Out-Null
}

# Build frontend khi code mới hơn bản build (chỉ dùng cho -Demo)
function Test-NeedsBuild($dir, $marker) {
  $m = Join-Path $dir $marker
  if (-not (Test-Path $m)) { return $true }
  $built = (Get-Item $m).LastWriteTime
  $skip = '\\(node_modules|\.output|\.nuxt|dist|\.git|tests?)\\'
  $newer = Get-ChildItem $dir -Recurse -File -ErrorAction SilentlyContinue |
    Where-Object { $_.FullName -notmatch $skip -and $_.LastWriteTime -gt $built } | Select-Object -First 1
  return [bool]$newer
}


# 7. Chạy nền các tiến trình
$procs = @()
Set-Content $PidFile @() -ErrorAction SilentlyContinue   # PID của lần chạy này (cho .\dev.cmd -Stop)
function Spawn($name, $dir, $cmd) {
  $log = Join-Path $Logs "$name.log"
  $p = Start-Process -FilePath 'cmd.exe' -ArgumentList '/c', "$cmd > `"$log`" 2>&1" -WorkingDirectory $dir -WindowStyle Hidden -PassThru
  $script:procs += [pscustomobject]@{ Name = $name; Proc = $p }
  Add-Content $PidFile $p.Id -ErrorAction SilentlyContinue
}

try {
  Info 'Khởi động API :8000 (+ queue, scheduler)...'
  Spawn 'api'      $Api 'php artisan serve --host=127.0.0.1 --port=8000'
  Spawn 'queue'    $Api 'php artisan queue:work --tries=3 --sleep=2'
  Spawn 'schedule' $Api 'php artisan schedule:work'

  foreach ($fe in 'storefront', 'admin-panel') {
    if (-not (Test-Path (Join-Path $Root "$fe\node_modules"))) {
      Info "npm install ($fe) (lần đầu, vài phút; log: .logs\npm-$fe.log)..."
      if (-not (Invoke-Logged 'npm install' (Join-Path $Root $fe) "$Logs\npm-$fe.log")) { throw "npm install lỗi ($fe), xem .logs\npm-$fe.log" }
    }
  }
  if ($Demo) {
    # Bản build production: không biên dịch theo yêu cầu như chế độ dev → chuyển trang, bấm nút nhanh hơn hẳn
    foreach ($b in @(@('storefront', '.output\server\index.mjs', 'npx nuxi build'), @('admin-panel', 'dist\index.html', 'npx vite build'))) {
      $dir = Join-Path $Root $b[0]
      if (Test-NeedsBuild $dir $b[1]) {
        Info "Build $($b[0]) (1–2 phút; log: .logs\build-$($b[0]).log)..."
        if (-not (Invoke-Logged $b[2] $dir "$Logs\build-$($b[0]).log")) { throw "Build $($b[0]) lỗi, xem .logs\build-$($b[0]).log" }
        Ok "Đã build $($b[0])"
      } else { Info "$($b[0]): bản build còn mới, bỏ qua build" }
    }
    Info 'Khởi động ảnh tĩnh :8001, Storefront :3000 và Admin :5173 (bản build)...'
    Spawn 'images' $Root 'node storage-server.mjs'
    $env:NITRO_PORT = '3000'
    Spawn 'storefront' (Join-Path $Root 'storefront')  'node .output\server\index.mjs'
    Spawn 'admin'      (Join-Path $Root 'admin-panel') 'npx vite preview --port 5173 --strictPort --host localhost'
  } else {
    Info 'Khởi động Storefront :3000 và Admin :5173...'
    Spawn 'storefront' (Join-Path $Root 'storefront')  'npx nuxt dev --port 3000'
    Spawn 'admin'      (Join-Path $Root 'admin-panel') 'npx vite --port 5173 --host localhost'
  }

  # 8. Chờ sẵn sàng — một dòng trạng thái cập nhật mỗi giây (thời gian, dịch vụ đã lên, dòng log mới nhất)
  $targets = @(
    # 127.0.0.1 thay vì localhost: Windows có thể phân giải localhost → ::1 (IPv6) trong khi API chỉ nghe IPv4
    [pscustomobject]@{ Name = 'API';        Url = 'http://127.0.0.1:8000/up'; Log = 'api';        Up = $false }
    [pscustomobject]@{ Name = 'Storefront'; Url = 'http://localhost:3000/';   Log = 'storefront'; Up = $false }
    [pscustomobject]@{ Name = 'Admin';      Url = 'http://localhost:5173/';   Log = 'admin';      Up = $false }
  )
  if ($Demo) { $targets += [pscustomobject]@{ Name = 'Ảnh'; Url = 'http://127.0.0.1:8001/storage/'; Log = 'images'; Up = $false } }
  function Test-Up($url) {
    # php artisan serve trên Windows xử lý từng request một → đang bận render trang đầu thì /up phải chờ
    try { Invoke-WebRequest $url -UseBasicParsing -TimeoutSec 5 | Out-Null; return $true }
    catch { return [bool]$_.Exception.Response }
  }
  $spin = '|/-\'; $limit = 240; $sw = [Diagnostics.Stopwatch]::StartNew()
  $width = [Math]::Max(40, $Host.UI.RawUI.WindowSize.Width - 1)
  while ($sw.Elapsed.TotalSeconds -lt $limit) {
    foreach ($t in $targets | Where-Object { -not $_.Up }) {
      if (Test-Up $t.Url) { $t.Up = $true; Write-Host ("`r" + ' ' * $width + "`r") -NoNewline; Ok ("{0} → {1}  ({2:0}s)" -f $t.Name, $t.Url, $sw.Elapsed.TotalSeconds) }
    }
    $pending = @($targets | Where-Object { -not $_.Up })
    if ($pending.Count -eq 0) { break }
    $cur = $pending[0]
    $last = ''
    $logFile = Join-Path $Logs "$($cur.Log).log"
    if (Test-Path $logFile) { $last = (Get-Content $logFile -Tail 1 -ErrorAction SilentlyContinue) -replace '\x1b\[[0-9;]*m', '' -replace '\s+', ' ' }
    $status = ($targets | ForEach-Object { if ($_.Up) { "$($_.Name) ✔" } else { "$($_.Name) …" } }) -join ' · '
    $line = "{0} {1:0}s  {2}  | {3}: {4}" -f $spin[[int]$sw.Elapsed.TotalSeconds % 4], $sw.Elapsed.TotalSeconds, $status, $cur.Log, $last
    if ($line.Length -gt $width) { $line = $line.Substring(0, $width) }
    Write-Host ("`r" + $line.PadRight($width)) -NoNewline -ForegroundColor DarkGray
    Start-Sleep 1
  }
  Write-Host ("`r" + ' ' * $width + "`r") -NoNewline
  foreach ($t in $targets | Where-Object { -not $_.Up }) { Write-Host "✘ $($t.Name) chưa lên sau ${limit}s — xem .logs\$($t.Log).log" -ForegroundColor Red; Show-LogTail $t.Log }

  # Đo tốc độ API (lần 1 làm nóng OPcache, lấy lần 2) → biết chậm do API hay do trình duyệt/Nuxt
  if ($targets[0].Up) {
    $ms = foreach ($i in 1..2) {
      $sw2 = [Diagnostics.Stopwatch]::StartNew()
      try { Invoke-WebRequest 'http://127.0.0.1:8000/api/v1/products?limit=12' -UseBasicParsing -TimeoutSec 30 | Out-Null } catch {}
      $sw2.ElapsedMilliseconds
    }
    $t2 = $ms[-1]
    if ($t2 -lt 500) { Ok "API /products trả lời trong $t2 ms" }
    else {
      Warn "API /products mất $t2 ms (chậm). Thử: thêm thư mục dự án vào Windows Security → Virus & threat protection → Exclusions; kiểm tra DB_HOST là MySQL trên máy (127.0.0.1) chứ không phải DB ở xa."
    }
  }

  Write-Host @"

  Storefront   http://localhost:3000
  Admin        http://localhost:5173   admin@solehouse.vn / Admin@123
  API          http://localhost:8000/api/v1
  Khách mẫu    khach@solehouse.vn / Khach@123
  Log          $Logs\*.log
  Chế độ       $(if ($Demo) { 'DEMO (bản build, ảnh tĩnh :8001) — sửa code thì chạy lại .\dev.cmd -Demo để build lại' } else { 'dev (sửa code tự cập nhật; demo cho mượt: .\dev.cmd -Demo)' })
  Nhấn Ctrl+C để dừng tất cả.

"@
  while ($true) {
    Start-Sleep 2
    foreach ($x in $procs) { if ($x.Proc.HasExited -and -not $x.Reported) { $x | Add-Member Reported $true; Write-Host "✘ '$($x.Name)' đã dừng — xem .logs\$($x.Name).log" -ForegroundColor Red; Show-LogTail $x.Name } }
  }
} catch {
  Write-Host "✘ $($_.Exception.Message)" -ForegroundColor Red
} finally {
  Write-Host ''; Info 'Đang dừng các tiến trình...'
  foreach ($x in $procs) { if (-not $x.Proc.HasExited) { cmd /c "taskkill /T /F /PID $($x.Proc.Id) >nul 2>&1" } }
  Remove-Item $PidFile -Force -ErrorAction SilentlyContinue
  Ok 'Đã dừng (MySQL và Memurai vẫn chạy nền như service Windows)'
}
