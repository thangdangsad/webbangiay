@echo off
rem ==========================================================================
rem  Nap du lieu san pham (crawl) vao MySQL tren Windows - khong can Docker.
rem  Thong tin MySQL lay tu api\.env (DB_HOST, DB_PORT, DB_DATABASE, DB_USERNAME, DB_PASSWORD).
rem
rem  Cach dung (o thu muc goc du an, hoac double-click):
rem    import-data.cmd           backup DB -> build.py (anh + SQL) -> nap SQL -> xoa cache
rem    import-data.cmd nobuild   bo qua build.py, chi nap data-migration\import_products.sql co san
rem ==========================================================================
setlocal EnableExtensions DisableDelayedExpansion
chcp 65001 >nul
cd /d "%~dp0"

rem --- Nạp lại biến môi trường: terminal (nhất là VS Code) giữ PATH/PHPRC cũ từ lúc mở → không thấy python/php/mysql vừa cài ---
for /f "usebackq delims=" %%P in (`powershell -NoProfile -Command "[Environment]::GetEnvironmentVariable('Path','Machine') + ';' + [Environment]::GetEnvironmentVariable('Path','User')"`) do set "PATH=%%P;%PATH%"
for %%D in ("C:\php" "%LOCALAPPDATA%\Programs\Python\Launcher") do if exist "%%~D" set "PATH=%%~D;%PATH%"
for /d %%D in ("%LOCALAPPDATA%\Programs\Python\Python3*" "%ProgramFiles%\MySQL\MySQL Server *") do (
  if exist "%%~D\python.exe" call set "PATH=%%PATH%%;%%~D"
  if exist "%%~D\bin\mysql.exe" call set "PATH=%%PATH%%;%%~D\bin"
)
if not defined PHPRC for /f "usebackq delims=" %%P in (`powershell -NoProfile -Command "$v=[Environment]::GetEnvironmentVariable('PHPRC','User'); if(-not $v){$v=[Environment]::GetEnvironmentVariable('PHPRC','Machine')}; $v"`) do set "PHPRC=%%P"
if not defined PHPRC if exist "C:\php\php.ini" set "PHPRC=C:\php"

rem Python luôn dùng UTF-8 (máy có bảng mã GBK/cp1252 sẽ lỗi khi in tiếng Việt)
set "PYTHONUTF8=1"
set "PYTHONIOENCODING=utf-8"

set "ENVFILE=api\.env"
set "SQL=data-migration\import_products.sql"
set "CNF=%TEMP%\solehouse-mysql-%RANDOM%.cnf"
set "RC=1"
if not exist ".logs" mkdir ".logs"

if not exist "%ENVFILE%" (
  echo [X] Không thấy %ENVFILE% — copy api\.env.example thành api\.env rồi sửa DB_*.
  goto :end
)

rem --- Đọc api\.env; ghi thông tin đăng nhập vào file cấu hình tạm (mật khẩu không hiện trên dòng lệnh) ---
set "DB_HOST=127.0.0.1"
set "DB_PORT=3306"
set "DB_DATABASE=shoe"
set "DB_USERNAME=root"
> "%CNF%" echo [client]
for /f "usebackq eol=# tokens=1,* delims==" %%A in ("%ENVFILE%") do (
  if /i "%%A"=="DB_HOST"     (set "DB_HOST=%%~B"     & >> "%CNF%" echo host=%%~B)
  if /i "%%A"=="DB_PORT"     (set "DB_PORT=%%~B"     & >> "%CNF%" echo port=%%~B)
  if /i "%%A"=="DB_DATABASE" (set "DB_DATABASE=%%~B")
  if /i "%%A"=="DB_USERNAME" (set "DB_USERNAME=%%~B" & >> "%CNF%" echo user=%%~B)
  if /i "%%A"=="DB_PASSWORD" (>> "%CNF%" echo password="%%~B")
)
echo [i] MySQL: %DB_USERNAME%@%DB_HOST%:%DB_PORT%  database: %DB_DATABASE%

rem --- Tìm mysql.exe (PATH, MySQL MSI, Laragon) ---
set "MYSQL="
for /f "delims=" %%P in ('where mysql 2^>nul') do if not defined MYSQL set "MYSQL=%%P"
if not defined MYSQL for /d %%D in ("C:\Program Files\MySQL\MySQL Server *") do if exist "%%D\bin\mysql.exe" set "MYSQL=%%D\bin\mysql.exe"
if not defined MYSQL for /d %%D in ("C:\laragon\bin\mysql\*") do if exist "%%D\bin\mysql.exe" set "MYSQL=%%D\bin\mysql.exe"
if not defined MYSQL (
  echo [X] Không tìm thấy mysql.exe. Cài MySQL hoặc thêm thư mục bin của MySQL vào PATH.
  goto :end
)
for %%M in ("%MYSQL%") do set "MYSQLDUMP=%%~dpMmysqldump.exe"
echo [i] Dùng %MYSQL%

rem --- Kiểm tra đăng nhập, tạo database nếu chưa có ---
"%MYSQL%" --defaults-extra-file="%CNF%" -e "SELECT 1" >nul 2> ".logs\import-products.log"
if errorlevel 1 (
  echo [X] Không kết nối được MySQL — kiểm tra MySQL đã chạy và DB_* trong api\.env. Chi tiết: .logs\import-products.log
  goto :end
)
"%MYSQL%" --defaults-extra-file="%CNF%" -e "CREATE DATABASE IF NOT EXISTS `%DB_DATABASE%` CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci" 2>> ".logs\import-products.log"

rem --- 1. Backup ---
for /f %%T in ('powershell -NoProfile -Command "Get-Date -Format yyyyMMdd-HHmm"') do set "STAMP=%%T"
set "BACKUP=.logs\backup-%STAMP%.sql"
echo [..] Backup database → %BACKUP%
"%MYSQLDUMP%" --defaults-extra-file="%CNF%" --no-tablespaces --default-character-set=utf8mb4 --result-file="%BACKUP%" %DB_DATABASE% 2> ".logs\backup.log"
if errorlevel 1 (
  echo [X] Backup lỗi, chưa nạp gì cả. Chi tiết: .logs\backup.log
  goto :end
)
echo [OK] Đã backup

rem --- 2. build.py: làm sạch dữ liệu, tạo ảnh WebP, sinh import_products.sql ---
if /i "%~1"=="nobuild" (
  echo [i] Bỏ qua build.py ^(nobuild^)
) else (
  call :build || goto :end
)
if not exist "%SQL%" (
  echo [X] Không có %SQL% — chạy lại không kèm "nobuild" để tạo.
  goto :end
)

rem --- 3. Nạp SQL ---
echo [..] Nạp %SQL% vào %DB_DATABASE% ...
"%MYSQL%" --defaults-extra-file="%CNF%" --default-character-set=utf8mb4 %DB_DATABASE% < "%SQL%" 2>> ".logs\import-products.log"
if errorlevel 1 (
  echo [X] Nạp lỗi. Chi tiết: .logs\import-products.log
  echo     Khôi phục bản backup:  "%MYSQL%" -u%DB_USERNAME% -p -h%DB_HOST% -P%DB_PORT% %DB_DATABASE% ^< "%BACKUP%"
  goto :end
)
echo [OK] Đã nạp sản phẩm

rem --- 4. Xóa cache Laravel ---
where php >nul 2>&1 && (pushd api & php artisan cache:clear >nul 2>&1 & popd & echo [OK] Đã xóa cache)

echo.
echo Xong. Tải lại trang web để thấy sản phẩm mới.
echo Muốn quay lại dữ liệu cũ:  "%MYSQL%" -u%DB_USERNAME% -p -h%DB_HOST% -P%DB_PORT% %DB_DATABASE% ^< "%BACKUP%"
set "RC=0"
goto :end

:build
set "PY="
rem "python" của Microsoft Store chỉ là lối tắt giả → thử chạy thật thay vì chỉ "where"
py -c "import sys" >nul 2>&1 && set "PY=py"
if not defined PY python -c "import sys" >nul 2>&1 && set "PY=python"
rem PATH chưa cập nhật (vd. terminal VS Code mở từ trước khi cài) → tìm ở thư mục cài mặc định
if not defined PY for /d %%D in ("%LOCALAPPDATA%\Programs\Python\Python3*" "%ProgramFiles%\Python3*") do if exist "%%~D\python.exe" set "PY="%%~D\python.exe""
if not defined PY (
  echo [X] Thiếu Python. Cài Python rồi chạy: py -m pip install pillow
  exit /b 1
)
%PY% -c "import PIL" >nul 2>&1
if errorlevel 1 (
  echo [X] Thiếu Pillow → chạy: %PY% -m pip install pillow
  exit /b 1
)
echo [..] build.py: xử lý dữ liệu + ảnh ^(vài phút; log: .logs\build-data.log^) ...
%PY% data-migration\build.py --src Scraping\data > ".logs\build-data.log" 2>&1
if errorlevel 1 (
  echo [X] build.py lỗi. Chi tiết: .logs\build-data.log
  exit /b 1
)
echo [OK] Đã tạo ảnh + %SQL%
exit /b 0

:end
if exist "%CNF%" del /q "%CNF%" >nul 2>&1
rem Giữ cửa sổ khi chạy bằng double-click
echo %cmdcmdline% | find /i "%~nx0" >nul && pause
exit /b %RC%
