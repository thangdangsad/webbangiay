<?php

use Carbon\Carbon;
use Illuminate\Database\Migrations\Migration;
use Illuminate\Support\Collection;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Hash;

/**
 * Dữ liệu demo cho dashboard: khách hàng + đơn hàng rải trong 90 ngày gần nhất, dùng biến thể sản phẩm thật.
 *
 * - Chỉ chạy khi DB đã có sản phẩm (đã nạp data crawl). Chưa có → bỏ qua; nạp xong chạy lại:
 *   php artisan migrate:refresh --path=database/migrations/2026_12_27_000006_seed_demo_customers_and_orders.php
 *
 * - Nhận diện dữ liệu demo: email khách *@demo.solehouse.vn, đơn có idempotency_key "demo-seed-*". down() xóa đúng phần này.
 * - Mã đơn SH-yymmdd-9xxx (dải 9000+) để không trùng mã đơn thật do OrderService sinh trong cùng ngày.
 * - Không trừ tồn kho (chỉ là lịch sử bán hàng), nhưng có cộng sold_count để mục "Bán chạy" có thứ tự.
 */
return new class extends Migration
{
    private const TZ = 'Asia/Ho_Chi_Minh';

    private const DAYS = 90;

    private const DEMO_DOMAIN = '@demo.solehouse.vn';

    private const KEY_PREFIX = 'demo-seed-';

    public function up(): void
    {
        if (app()->environment('testing') || DB::table('users')->where('email', 'like', '%'.self::DEMO_DOMAIN)->exists()) {
            return;
        }

        $variants = DB::table('product_variants as v')
            ->join('products as p', 'p.id', '=', 'v.product_id')
            ->join('colors as c', 'c.id', '=', 'v.color_id')
            ->join('sizes as s', 's.id', '=', 'v.size_id')
            ->where('p.status', 'active')->whereNull('p.deleted_at')->where('v.is_active', true)->where('v.price', '>', 0)
            ->select('v.id', 'v.product_id', 'v.sku', 'v.price', 'p.name', 'c.name as color', 's.label as size')
            ->get();
        if ($variants->isEmpty()) {
            return;
        }

        mt_srand(20261227);
        $images = DB::table('product_images')->whereIn('product_id', $variants->pluck('product_id')->unique())
            ->orderByDesc('is_primary')->orderBy('sort_order')->get(['product_id', 'path'])->unique('product_id')->pluck('path', 'product_id');

        // ~40 sản phẩm "hot" chiếm phần lớn đơn → biểu đồ top sản phẩm rõ ràng hơn
        $byProduct = $variants->groupBy('product_id');
        $ids = $byProduct->keys()->all();
        shuffle($ids);
        $productIds = collect($ids);
        $hot = $productIds->take(40)->values();

        $now = now(self::TZ);
        $customers = $this->createCustomers($now);

        $soldByProduct = [];
        $seqByDay = [];
        for ($daysAgo = self::DAYS - 1; $daysAgo >= 0; $daysAgo--) {
            $day = $now->copy()->subDays($daysAgo)->startOfDay();
            // tăng dần theo thời gian + cuối tuần đông hơn
            $base = 2 + (self::DAYS - $daysAgo) / 18;
            $count = (int) round($base * ($day->isWeekend() ? 1.5 : 1) + mt_rand(-1, 2));
            for ($n = 0; $n < max(1, $count); $n++) {
                $placed = $day->copy()->addHours(mt_rand(8, 22))->addMinutes(mt_rand(0, 59));
                if ($placed->gt($now)) {
                    $placed = $now->copy()->subMinutes(mt_rand(5, 300));
                }
                $placedUtc = $placed->copy()->utc()->toDateTimeString();
                $eligible = array_values(array_filter($customers, fn ($c) => $c['created_at'] <= $placedUtc));
                if (! $eligible) {
                    continue;
                }
                $customer = $eligible[array_rand($eligible)];
                $dayKey = $placed->format('ymd');
                $seqByDay[$dayKey] = ($seqByDay[$dayKey] ?? 0) + 1;

                $items = [];
                foreach (range(1, mt_rand(1, 100) <= 70 ? 1 : mt_rand(2, 3)) as $_) {
                    $pid = mt_rand(1, 100) <= 75 ? $hot->random() : $productIds->random();
                    $v = $byProduct[$pid]->random();
                    $qty = mt_rand(1, 100) <= 85 ? 1 : 2;
                    $items[] = ['variant' => $v, 'qty' => $qty];
                }
                $status = $this->pickStatus($daysAgo);
                $this->insertOrder($customer, $items, $images, $status, $placed, sprintf('SH-%s-%04d', $dayKey, 9000 + $seqByDay[$dayKey]));
                if ($status !== 'cancelled') {
                    foreach ($items as $it) {
                        $soldByProduct[$it['variant']->product_id] = ($soldByProduct[$it['variant']->product_id] ?? 0) + $it['qty'];
                    }
                }
            }
        }

        foreach ($soldByProduct as $pid => $qty) {
            DB::table('products')->where('id', $pid)->increment('sold_count', $qty);
        }
        $this->resummarize();
    }

    public function down(): void
    {
        $orderIds = DB::table('orders')->where('idempotency_key', 'like', self::KEY_PREFIX.'%')->pluck('id');
        $sold = DB::table('order_items as oi')->join('orders as o', 'o.id', '=', 'oi.order_id')
            ->whereIn('o.id', $orderIds)->where('o.status', '!=', 'cancelled')->whereNotNull('oi.product_id')
            ->selectRaw('oi.product_id, SUM(oi.qty) qty')->groupBy('oi.product_id')->pluck('qty', 'product_id');
        foreach ($sold as $pid => $qty) {
            DB::table('products')->where('id', $pid)->update(['sold_count' => DB::raw('GREATEST(CAST(sold_count AS SIGNED) - '.(int) $qty.', 0)')]);
        }
        foreach ($orderIds->chunk(500) as $chunk) {
            DB::table('orders')->whereIn('id', $chunk)->delete();
        }
        DB::table('users')->where('email', 'like', '%'.self::DEMO_DOMAIN)->delete();
        $this->resummarize();
    }

    /** @return array<int, array{id: int, full_name: string, email: string, phone: string, created_at: string, address: array<string, string>}> */
    private function createCustomers(Carbon $now): array
    {
        $last = ['Nguyễn', 'Trần', 'Lê', 'Phạm', 'Hoàng', 'Huỳnh', 'Phan', 'Vũ', 'Võ', 'Đặng', 'Bùi', 'Đỗ', 'Hồ', 'Ngô', 'Dương', 'Lý'];
        $middle = ['Văn', 'Thị', 'Minh', 'Thanh', 'Quốc', 'Ngọc', 'Hoàng', 'Gia', 'Đức', 'Thu', 'Anh', 'Hải'];
        $first = ['An', 'Bình', 'Châu', 'Dũng', 'Giang', 'Hà', 'Hải', 'Hiếu', 'Hùng', 'Huy', 'Khánh', 'Lan', 'Linh', 'Long', 'Mai', 'Nam', 'Ngân', 'Nhung', 'Phong', 'Phúc', 'Quân', 'Quỳnh', 'Sơn', 'Tâm', 'Thảo', 'Trang', 'Trung', 'Tú', 'Tuấn', 'Vy', 'Yến', 'Khoa'];
        $streets = ['Nguyễn Trãi', 'Lê Lợi', 'Trần Hưng Đạo', 'Hai Bà Trưng', 'Lý Thường Kiệt', 'Cách Mạng Tháng 8', 'Điện Biên Phủ', 'Võ Văn Tần', 'Nguyễn Huệ', 'Phan Đình Phùng'];
        $locations = $this->locations();
        $password = Hash::make('Khach@123');

        $customers = [];
        for ($i = 1; $i <= 120; $i++) {
            // khách đăng ký rải trong 100 ngày, nhiều hơn ở giai đoạn gần đây
            $created = $now->copy()->subDays($i <= 15 ? mt_rand(91, 100) : (int) floor(100 * (mt_rand(0, 1000) / 1000) ** 1.6))->setTime(mt_rand(7, 23), mt_rand(0, 59));
            if ($created->gt($now)) {
                $created = $now->copy()->subHours(mt_rand(1, 6));
            }
            $created = $created->utc();
            $name = $last[array_rand($last)].' '.$middle[array_rand($middle)].' '.$first[array_rand($first)];
            $phone = '09'.str_pad((string) (10000000 + $i * 7919 % 89999999), 8, '0', STR_PAD_LEFT);
            $loc = $locations[array_rand($locations)];
            $address = $loc + ['street' => mt_rand(1, 400).' '.$streets[array_rand($streets)]];
            $email = 'khach'.str_pad((string) $i, 3, '0', STR_PAD_LEFT).self::DEMO_DOMAIN;
            $id = DB::table('users')->insertGetId([
                'email' => $email, 'phone' => '+84'.substr($phone, 1), 'password_hash' => $password, 'full_name' => $name,
                'gender' => mt_rand(0, 1) ? 'male' : 'female', 'status' => 'active', 'email_verified_at' => $created,
                'created_at' => $created, 'updated_at' => $created,
            ]);
            DB::table('addresses')->insert([
                'user_id' => $id, 'receiver_name' => $name, 'phone' => $phone, 'province_code' => $address['province_code'],
                'district_code' => $address['district_code'], 'ward_code' => $address['ward_code'], 'street' => $address['street'],
                'is_default' => true, 'created_at' => $created, 'updated_at' => $created,
            ]);
            $customers[] = ['id' => $id, 'full_name' => $name, 'email' => $email, 'phone' => $phone, 'created_at' => $created->toDateTimeString(), 'address' => $address];
        }

        return $customers;
    }

    /** @return array<int, array{province_code: string, province_name: string, district_code: string, district_name: string, ward_code: string, ward_name: string}> */
    private function locations(): array
    {
        $path = database_path('data/locations.json');
        $provinces = is_file($path) ? json_decode(file_get_contents($path), true) : [];
        $out = [];
        foreach ($provinces as $p) {
            // khách tập trung ở Hà Nội, TP.HCM, Đà Nẵng, Hải Phòng, Cần Thơ
            $weight = in_array($p['code'], ['01', '79'], true) ? 6 : (in_array($p['code'], ['48', '31', '92'], true) ? 2 : 0);
            if ($weight === 0 && mt_rand(1, 100) > 30) {
                continue;
            }
            // bỏ huyện không có xã (huyện đảo...) — array_rand() lỗi với mảng rỗng
            $districts = array_values(array_filter($p['districts'] ?? [], fn ($d) => ! empty($d['wards'])));
            if (! $districts) {
                continue;
            }
            foreach (range(1, max(1, $weight)) as $_) {
                $d = $districts[array_rand($districts)];
                $w = $d['wards'][array_rand($d['wards'])];
                if ($w) {
                    $out[] = ['province_code' => $p['code'], 'province_name' => $p['name'], 'district_code' => $d['code'], 'district_name' => $d['name'], 'ward_code' => $w['code'], 'ward_name' => $w['name']];
                }
            }
        }

        return $out ?: [['province_code' => '79', 'province_name' => 'Thành phố Hồ Chí Minh', 'district_code' => '760', 'district_name' => 'Quận 1', 'ward_code' => '26734', 'ward_name' => 'Phường Tân Định']];
    }

    /** Đơn cũ phần lớn đã hoàn thành; đơn vài ngày gần đây còn đang xử lý. */
    private function pickStatus(int $daysAgo): string
    {
        $r = mt_rand(1, 100);
        if ($daysAgo >= 7) {
            return $r <= 88 ? 'completed' : 'cancelled';
        }
        if ($daysAgo >= 3) {
            return $r <= 55 ? 'completed' : ($r <= 85 ? 'shipping' : ($r <= 93 ? 'packing' : 'cancelled'));
        }

        return $r <= 40 ? 'pending' : ($r <= 65 ? 'confirmed' : ($r <= 85 ? 'packing' : ($r <= 95 ? 'shipping' : 'cancelled')));
    }

    /**
     * @param  array{id: int, full_name: string, email: string, phone: string, address: array<string, string>}  $customer
     * @param  array<int, array{variant: object, qty: int}>  $items
     */
    private function insertOrder(array $customer, array $items, Collection $images, string $status, Carbon $placed, string $code): void
    {
        $subtotal = array_sum(array_map(fn ($it) => $it['variant']->price * $it['qty'], $items));
        $shipping = $subtotal >= 1000000 ? 0 : 30000;
        $method = mt_rand(1, 100) <= 72 ? 'cod' : 'momo';
        $paid = $status === 'completed' || ($method === 'momo' && $status !== 'cancelled');
        $placedUtc = $placed->copy()->utc();
        $doneAt = $placedUtc->copy()->addDays(mt_rand(2, 5));
        if ($doneAt->gt(now())) {
            $doneAt = now();
        }

        $orderId = DB::table('orders')->insertGetId([
            'code' => $code, 'user_id' => $customer['id'], 'customer_name' => $customer['full_name'], 'phone' => $customer['phone'],
            'email' => $customer['email'], 'ship_address' => json_encode($customer['address'], JSON_UNESCAPED_UNICODE),
            'status' => $status, 'payment_status' => $paid ? 'paid' : 'unpaid', 'payment_method' => $method,
            'subtotal' => $subtotal, 'discount_total' => 0, 'shipping_fee' => $shipping, 'grand_total' => $subtotal + $shipping,
            'idempotency_key' => self::KEY_PREFIX.$code, 'placed_at' => $placedUtc,
            'cancelled_at' => $status === 'cancelled' ? $placedUtc->copy()->addHours(mt_rand(1, 20)) : null,
            'completed_at' => $status === 'completed' ? $doneAt : null,
            'created_at' => $placedUtc, 'updated_at' => $status === 'completed' ? $doneAt : $placedUtc,
        ]);

        DB::table('order_items')->insert(array_map(fn ($it) => [
            'order_id' => $orderId, 'variant_id' => $it['variant']->id, 'product_id' => $it['variant']->product_id,
            'product_name' => $it['variant']->name, 'sku' => $it['variant']->sku, 'color' => $it['variant']->color, 'size' => $it['variant']->size,
            'image_path' => $images[$it['variant']->product_id] ?? null, 'unit_price' => $it['variant']->price, 'qty' => $it['qty'],
            'line_total' => $it['variant']->price * $it['qty'],
        ], $items));

        $flow = ['pending', 'confirmed', 'packing', 'shipping', 'completed'];
        $history = [['order_id' => $orderId, 'from_status' => null, 'to_status' => 'pending', 'actor_type' => 'customer', 'actor_id' => $customer['id'], 'note' => null, 'created_at' => $placedUtc]];
        if ($status === 'cancelled') {
            $history[] = ['order_id' => $orderId, 'from_status' => 'pending', 'to_status' => 'cancelled', 'actor_type' => 'customer', 'actor_id' => $customer['id'], 'note' => 'Khách đổi ý', 'created_at' => $placedUtc->copy()->addHours(1)];
        } else {
            $steps = array_slice($flow, 1, array_search($status, $flow, true));
            foreach ($steps as $k => $to) {
                $history[] = ['order_id' => $orderId, 'from_status' => $flow[$k], 'to_status' => $to, 'actor_type' => 'staff', 'actor_id' => null, 'note' => null,
                    'created_at' => $to === 'completed' ? $doneAt : $placedUtc->copy()->addHours(($k + 1) * mt_rand(3, 14))];
            }
        }
        DB::table('order_status_history')->insert($history);

        DB::table('payments')->insert([
            'order_id' => $orderId, 'method' => $method, 'amount' => $subtotal + $shipping,
            'status' => $paid ? 'paid' : ($status === 'cancelled' ? 'failed' : 'pending'), 'provider' => $method === 'momo' ? 'momo' : null,
            'paid_at' => $paid ? ($method === 'momo' ? $placedUtc->copy()->addMinutes(2) : $doneAt) : null,
            'created_at' => $placedUtc, 'updated_at' => $placedUtc,
        ]);
    }

    /** Tính lại bảng tổng hợp doanh thu theo ngày (dashboard đọc bảng này cho các ngày đã qua). */
    private function resummarize(): void
    {
        $from = now(self::TZ)->subDays(self::DAYS + 10)->startOfDay()->utc();
        DB::table('daily_sales_summary')->where('date', '>=', $from->copy()->setTimezone(self::TZ)->toDateString())->delete();
        $rows = DB::table('orders')->where('placed_at', '>=', $from)
            ->selectRaw("DATE(CONVERT_TZ(placed_at,'+00:00','+07:00')) d, SUM(status != 'cancelled') orders, SUM(CASE WHEN status != 'cancelled' THEN grand_total ELSE 0 END) revenue, SUM(status = 'cancelled') cancelled")
            ->groupBy('d')->get();
        foreach ($rows as $r) {
            DB::table('daily_sales_summary')->insert(['date' => $r->d, 'orders' => (int) $r->orders, 'revenue' => (int) $r->revenue, 'cancelled' => (int) $r->cancelled, 'created_at' => now(), 'updated_at' => now()]);
        }
    }
};
