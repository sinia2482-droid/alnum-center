# Pedoman Rekonsiliasi Keuangan ALNUM CENTER — 4 Unit

Status: rancangan/pedoman. Dokumen ini tidak menjalankan query, mengubah data transaksi, mengimpor riwayat, atau mengaktifkan pembayaran otomatis.

## 1. Tujuan

Mencocokkan tiga lapisan data tanpa menghitung transaksi dua kali:
1. Catatan operasional ALNUM CENTER (pesanan, pembayaran, cicilan, dan tanda terima).
2. Catatan penyedia pembayaran (provider payment ID, event ID, nominal, status, waktu, dan referensi pesanan).
3. Buku besar komisi pusat (commission transactions dan payout records).

Hasil rekonsiliasi harus dapat menjelaskan setiap selisih dan mempertahankan jejak audit.

## 2. Kunci pencocokan dan identitas

Setiap pembayaran yang benar-benar diterima wajib mempunyai:
- `unit`: kids, shop, digital, atau nutrition.
- `order_id`: ID pesanan/pendaftaran yang stabil.
- `payment_id`: ID pembayaran dari sumber yang memproses pembayaran; untuk cicilan, setiap cicilan mempunyai ID tersendiri.
- `provider_event_id`: ID event webhook unik jika memakai provider.
- `amount` dan `currency` (IDR).
- `verified_status`, `paid_at`, dan waktu penerimaan event.
- `source_type` dan `source_id` yang stabil untuk mencegah duplikasi di buku besar.

Jangan memakai nama pelanggan, nomor WhatsApp, nominal saja, atau tanggal saja sebagai kunci utama pencocokan. Data tersebut hanya membantu pemeriksaan manual.

## 3. Aturan anti-duplikasi

1. Satu pembayaran/cicilan hanya boleh menghasilkan satu peristiwa penerimaan yang terverifikasi.
2. Event yang dikirim ulang harus dikenali melalui provider_event_id dan/atau payment_id; pemrosesan ulang tidak boleh menambah penerimaan atau komisi.
3. Constraint unik ledger `(unit, source_type, source_id)` menjadi lapisan idempotensi tambahan, bukan pengganti verifikasi provider.
4. Jangan membuat transaksi ledger dari status tombol, input browser, tangkapan layar, atau klaim pelanggan.
5. Jangan menghitung satu pembayaran sekaligus dari tabel receipt dan order sebagai dua pemasukan. Receipt adalah bukti peristiwa; order adalah agregat pesanan.
6. Jika provider belum terhubung, data manual yang diverifikasi admin harus diberi label sumber manual dan tidak boleh disamakan dengan bukti webhook provider.

## 4. Aturan komisi cicilan — keputusan ALNUM

Untuk ALNUM SHOP dan ALNUM NUTRITION, komisi ALNUM diakui proporsional setiap kali cicilan berhasil diterima dan diverifikasi (opsi A).

Rumus:
- `commission_rate_at_sale` = persentase komisi yang disepakati dan dibekukan pada saat transaksi.
- `commission_due_for_payment` = `verified_installment_amount × commission_rate_at_sale`.
- `partner_entitlement_for_payment` = `verified_installment_amount − commission_due_for_payment`.

Gunakan pembulatan rupiah secara konsisten dan simpan nilai hasil per pembayaran. Sisa pembulatan pada cicilan terakhir harus disesuaikan agar jumlah seluruh cicilan sama dengan total komisi yang disepakati; jangan mengubah catatan cicilan yang sudah dikonfirmasi.

Untuk pembatalan/refund, buat peristiwa pembalik/reversal yang tertaut pada transaksi asal. Jangan menghapus atau menimpa riwayat yang sudah dikonfirmasi.

## 5. Aturan per unit

| Unit | Sumber operasional yang perlu dicocokkan | Perlakuan |
|---|---|---|
| ALNUM KIDS | pendaftaran, DB.payments, receipts | Pembayaran siswa dicocokkan per pembayaran. Pembayaran tutor bukan otomatis komisi bagi hasil. Pembagian pendapatan Kids masih memerlukan keputusan kebijakan tersendiri. |
| ALNUM SHOP | shopOrders, receipts, provider payments | Komisi ALNUM dan hak mitra dihitung proporsional per cicilan terverifikasi dengan rate saat penjualan. |
| ALNUM DIGITAL | serviceOrders, digitalPartnerTransactions, receipts | Cocokkan transaksi layanan, status berhasil, dan alnumCommission. Jangan menggandakan nilai order dan transaksi mitra. |
| ALNUM NUTRITION | nutritionOrders, receipts, provider payments | Komisi ALNUM dan hak mitra dihitung proporsional per cicilan terverifikasi dengan rate saat penjualan. |

Array lama seperti legacyTransactions harus diperiksa asal dan identitasnya sebelum dipetakan. Jangan mengimpor data lama secara massal tanpa pemetaan ID dan laporan duplikasi.

## 6. Kategori hasil rekonsiliasi

Setiap baris pemeriksaan diberi salah satu status:
- MATCHED: sumber operasional, provider, dan ledger cocok.
- MANUAL_VERIFIED: pembayaran manual telah diperiksa admin; tidak ada bukti provider.
- MISSING_OPERATIONAL: provider mencatat pembayaran, tetapi pesanan/pembayaran operasional tidak ditemukan.
- MISSING_PROVIDER: catatan operasional menyatakan diterima, tetapi tidak ditemukan pada laporan provider.
- MISSING_LEDGER: penerimaan cocok, tetapi entri komisi belum ada.
- AMOUNT_MISMATCH: nominal atau mata uang berbeda.
- DUPLICATE_EVENT: event/payment ID berulang.
- REFUND_OR_REVERSAL: ada pengembalian dana atau pembalikan.
- NEEDS_REVIEW: bukti tidak cukup atau identitas ambigu.

Baris selain MATCHED atau MANUAL_VERIFIED tidak boleh otomatis dianggap pendapatan final.

## 7. Alur kerja rekonsiliasi

1. Ambil salinan cadangan database dan ekspor laporan provider untuk periode yang sama.
2. Tentukan rentang tanggal, zona waktu, dan batas inklusi yang konsisten.
3. Cocokkan provider payment ID/event ID dengan payment_id/order_id.
4. Cocokkan jumlah cicilan per pesanan dengan total yang dibayar; jangan menyamakan total pesanan dengan kas yang sudah diterima.
5. Hitung ulang komisi per cicilan memakai rate yang dibekukan saat penjualan.
6. Cocokkan setiap peristiwa komisi dengan ledger menggunakan source_type/source_id.
7. Cocokkan hak mitra dengan payout dan payout items; pembayaran mitra bukan pendapatan ALNUM.
8. Buat laporan selisih dan minta pemeriksaan admin untuk seluruh pengecualian.
9. Setelah persetujuan dan uji staging, lakukan koreksi melalui peristiwa audit/reversal yang sesuai. Jangan menghapus transaksi lama.

## 8. Format laporan minimum

Laporan periode harus memuat:
- Periode dan waktu pembuatan.
- Unit, order_id, payment_id, provider_event_id.
- Nominal pesanan, nominal cicilan diterima, total diterima kumulatif.
- Rate komisi saat penjualan, komisi untuk cicilan ini, hak mitra.
- Status operasional, status provider, status ledger, status payout.
- Kategori rekonsiliasi, nilai selisih, catatan pemeriksa, dan waktu pemeriksaan.

Ringkasan harus memisahkan omzet pesanan, kas diterima, pendapatan komisi ALNUM, hak mitra, pencairan mitra, refund, dan saldo belum dibayar.

## 9. Gerbang sebelum produksi

- Konfirmasi sumber data utama dan skema tabel aktual.
- Pilih penyedia pembayaran dan dokumentasi verifikasi tanda tangan webhook.
- Bangun Edge Function server-side; rahasia/service-role tidak boleh berada di browser.
- Uji event berulang, cicilan, nominal salah, order salah, refund, keterlambatan event, dan kegagalan jaringan di staging.
- Jalankan preflight payout dan tes RLS/role admin.
- Lakukan rekonsiliasi awal dalam mode baca-saja sebelum backfill.
- Minta persetujuan eksplisit sebelum migrasi, backfill, atau perubahan produksi.

## 10. Batas status saat dokumen dibuat

Pedoman ini adalah spesifikasi, bukan bukti bahwa integrasi sudah berjalan. Webhook provider, Edge Function, migrasi database, backfill ledger, dan pencairan otomatis belum dianggap aktif sampai diterapkan dan diuji pada lingkungan yang benar. Data historis tidak boleh diubah hanya karena dokumen ini ditambahkan.
