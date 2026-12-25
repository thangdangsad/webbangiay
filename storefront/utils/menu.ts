export interface MenuColumn { title: string; links: [string, string][] }
export interface Menu { label: string; to: string; columns: MenuColumn[] }

const cat = (slug: string) => `/danh-muc/${slug}`
const types = (title: string, links: [string, string][]): MenuColumn => ({ title, links: links.map(([n, slug]) => [n, cat(slug)]) })
const brands = (category: string, list: [string, string][], title = 'Thương hiệu'): MenuColumn =>
  ({ title, links: list.map(([n, slug]) => [n, `${cat(category)}?brand=${slug}`]) })

/** Menu xổ trên header. Slug danh mục/hãng khớp dữ liệu do data-migration/build.py sinh ra. */
export const menus: Menu[] = [
  { label: 'Giày', to: cat('sneaker'), columns: [
    types('Loại giày', [['Sneaker', 'sneaker'], ['Chạy bộ', 'chay-bo'], ['Giày thời trang', 'giay-thoi-trang'], ['Giày da', 'giay-da'], ['Sandal', 'sandal'], ['Dép', 'dep'], ['Giày tập đi', 'giay-tap-di']]),
    brands('sneaker', [["Biti's Hunter", 'biti-s-hunter'], ["Biti's", 'biti-s'], ['Nike', 'nike'], ['Columbia', 'columbia'], ['Vans', 'vans'], ['Converse', 'converse']], 'Sneaker theo hãng'),
  ] },
  { label: 'Giày đá banh', to: cat('giay-da-banh'), columns: [
    brands('giay-da-banh', [['Adidas', 'adidas'], ['Nike', 'nike'], ['Puma', 'puma'], ['Mizuno', 'mizuno']]),
    { title: 'Loại đinh', links: [['Sân cỏ nhân tạo', cat('san-co-nhan-tao')], ['Sân cỏ tự nhiên', cat('san-co-tu-nhien')], ['Giày trẻ em', `${cat('giay-da-banh')}?gender=kids`]] },
  ] },
  { label: 'Quần áo', to: cat('quan-ao'), columns: [
    types('Loại', [['Áo thun – Polo', 'ao-thun'], ['Áo khoác', 'ao-khoac'], ['Áo đá bóng', 'ao-da-bong'], ['Áo bra', 'ao-bra'], ['Quần thể thao', 'quan'], ['Váy – Đầm', 'vay-dam']]),
    brands('quan-ao', [['Adidas', 'adidas'], ['Under Armour', 'under-armour'], ['2XU', '2xu'], ['Columbia', 'columbia'], ['Nike', 'nike']]),
  ] },
  { label: 'Balo – Túi', to: cat('balo-tui'), columns: [
    types('Loại', [['Balo', 'balo'], ['Túi', 'tui']]),
    brands('balo-tui', [['Adidas', 'adidas'], ['Under Armour', 'under-armour'], ['Nike', 'nike'], ['Columbia', 'columbia']]),
  ] },
  { label: 'Đồ bơi', to: cat('do-boi'), columns: [
    types('Loại', [['Áo bơi', 'ao-boi'], ['Quần bơi', 'quan-boi'], ['Kính bơi', 'kinh-boi'], ['Nón bơi', 'non-boi']]),
    brands('do-boi', [['Speedo', 'speedo'], ['Nike Swim', 'nike-swim']]),
  ] },
  { label: 'Phụ kiện', to: cat('phu-kien'), columns: [
    types('Loại', [['Vớ – Tất', 'vo-tat'], ['Nón – Mũ', 'non-mu'], ['Găng tay – Bảo hộ', 'gang-tay-bao-ho'], ['Mắt kính', 'mat-kinh']]),
    brands('phu-kien', [['Buff', 'buff'], ['Under Armour', 'under-armour'], ['Adidas', 'adidas'], ['2XU', '2xu'], ['Columbia', 'columbia']]),
  ] },
  { label: 'Dụng cụ', to: cat('dung-cu-tap'), columns: [
    types('Tập luyện', [['Yoga', 'yoga'], ['Gym', 'gym'], ['Massage – Phục hồi', 'massage']]),
    types('Bóng – Vợt', [['Quả bóng', 'qua-bong'], ['Vợt', 'vot']]),
  ] },
]
