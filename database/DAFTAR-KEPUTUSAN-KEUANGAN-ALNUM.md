# Daftar Keputusan Keuangan ALNUM CENTER

Status: daftar kebijakan untuk implementasi. Keputusan yang belum ditetapkan tidak boleh diasumsikan oleh kode produksi.

## Keputusan yang sudah ditetapkan

| Topik | Keputusan | Status |
|---|---|---|
| Komisi ALNUM SHOP | Acuan awal 20% ALNUM / 80% mitra; dapat disesuaikan sesuai kesepakatan produk/mitra | Ditetapkan sebagai acuan |
| Komisi ALNUM NUTRITION | Acuan awal 20% ALNUM / 80% mitra; dapat disesuaikan sesuai kesepakatan produk/mitra | Ditetapkan sebagai acuan |
| Waktu pengakuan komisi cicilan Shop/Nutrition | Proporsional pada setiap cicilan yang berhasil diterima dan diverifikasi (opsi A) | Ditetapkan |
| Pendapatan platform dari transaksi mitra | Hanya bagian komisi ALNUM yang menjadi pendapatan ALNUM; bagian mitra dicatat sebagai hak mitra | Ditetapkan |
| Keamanan pembayaran | Browser tidak boleh menjadi sumber verifikasi pembayaran; verifikasi harus dilakukan di server tepercaya | Ketentuan teknis wajib |
| Data historis | Tidak boleh dihapus, ditimpa, atau diimpor ulang tanpa backup, rekonsiliasi, dan persetujuan | Ketentuan teknis wajib |

## Keputusan yang masih diperlukan

### 1. Pembagian pendapatan ALNUM KIDS
Perlu dipastikan apakah seluruh pembayaran program Kids menjadi pendapatan ALNUM sebelum biaya operasional/tutor, atau ada bagian pendapatan yang dihitung sebagai hak tutor/mitra. Honor tutor bulanan yang dibayar sebagai biaya operasional tidak otomatis sama dengan komisi transaksi.

### 2. Model pendapatan ALNUM DIGITAL
Perlu dibedakan antara:
- layanan yang dijual langsung oleh ALNUM (pendapatan layanan dan biaya terkait); dan
- transaksi yang dikerjakan mitra (pendapatan ALNUM hanya komisi/biaya layanan yang disepakati).

Tarif/rumus tiap layanan mitra harus tersimpan berdasarkan perjanjian yang berlaku saat transaksi.

### 3. Penyedia pembayaran
Belum ditentukan penyedia QRIS/payment gateway. Pemilihan harus mempertimbangkan biaya, pencairan ke rekening, dukungan webhook, verifikasi tanda tangan, sandbox, laporan settlement, dan dokumentasi API.

### 4. Sumber data utama saat migrasi
Sebelum backfill, pengelola perlu menyetujui sumber kebenaran untuk setiap jenis data: DB aplikasi, bukti penerimaan manual, laporan provider, atau dokumen settlement. Tidak semua sumber boleh saling menggantikan.

## Aturan implementasi

1. Jangan menebak atau mengisi keputusan yang masih kosong.
2. Simpan tanggal efektif, pihak yang menyetujui, unit, produk/layanan, dan versi tarif untuk setiap kesepakatan komisi.
3. Perubahan kebijakan berlaku ke depan kecuali ada persetujuan tertulis untuk koreksi historis.
4. Jangan mengubah data produksi atau menjalankan backfill sebelum keputusan, backup, rekonsiliasi, dan uji staging selesai.
5. Setiap laporan harus memisahkan omzet pesanan, pembayaran diterima, pendapatan ALNUM, hak mitra, biaya operasional, refund, dan pencairan.
