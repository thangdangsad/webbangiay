# Nhập dữ liệu sản phẩm đã crawl

Nguồn: `Scraping/data/raw_shoes_*.csv` (giày: Biti's, Sneaker Buzz) + `raw_sports_*.csv` (đồ thể thao: Supersports, tạo bằng `python3 shoes_scraper.py --sports`) + `images_shoes/`.

```bash
pip install pillow                                   # chỉ cần Pillow
python3 build.py --src ../Scraping/data   # làm sạch + xử lý ảnh + sinh SQL
# (chỉ với DB cũ còn sản phẩm demo ảnh vẽ từ bản trước) xóa chúng:
mysql ... < 00_clear_demo_catalog.sql
mysql -uroot -p --default-character-set=utf8mb4 shoe < import_products.sql
php artisan cache:clear   # nếu dùng Meilisearch: php artisan search:reindex
```
Docker: `docker exec -i api-mysql-1 mysql -uroot -ppassword --default-character-set=utf8mb4 shoe < import_products.sql`

- `import_products.sql` chạy lại được nhiều lần (xóa và nhập lại sản phẩm id ≥ 1000, brand/màu/size/danh mục dùng "thêm nếu chưa có").
- Ảnh ghi vào `api/storage/app/public/products/{id}/` (WebP gốc ≤1600px + `_md` 800px + `_sm` 300px) — không commit, tạo lại bằng `build.py`.
- `out/cleaning_report.txt`: thống kê, dòng bị loại, bảng chuẩn hóa màu.
- `--stock N` đổi tồn kho giả định (mặc định 10); `--skip-images` chỉ sinh SQL.

## Tự động nhập khi chạy `./dev.sh`
Sau khi đã chạy `build.py` (có `import_products.sql` và ảnh trong `api/storage/app/public/products/1000...`), `./dev.sh` / `./dev.sh --fresh` tự nhập sản phẩm thật nếu DB chưa có (id ≥ 1000). Seeder **không** tạo sản phẩm demo hay ảnh vẽ bằng code: mọi ảnh trên web đều lấy từ `Scraping/data` (sản phẩm mẫu không ảnh chỉ được tạo khi chạy test tự động).
