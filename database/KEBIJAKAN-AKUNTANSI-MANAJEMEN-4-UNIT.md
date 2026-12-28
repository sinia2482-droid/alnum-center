# Kebijakan Dasar Akuntansi Manajemen Empat Unit ALNUM CENTER

**Status: standar operasional yang direkomendasikan pengelola untuk rancangan sistem.** Berlaku sebagai dasar desain dan laporan internal; bukan pengganti penilaian akuntan/pajak dan belum mengubah transaksi historis atau database produksi.

## 1. Prinsip umum

ALNUM CENTER menggunakan pencatatan berbasis transaksi dan kas terverifikasi. Setiap laporan wajib memisahkan:
1. Nilai pesanan/omzet bruto.
2. Uang yang benar-benar diterima dan diverifikasi.
3. Pendapatan yang menjadi hak ALNUM.
4. Hak mitra/tutor/provider yang masih harus dibayarkan.
5. Biaya operasional dan biaya langsung.
6. Refund, pembatalan, koreksi, serta pencairan.

Jangan menyebut omzet atau total pembayaran pelanggan sebagai laba. Laba operasional internal dihitung dari pendapatan ALNUM dikurangi biaya yang relevan; kewajiban kepada mitra bukan pendapatan ALNUM.

## 2. ALNUM KIDS — program yang dikelola langsung

**Standar dasar:** pembayaran pendaftaran dan iuran siswa untuk kelas yang diselenggarakan langsung oleh ALNUM dicatat sebagai pendapatan bruto unit KIDS saat penerimaan telah diverifikasi. Honor tutor bulanan, konsumsi, bahan belajar, perlengkapan, dan biaya kelas dicatat terpisah sebagai beban operasional/biaya langsung.

- Honor tutor tetap tidak otomatis menjadi komisi atau persentase omzet.
- Pembayaran tutor dicatat sebagai beban ketika menjadi kewajiban sesuai kebijakan pembukuan dan bukti pembayaran; laporan kas tetap menunjukkan tanggal uang keluar.
- Jika kelas tertentu dikelola mitra dengan perjanjian bagi hasil, transaksi kelas tersebut harus ditandai sebagai model mitra dan bagian mitra dicatat sebagai kewajiban, bukan beban tutor tetap.
- Pendaftaran/iuran yang belum diterima hanya dicatat sebagai tagihan/piutang internal bila fitur tersebut diterapkan; jangan dihitung sebagai kas diterima.
- Diskon, beasiswa, pengembalian iuran, dan tunggakan harus punya status dan jejak audit tersendiri.

Model ini dipilih sebagai standar awal karena KIDS saat ini dikelola langsung dan tutor dibayar honor bulanan. Tarif sekolah/program dan honor yang sudah berjalan tidak diubah oleh dokumen ini.

## 3. ALNUM SHOP dan ALNUM NUTRITION

- Produk mitra: acuan komisi awal 20% untuk ALNUM dan 80% untuk mitra, kecuali kesepakatan produk/mitra menetapkan tarif lain.
- Komisi ALNUM diakui proporsional pada setiap cicilan yang benar-benar diterima dan diverifikasi. Setiap cicilan wajib memakai ID pembayaran unik; ID pesanan menjadi referensi induk, bukan kunci unik cicilan.
- Tarif dan nilai komisi order dibekukan pada saat transaksi disepakati. Perubahan tarif berlaku untuk transaksi baru.
- Produk milik ALNUM sendiri harus dipisahkan dari produk mitra; nilai penjualan bukan otomatis laba. Modal/HPP dan biaya penjualan dicatat terpisah.
- Refund/pembatalan membuat pembalikan tertaut ke transaksi asal; jangan menghapus jejak transaksi.

## 4. ALNUM DIGITAL

Pisahkan tiga model layanan:
1. **Jasa langsung ALNUM** (misalnya print, scan, pengetikan): nilai jasa yang diterima merupakan pendapatan jasa ALNUM. Kertas, tinta, perawatan, dan biaya langsung dicatat terpisah.
2. **Produk provider** (pulsa/paket data): catat nilai penjualan pelanggan, biaya/modal provider, dan margin/fee ALNUM secara terpisah. Jangan mengakui seluruh nilai top-up sebagai pendapatan bersih.
3. **Layanan mitra**: pendapatan ALNUM hanya komisi/biaya platform sesuai perjanjian; bagian mitra dicatat sebagai kewajiban.

Status "berhasil" pada tampilan aplikasi saja tidak cukup untuk pengakuan ledger bila tidak didukung bukti penerimaan yang dapat diverifikasi.

## 5. Standar event dan pengamanan

- Setiap penerimaan dana mempunyai ID pembayaran/event unik dan tertaut pada order/siswa/layanan.
- Satu event hanya boleh diproses sekali (idempotensi).
- Webhook harus diverifikasi di server; browser tidak boleh memutuskan pembayaran sukses untuk buku besar.
- Tarif, unit, penerima, nominal, dan mata uang dicocokkan dengan data server.
- Refund/koreksi dicatat sebagai reversal dengan alasan dan tautan ke sumber.
- Tidak boleh backfill atau mengubah data lama sebelum backup, pemetaan ID, rekonsiliasi, dan persetujuan.
- Laporan pusat harus dapat ditelusuri ke bukti transaksi dan ringkasan per unit/bulan.

## 6. Contoh pemisahan laporan KIDS

Jika penerimaan iuran/pendaftaran terverifikasi Rp1.000.000, honor tutor Rp400.000, konsumsi Rp100.000, dan bahan belajar Rp50.000:
- Pendapatan bruto KIDS: Rp1.000.000
- Total biaya yang dicatat: Rp550.000
- Sisa operasional sebelum biaya lain: Rp450.000

Contoh ini hanya ilustrasi cara penyajian, bukan angka aktual ALNUM.

## 7. Batas penerapan

Kebijakan ini menjadi baseline desain sistem dan laporan internal. Sebelum diterapkan ke laporan resmi, pajak, atau migrasi saldo awal, klasifikasi akun dan metode pengakuan perlu ditinjau akuntan sesuai bentuk badan usaha dan ketentuan yang berlaku. Implementasi produksi menunggu backup, uji staging, akses Supabase yang sah, dan pemeriksaan keamanan.
