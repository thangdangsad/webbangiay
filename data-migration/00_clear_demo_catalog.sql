-- TÙY CHỌN: xóa các sản phẩm DEMO do seeder tạo (id < 1000). Chạy TRƯỚC import_products.sql nếu muốn chỉ còn dữ liệu thật.
-- Ảnh demo trong storage/app/public/products/1..16 không bị xóa bởi SQL (xóa tay nếu cần).
START TRANSACTION;
DELETE FROM inventory_movements WHERE variant_id IN (SELECT id FROM product_variants WHERE product_id < 1000);
CREATE TEMPORARY TABLE _demo_receipts AS SELECT DISTINCT i.stock_receipt_id AS id FROM stock_receipt_items i JOIN product_variants v ON v.id = i.variant_id WHERE v.product_id < 1000;
DELETE i FROM stock_receipt_items i JOIN product_variants v ON v.id = i.variant_id WHERE v.product_id < 1000;   -- không cascade
DELETE r FROM stock_receipts r JOIN _demo_receipts m ON m.id = r.id WHERE NOT EXISTS (SELECT 1 FROM stock_receipt_items i WHERE i.stock_receipt_id = r.id);
DROP TEMPORARY TABLE _demo_receipts;
DELETE FROM products WHERE id < 1000;   -- cascade: biến thể, ảnh, tồn kho, wishlist, đánh giá
COMMIT;
