# Audit Mapping Transaksi Lama ke Registry Pembayaran Pusat

**Status: hasil inspeksi kode pada branch feature/central-finance-readonly-panel.** Tidak ada data yang diubah. Audit ini bukan izin migrasi otomatis.

## 1. Struktur aktual yang ditemukan

Pada `admin.html`, objek `DB` dibaca dari localStorage dan disimpan kembali oleh `persist()`. Sumber utama yang relevan:

| Unit | Sumber order/pembayaran |
|---|---|
| KIDS | `DB.payments` |
| SHOP | `DB.shopOrders` + `DB.receipts` |
| DIGITAL | `DB.serviceOrders` + `DB.receipts` |
| NUTRITION | `DB.nutritionOrders` + `DB.receipts` |
| DIGITAL mitra | `DB.digitalPartnerTransactions` |

`DB.receipts` saat ini dibuat pada `receiveOrderPayment()` dengan properti `id`, `date`, `business` (nama tabel), `orderNo`, `customer`, `amount`, dan `method`. Receipt belum menyimpan `orderId`, provider payment ID, provider event ID, currency, status verifikasi, atau bukti verifikasi.

Order memiliki `id`, `no`, `total`, `paidAmount`, dan `paymentStatus`. Penerimaan pembayaran menambah `paidAmount`, menetapkan status Cicilan/Lunas, lalu menambahkan receipt. Nominal yang dimasukkan dibatasi dengan `Math.min(remaining, amount)`; kelebihan yang dimasukkan tidak disimpan sebagai pembayaran berlebih, melainkan dipotong ke sisa tagihan.

## 2. Risiko dan batas mapping

1. Receipt lama dapat dikenali berdasarkan `business + orderNo`, tetapi tidak mempunyai relasi foreign key langsung ke `order.id`.
2. `orderNo` adalah nomor tampilan. Sebelum dijadikan kunci migrasi, harus dibuktikan unik dalam masing-masing unit dan tidak berubah.
3. ID receipt dibuat oleh helper `id()` berbasis waktu + angka acak; bukan ID provider dan tidak membuktikan dana diterima.
4. Receipt manual tidak menyimpan status verifikasi. Catatan ini menunjukkan admin memasukkan pembayaran, bukan bukti independen bahwa dana sudah masuk.
5. `DB.payments` KIDS adalah array terpisah; struktur setiap objek perlu diprofilkan sebelum dipetakan ke registry.
6. `digitalPartnerTransactions` adalah sumber transaksi mitra terpisah dan tidak boleh digabung dengan `serviceOrders` tanpa aturan ID dan status yang jelas.
7. `buildReceiptHistory()` menghitung selisih antara `paidAmount` order dan total receipt berdasarkan `business + orderNo`. Jika selisih positif, ditampilkan sebagai catatan “Pembayaran pada pesanan”. Ini adalah mekanisme tampilan/rekonsiliasi, bukan receipt independen.
8. `syncPartnerCommission()` dipanggil ketika pembayaran dicatat dan status order berubah; laporan Nutrition yang diperiksa hanya menjumlah komisi mitra jika pesanan Selesai dan Lunas. Ini tidak sama dengan pengakuan komisi cicilan proporsional yang telah dipilih pengelola.

## 3. Aturan migrasi aman yang direkomendasikan

- Jangan mengirim semua `DB.receipts` langsung ke ledger sebagai pembayaran terverifikasi.
- Pertahankan data sumber tanpa perubahan dan buat salinan staging/read-only untuk rekonsiliasi.
- Bentuk kandidat relasi dengan `unit + orderNo`, lalu cocokkan juga pelanggan, tanggal, nominal, dan total order. Konflik atau lebih dari satu kandidat harus masuk antrean review.
- Simpan ID receipt lama sebagai `legacy_receipt_id`; buat ID migrasi baru yang deterministik di sisi server dan tandai `verification_source='manual_legacy_review'`.
- Pisahkan tiga status: tercatat di aplikasi, diverifikasi bukti oleh pengelola, dan cocok dengan penyedia pembayaran/mutasi. Jangan menyamakan ketiganya.
- Untuk data historis tanpa bukti, tampilkan sebagai “perlu verifikasi”, bukan sebagai pendapatan terkonfirmasi ledger.
- Jangan mengubah angka `paidAmount`, status order, data siswa, atau riwayat lama saat proses migrasi.

## 4. Perbaikan aplikasi sebelum integrasi

1. Saat pembayaran baru dicatat, buat receipt dengan `orderId` yang merujuk `o.id`, `paymentId` stabil, `unit`, `amount`, `currency='IDR'`, `verificationStatus='unverified'`, `createdAt`, dan actor admin.
2. Pisahkan aksi “catat penerimaan” dari aksi “verifikasi pembayaran”. Hanya langkah verifikasi yang sah yang boleh mengirim event ke Edge Function.
3. Jangan menganggap pilihan metode Tunai/Transfer/QRIS sebagai verifikasi.
4. Tolak nominal di atas sisa tagihan secara eksplisit; jangan memotong nominal diam-diam.
5. Perubahan status order tidak boleh memicu komisi pembayaran ulang. Ledger hanya bereaksi pada event payment ID unik yang sudah diverifikasi.
6. Komisi Shop/Nutrition dihitung dari snapshot order dan akumulasi penerimaan terverifikasi dengan penguncian database. Fungsi lama `alnum_record_commission` belum memenuhi aturan akumulasi ini.

## 5. Gerbang berikutnya

Sebelum migration final, perlu inspeksi sampel terstruktur tanpa menampilkan data pribadi: nama properti dan tipe data untuk beberapa objek `DB.payments`, `DB.receipts`, order Shop/Digital/Nutrition, serta transaksi mitra Digital. Selanjutnya tentukan kunci order stabil, kebijakan verifikasi manual historis, dan aturan refund.

**Kesimpulan:** struktur aplikasi lama cukup untuk membangun kandidat rekonsiliasi, tetapi belum cukup untuk menganggap semua receipt sebagai pembayaran terverifikasi. Integrasi harus dimulai dari pencatatan payment ID dan verifikasi yang eksplisit, bukan backfill otomatis.