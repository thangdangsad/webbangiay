# Crawl dữ liệu và đưa vào SoleHouse

Hướng dẫn cho **Ubuntu** và **Windows**. Mọi lệnh gõ tại **thư mục gốc dự án** (`webbangiay`), trừ khi có `cd`.

## Luồng dữ liệu

```
shoes_scraper.py  →  Scraping/data/*.csv + ảnh gốc
      ↓
build.py          →  data-migration/import_products.sql + ảnh WebP (api/storage/app/public/products/)
      ↓
nạp SQL           →  database  →  web
```

Crawl xong dữ liệu **chưa** lên web. Phải làm đủ cả 3 bước.

| Nguồn | Lệnh crawl | File kết quả |
|---|---|---|
| Giày: Biti's, Crocs, Supersports, Sneaker Buzz | `shoes_scraper.py` | `Scraping/data/raw_shoes_<ngày>.csv` |
| Đồ thể thao mọi loại: Supersports | `shoes_scraper.py --sports` | `Scraping/data/raw_sports_<ngày>.csv` |

Ảnh gốc lưu ở `Scraping/data/images_shoes/<shop>/`. Ảnh đã tải rồi sẽ không tải lại.

## Đọc trước khi chạy

- **`build.py` chỉ lấy 1 file `raw_shoes_*.csv` mới nhất và 1 file `raw_sports_*.csv` mới nhất.** Nếu bạn crawl thử một phần (ví dụ chỉ một shop, hoặc `--max-pages 2`), file đó thành file mới nhất và khi nhập sẽ **mất hết sản phẩm không có trong đó**. Crawl thử xong thì xóa file CSV thử.
- **Crawl lại trong cùng một ngày sẽ ghi đè** file CSV của ngày đó.
- **Nhập lại dữ liệu sẽ xóa rồi tạo lại toàn bộ sản phẩm crawl** (id từ 1000). Những gì đã sửa trong admin cho các sản phẩm này (giá, tên, ảnh, tồn kho) sẽ mất, kèm theo giỏ hàng, đánh giá và danh sách yêu thích của chúng. Đơn hàng cũ có thể không còn liên kết đúng với sản phẩm. **Đã có dữ liệu thật thì phải backup trước.**

---

## Ubuntu (hoặc Windows dùng WSL)

Làm theo [`setup-window.md`](setup-window.md) nếu dùng WSL: mọi lệnh dưới đây gõ trong cửa sổ **Ubuntu**.

### Cài một lần

```bash
sudo apt update
sudo apt -y install python3 python3-requests python3-pil
```

Docker phải đang chạy và database đã được tạo (đã chạy `./dev.sh` ít nhất một lần).

### Bước 1. Crawl

```bash
cd Scraping
python3 shoes_scraper.py            # giày
python3 shoes_scraper.py --sports   # đồ thể thao
cd ..
```

### Bước 2. Xử lý ảnh và tạo file SQL

```bash
python3 data-migration/build.py --src Scraping/data
```

Xem thống kê và các dòng bị loại ở `data-migration/out/cleaning_report.txt`.

### Bước 3. Backup rồi nhập vào database

Để `./dev.sh` chạy ở một cửa sổ, mở cửa sổ khác:

```bash
mkdir -p .logs
# backup
docker exec api-mysql-1 sh -c 'exec mysqldump -uroot -p$MYSQL_ROOT_PASSWORD --no-tablespaces $MYSQL_DATABASE' > .logs/backup-$(date +%F-%H%M).sql
# nhập
docker exec -i api-mysql-1 sh -c 'exec mysql -uroot -p$MYSQL_ROOT_PASSWORD --default-character-set=utf8mb4 $MYSQL_DATABASE' < data-migration/import_products.sql
# xóa cache
docker exec shoe-api php artisan cache:clear
```

Mở http://localhost:3000 để kiểm tra.

> Dòng cảnh báo `Using a password on the command line interface can be insecure` là bình thường.
> Nếu máy bạn cài PHP sẵn (không có container `shoe-api`), dùng `cd api && php artisan cache:clear`.

---

## Windows (PowerShell, không dùng WSL)

Cần làm xong phần *Phụ lục: chạy bằng PowerShell* trong [`setup-window.md`](setup-window.md) trước.

### Cài một lần

```powershell
py -m pip install requests pillow
```

### Bước 1. Crawl

```powershell
cd Scraping
py shoes_scraper.py
py shoes_scraper.py --sports
cd ..
```

### Bước 2. Xử lý ảnh và tạo file SQL

```powershell
py data-migration\build.py --src Scraping\data
```

### Bước 3. Backup rồi nhập vào database

PowerShell không nạp file bằng `<` được, nên chép file vào container rồi mới chạy.

```powershell
cd api
docker compose up -d mysql redis

# backup
docker compose exec mysql sh -c 'exec mysqldump -uroot -p$MYSQL_ROOT_PASSWORD --no-tablespaces --result-file=/tmp/backup.sql $MYSQL_DATABASE'
docker compose cp mysql:/tmp/backup.sql ..\backup.sql

# nhập
docker compose cp ..\data-migration\import_products.sql mysql:/tmp/products.sql
docker compose exec mysql sh -c 'exec mysql -uroot -p$MYSQL_ROOT_PASSWORD --default-character-set=utf8mb4 $MYSQL_DATABASE -e ''source /tmp/products.sql'''

# xóa cache
php artisan cache:clear
cd ..
```

---

## Đưa dữ liệu mới sang máy khác

Ảnh WebP và database không nằm trong git. Cần commit dữ liệu nguồn và file SQL:

```bash
git add Scraping/data data-migration/import_products.sql data-migration/00_clear_demo_catalog.sql
git commit -m "data: crawl mới"
git push
```

Trên máy kia:

1. `git pull`
2. Chạy **Bước 2** (tạo ảnh) rồi **Bước 3** (nhập) ở trên.

`./dev.sh` chỉ tự nhập khi database **chưa có** sản phẩm crawl nào (ví dụ máy mới clone). Máy đã có dữ liệu thì phải tự chạy Bước 3.

> Repo đang để **public**, nên dữ liệu và ảnh crawl được ai cũng xem được.

## Lỗi thường gặp

| Hiện tượng | Cách xử lý |
|---|---|
| `No module named 'requests'` hoặc `'PIL'` | Làm lại phần *Cài một lần*. |
| `HTTP 429, cho ...s roi thu lai` | Shop đang giới hạn tốc độ. Scraper tự chờ và thử lại. |
| `No such container: api-mysql-1` | Chạy `docker ps` để xem tên container MySQL (phụ thuộc tên thư mục), hoặc chưa bật `./dev.sh`. |
| Web vẫn hiện dữ liệu cũ | Chạy lại lệnh xóa cache, hoặc đợi vài phút. |
| Nhập xong sản phẩm không có ảnh | Chạy lại Bước 2 trên chính máy đó. |
| Muốn quay lại dữ liệu trước khi nhập | Nạp file backup giống cách nhập ở Bước 3, thay tên file. |
