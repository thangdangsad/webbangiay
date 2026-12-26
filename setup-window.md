# Chạy SoleHouse trên Windows 10/11

Làm lần lượt từ **Bước 1 đến Bước 6**. Cách này dùng **WSL2** (Linux chạy bên trong Windows) và chỉ cần một lệnh `./dev.sh`.

Không muốn dùng WSL/Docker? Xem [Phụ lục: chạy bằng PowerShell](#phụ-lục-chạy-bằng-powershell-không-dùng-wsl-không-dùng-docker): cài PHP, MySQL, Memurai thẳng trên Windows rồi chạy `.\dev.cmd`.

**Yêu cầu máy:** Windows 10 22H2 trở lên hoặc Windows 11, RAM từ 8 GB (nên 16 GB), trống khoảng 15 GB, đã bật Virtualization (VT-x / SVM) trong BIOS.

Mỗi khối lệnh có ghi rõ gõ ở đâu:

- 🟦 **PowerShell**: cửa sổ PowerShell của Windows.
- 🟧 **Ubuntu**: cửa sổ "Ubuntu" mở từ Start Menu.

---

## Bước 1. Cài WSL2 và Ubuntu

🟦 **PowerShell** (chuột phải → *Run as administrator*):

```powershell
wsl --install -d Ubuntu-24.04
```

Khởi động lại máy. Mở **Ubuntu** từ Start Menu, đặt tên đăng nhập và mật khẩu (khi gõ mật khẩu màn hình không hiện gì, đó là bình thường).

Kiểm tra, 🟦 **PowerShell**:

```powershell
wsl -l -v
```

✅ Dòng `Ubuntu-24.04` có cột VERSION là `2`. Nếu là `1`, chạy `wsl --set-version Ubuntu-24.04 2`.

## Bước 2. Cài Docker Desktop

1. Tải và cài từ https://www.docker.com/products/docker-desktop/, chọn **Use WSL 2**.
2. Mở Docker Desktop → **Settings → Resources → WSL Integration** → bật cho **Ubuntu-24.04** → **Apply & restart**.

Kiểm tra, 🟧 **Ubuntu**:

```bash
docker run --rm hello-world
```

✅ Thấy dòng `Hello from Docker!`.

> Docker Desktop phải **đang chạy** (có biểu tượng cá voi ở góc phải thanh taskbar) mỗi khi chạy dự án.

## Bước 3. Cài Git, Python và Node.js

🟧 **Ubuntu**, chạy từng khối:

```bash
sudo apt update
sudo apt -y install git curl unzip python3 python3-pil
```

```bash
curl -o- https://raw.githubusercontent.com/nvm-sh/nvm/v0.40.1/install.sh | bash
```

**Đóng cửa sổ Ubuntu rồi mở lại**, sau đó:

```bash
nvm install 22
nvm alias default 22
```

Kiểm tra:

```bash
node -v
python3 -c "import PIL; print('Pillow OK')"
```

✅ `node -v` ra `v22...`, lệnh thứ hai ra `Pillow OK`.

Bạn **không cần** cài PHP, Composer hay MySQL. `dev.sh` chạy chúng bằng Docker.

## Bước 4. Tải code

🟧 **Ubuntu**:

```bash
cd ~
git clone https://github.com/thangdangsad/webbangiay.git
cd webbangiay
```

> Phải clone vào thư mục của Ubuntu (`~`). **Không** clone vào `C:\` hay `/mnt/c/...`, vì sẽ rất chậm và MySQL dễ lỗi quyền.

## Bước 5. Chạy

Bật Docker Desktop trước, rồi 🟧 **Ubuntu**:

```bash
cd ~/webbangiay
./dev.sh
```

Lần đầu lâu hơn (có thể trên 10 phút, tùy mạng và máy) vì phải tải image, cài thư viện, tạo ảnh và nhập sản phẩm. Các lần sau nhanh hơn nhiều.

✅ Xong khi thấy khung địa chỉ hiện ra. Để nguyên cửa sổ này, mở trình duyệt **trên Windows**:

| Trang | Địa chỉ | Tài khoản |
|---|---|---|
| Cửa hàng | http://localhost:3000 | `khach@solehouse.vn` / `Khach@123` |
| Quản trị | http://localhost:5173 | `admin@solehouse.vn` / `Admin@123` |

Luôn dùng `localhost`, không dùng `127.0.0.1` (sẽ không giữ được đăng nhập).

## Bước 6. Dùng hằng ngày

Tất cả gõ trong 🟧 **Ubuntu**, tại thư mục `~/webbangiay`:

| Muốn làm gì | Lệnh |
|---|---|
| Chạy dự án | `./dev.sh` |
| Dừng | **Ctrl + C** |
| Tắt luôn MySQL và Redis | `./dev.sh --stop` |
| Lấy code mới | `git pull` rồi `./dev.sh` |
| Xóa sạch database, nạp lại từ đầu | `./dev.sh --fresh` |
| Sửa code bằng VS Code | cài extension **WSL**, rồi gõ `code .` |

> **Sau `git pull` mà không thấy sản phẩm mới:** `dev.sh` không nhập lại khi database đã có sản phẩm. Chạy `./dev.sh --fresh`. Lệnh này **xóa hết đơn hàng và tài khoản** đang có trên máy bạn.

---

## Lỗi thường gặp

| Thông báo / hiện tượng | Cách xử lý |
|---|---|
| `Cannot connect to the Docker daemon` hoặc `docker: command not found` | Mở Docker Desktop, đợi chạy xong. Xem lại phần *WSL Integration* ở Bước 2. |
| `Thiếu 'node'` | Đóng rồi mở lại Ubuntu. Nếu vẫn lỗi, làm lại phần nvm ở Bước 3. |
| `Thiếu Pillow` | `sudo apt -y install python3-pil`, rồi chạy lại `./dev.sh`. |
| `Cổng 8000 đang bị chiếm` (hoặc 3000, 5173) | Tắt cửa sổ đang chạy dự án cũ. Tìm tiến trình: `ss -ltnp \| grep 8000`. |
| `Access denied for user 'shoe'` | `./dev.sh --reset-db` (**xóa toàn bộ database**). |
| `bad interpreter: ^M` | `sed -i 's/\r$//' dev.sh` |
| `./dev.sh: Permission denied` | `chmod +x dev.sh` |
| Cửa hàng không có sản phẩm hoặc ảnh | Xem `.logs/build-data.log` và `.logs/import-products.log`. |
| `API chưa lên sau 90s` (hoặc Storefront, Admin) | Xem file tương ứng trong `.logs/` (`api.log`, `storefront.log`, `admin.log`). |
| Build image PHP lỗi mạng | Chạy lại `./dev.sh`; xem `.logs/docker-build.log`. |
| Máy chậm, WSL ngốn RAM | Tạo file `C:\Users\<tên bạn>\.wslconfig` với hai dòng `[wsl2]` và `memory=6GB`, rồi chạy `wsl --shutdown`. |

---

## Phụ lục: chạy bằng PowerShell (không dùng WSL, không dùng Docker)

Mọi thứ cài thẳng trên Windows, chạy bằng `.\dev.cmd`. Các lệnh gõ trong 🟦 **PowerShell**.

### 0. Tắt Smart App Control (nếu đang bật)

```powershell
(Get-MpComputerStatus).SmartAppControlState
```

Nếu ra `On`: **Windows Security → App & browser control → Smart App Control settings → Off**. Khi bật, nó chặn DLL của PHP và bộ cài Memurai (lỗi `1603`). Tắt rồi không bật lại được nếu không cài lại Windows.

### 1. Cài phần mềm (một lần)

**Node.js 22, Git, Python 3**: cài từ trang chủ, rồi `py -m pip install pillow`.

**PHP 8.3 + Composer** (vào `C:\php`), dán cả khối:

```powershell
[Net.ServicePointManager]::SecurityProtocol = 'Tls12'; $ProgressPreference = 'SilentlyContinue'
$php = 'C:\php'
New-Item -ItemType Directory -Force $php | Out-Null
Invoke-WebRequest 'https://windows.php.net/downloads/releases/latest/php-8.3-nts-Win32-vs16-x64-latest.zip' -OutFile "$env:TEMP\php.zip"
Expand-Archive "$env:TEMP\php.zip" $php -Force
Copy-Item "$php\php.ini-development" "$php\php.ini" -Force
Add-Content "$php\php.ini" @"

extension_dir = "C:\php\ext"
extension=curl
extension=fileinfo
extension=gd
extension=intl
extension=mbstring
extension=openssl
extension=pdo_mysql
extension=zip
extension=sodium
"@
Invoke-WebRequest 'https://getcomposer.org/download/latest-stable/composer.phar' -OutFile "$php\composer.phar"
Set-Content "$php\composer.bat" '@php "%~dp0composer.phar" %*' -Encoding ascii
Get-ChildItem $php -Recurse | Unblock-File
[Environment]::SetEnvironmentVariable('Path', [Environment]::GetEnvironmentVariable('Path', 'User') + ";$php", 'User')
[Environment]::SetEnvironmentVariable('PHPRC', $php, 'User')
$env:Path += ";$php"; $env:PHPRC = $php
php --ini; php -m; composer -V
```

✅ `Loaded Configuration File` là `C:\php\php.ini`, `php -m` có `curl gd intl mbstring openssl pdo_mysql zip`. Báo thiếu `VCRUNTIME140.dll` thì cài https://aka.ms/vs/17/release/vc_redist.x64.exe.

**MySQL 8**: tải *MySQL Installer* tại https://dev.mysql.com/downloads/installer/ (bản 2 MB hay 300 MB đều được), chọn **Server only**, port **3306**, đặt mật khẩu root, để chạy như **Windows Service**. Cài MySQL 8.1+ bằng MSI thì sau đó chạy thêm **MySQL Configurator** để tạo service.

**Redis (Memurai)**, PowerShell admin:

```powershell
winget install Memurai.MemuraiDeveloper
memurai-cli ping
```

✅ In ra `PONG`.

### 2. Cấu hình `api\.env` (một lần)

```powershell
copy api\.env.example api\.env
```

Sửa các dòng sau cho khớp MySQL vừa cài (database `shoe` được `dev.cmd` tự tạo):

```
DB_HOST=127.0.0.1
DB_PORT=3306
DB_DATABASE=shoe
DB_USERNAME=root
DB_PASSWORD=<mật khẩu root MySQL>
REDIS_HOST=127.0.0.1
REDIS_PORT=6379
```

### 3. Chạy (mỗi lần dùng)

```powershell
.\dev.cmd            # cài composer/npm, migrate, seed, nạp sản phẩm (lần đầu) rồi chạy cả 5 tiến trình; Ctrl+C để dừng
.\dev.cmd -Fresh     # xóa sạch DB rồi migrate + seed lại
.\dev.cmd -ImportData  # sau khi crawl: backup → build.py → nạp sản phẩm → xóa cache (xem crawl-data.md)
.\dev.cmd -Demo       # demo cho mượt: build frontend (lần đầu 1–2 phút), ảnh không đi qua PHP, tắt debug
.\dev.cmd -Stop       # dừng tiến trình còn sót của lần chạy trước
.\dev.cmd -Restart    # dừng rồi chạy lại luôn (kết hợp được: -Restart -Demo)
```

Chế độ thường chạy Nuxt/Vite ở dạng dev (biên dịch theo yêu cầu) và ảnh đi qua `php artisan serve`, vốn trên Windows chỉ xử lý **một request mỗi lúc**, nên trang nhiều ảnh sẽ chậm. Khi demo hãy dùng `-Demo`; sửa code xong thì chạy lại `-Demo` để build lại.

Mở http://localhost:3000 (cửa hàng) và http://localhost:5173 (quản trị). MySQL và Memurai là service Windows, tự chạy khi bật máy.

### Lỗi thường gặp (PowerShell)

| Thông báo của `dev.cmd` | Cách xử lý |
|---|---|
| `Thiếu 'php'` / `Thiếu 'composer'` | Làm lại bước cài PHP; mở PowerShell **mới** để nhận PATH. |
| `PHP thiếu extension ... không nạp php.ini nào` | Chạy `[Environment]::SetEnvironmentVariable('PHPRC','C:\php','User')`, mở PowerShell mới. |
| `... has been blocked` khi chạy `php` | Smart App Control đang bật (bước 0), rồi `Get-ChildItem C:\php -Recurse \| Unblock-File`. |
| `Module "xxx" is already loaded` / `php.ini khai báo trùng` | Vô hại. Dọn bằng: `$ini='C:\php\php.ini'; $seen=@{}; (Get-Content $ini) \| % { if ($_ -match '^\s*extension\s*=\s*(\S+)') { if ($seen[$matches[1]]) { ";$_" } else { $seen[$matches[1]]=1; $_ } } else { $_ } } \| Set-Content $ini` |
| `MySQL chưa chạy ở 127.0.0.1:3306` | `services.msc` → `MySQL80`/`MySQL84` → Start; hoặc sửa `DB_PORT` cho đúng (`SHOW VARIABLES LIKE 'port';`). |
| `MySQL từ chối đăng nhập` | Sửa `DB_USERNAME`/`DB_PASSWORD` trong `api\.env`. |
| `Redis chưa chạy` | `Start-Service Memurai` (PowerShell admin). |
| `REDIS_HOST=redis là tên trong Docker` | Sửa `api\.env`: `REDIS_HOST=127.0.0.1`. |
| `Thiếu Pillow` | `py -m pip install pillow` rồi chạy lại. |
| `Cổng 8000/3000/5173 đang bị chiếm` | `.\dev.cmd -Stop` (dừng tiến trình còn sót của lần trước) hoặc `.\dev.cmd -Restart`. |
