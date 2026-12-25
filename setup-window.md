# Chạy SoleHouse trên Windows 10/11

Làm lần lượt từ **Bước 1 đến Bước 6**. Cách này dùng **WSL2** (Linux chạy bên trong Windows) và chỉ cần một lệnh `./dev.sh`.

Không muốn dùng WSL? Xem [Phụ lục: chạy bằng PowerShell](#phụ-lục-chạy-bằng-powershell-không-dùng-wsl).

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

## Phụ lục: chạy bằng PowerShell (không dùng WSL)

Cách này nhiều bước hơn và `dev.sh` không chạy được. Chỉ dùng khi không cài được WSL.

**Cài trước:**

- Docker Desktop và Git for Windows.
- Node.js 22.
- PHP 8.3 và Composer (dễ nhất là [Laragon](https://laragon.org/download/)). Trong `php.ini` bật `gd`, `pdo_mysql`, `mbstring`, `intl`, `zip`, `fileinfo`, `bcmath`. **Không** bật MySQL của Laragon.
- Python 3, sau đó `py -m pip install pillow`.

**Chuẩn bị (chỉ làm một lần)**, 🟦 **PowerShell**:

```powershell
cd C:\dev
git clone https://github.com/thangdangsad/webbangiay.git
cd webbangiay\api
copy .env.example .env
docker compose up -d mysql redis
# PHP trên Windows không có pcntl/posix nên phải bỏ qua khi cài
composer install --ignore-platform-req=ext-pcntl --ignore-platform-req=ext-posix
php artisan key:generate
php artisan storage:link
php artisan migrate --seed
```

**Tạo ảnh và nhập sản phẩm (một lần):**

```powershell
cd C:\dev\webbangiay
py data-migration\build.py --src Scraping\data
cd api
docker compose cp ..\data-migration\import_products.sql mysql:/tmp/products.sql
docker compose exec mysql mysql -uroot -ppassword --default-character-set=utf8mb4 shoe -e "source /tmp/products.sql"
php artisan cache:clear
```

**Chạy (mỗi lần dùng)**, mở 4 cửa sổ PowerShell:

```powershell
# Cửa sổ 1: API
cd C:\dev\webbangiay\api; docker compose up -d mysql redis; php artisan serve --port=8000

# Cửa sổ 2: hàng đợi (gửi email)
cd C:\dev\webbangiay\api; php artisan queue:work

# Cửa sổ 3: cửa hàng
cd C:\dev\webbangiay\storefront; npm install; npm run dev

# Cửa sổ 4: quản trị
cd C:\dev\webbangiay\admin-panel; npm install; npm run dev
```
