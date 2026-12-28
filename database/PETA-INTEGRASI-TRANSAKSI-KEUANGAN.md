# Peta Integrasi Transaksi ke Keuangan ALNUM CENTER

Status: dokumen analisis; belum mengubah aplikasi, database, atau transaksi yang tersimpan.

## Temuan dari admin.html

- Data utama disimpan pada objek `DB`, dibaca dari `localStorage` dengan prefiks `alnum_`, dan ditulis kembali oleh `persist()`.
- Sinkronisasi cloud saat ini mengirim satu objek `window.DB` ke `public.alnum_center_data` milik akun pengelola. Ada pemeriksaan `updated_at` dan mekanisme jeda saat konflik agar perubahan perangkat lain tidak tertimpa.
- Riwayat pembayaran memakai `DB.payments`, `DB.receipts`, `DB.shopOrders`, `DB.serviceOrders`, `DB.nutritionOrders`, `DB.digitalPartnerTransactions`, dan `DB.legacyTransactions`.
- Pembayaran pesanan dicatat melalui `receiveOrderPayment()`: nilai diterima menambah `paidAmount`, mengubah `paymentStatus`, lalu membuat baris `DB.receipts`.
- Logika lama di aplikasi pernah mensyaratkan pesanan Shop/Nutrition mitra berstatus Selesai dan Lunas sebelum komisi dihitung. Aturan tersebut harus diselaraskan dengan keputusan kebijakan terbaru; jangan menganggap kode lama sudah menerapkannya.
- Pembayaran KIDS masuk dari `DB.payments`; transaksi lama masuk dari `DB.legacyTransactions`.

## Pemetaan sumber transaksi

| Unit | Sumber data saat ini | Aturan target untuk buku besar pusat |
|---|---|---|
| ALNUM KIDS | `DB.payments` | Cocokkan setiap pembayaran yang benar-benar diterima. Pembagian pendapatan Kids masih menunggu keputusan kebijakan; pembayaran tutor bukan otomatis komisi. |
| ALNUM SHOP milik ALNUM | `DB.shopOrders` | Catat penerimaan kas per pembayaran/cicilan yang diverifikasi. |
| ALNUM SHOP mitra | `DB.shopOrders`, `DB.receipts` | Catat komisi ALNUM proporsional pada setiap cicilan yang berhasil diterima dan diverifikasi. |
| ALNUM DIGITAL milik ALNUM | `DB.serviceOrders` | Catat penerimaan kas per pembayaran yang diverifikasi. |
| ALNUM DIGITAL mitra | `DB.digitalPartnerTransactions` | Cocokkan transaksi berstatus Berhasil dan catat hanya `alnumCommission`; verifikasi sumber dan identitas transaksi. |
| ALNUM NUTRITION milik ALNUM/arsip | `DB.nutritionOrders` | Catat penerimaan kas per pembayaran/cicilan yang diverifikasi. |
| ALNUM NUTRITION mitra | `DB.nutritionOrders`, `DB.receipts` | Catat komisi ALNUM proporsional pada setiap cicilan yang berhasil diterima dan diverifikasi. |
| Transaksi lama | `DB.legacyTransactions` | Audit asal, ID, nominal diterima, dan potensi tumpang tindih sebelum migrasi; jangan impor otomatis. |

## Keputusan komisi cicilan yang telah ditetapkan

Pengelola memilih opsi A: untuk ALNUM SHOP dan ALNUM NUTRITION, komisi ALNUM diakui secara proporsional setiap kali cicilan pembayaran berhasil diterima dan diverifikasi, bukan menunggu pesanan lunas.

Rumus per cicilan:
- Komisi ALNUM = nominal cicilan terverifikasi × tarif komisi yang dibekukan saat penjualan.
- Hak mitra = nominal cicilan terverifikasi − komisi ALNUM.
- Tarif acuan awal Shop/Nutrition adalah 20% ALNUM dan 80% mitra, dengan kemungkinan pengaturan sesuai kesepakatan produk/mitra.
- Pembulatan rupiah harus konsisten; penyesuaian sisa pembulatan dilakukan pada cicilan terakhir agar jumlah total sama dengan komisi yang disepakati.

Aturan ini adalah target integrasi ledger. Logika aplikasi lama belum boleh dianggap telah diperbarui hanya karena dokumen kebijakan berubah.

## Aturan integrasi yang wajib dipertahankan

1. Jangan mengimpor ulang seluruh `DB` sebagai transaksi baru. Gunakan event pembayaran baru dan ID sumber yang stabil.
2. Setiap cicilan adalah peristiwa pembayaran tersendiri dengan payment ID unik. Nomor pesanan saja tidak cukup sebagai ID pembayaran.
3. Kunci anti-duplikasi harus menggunakan identitas sumber yang stabil, misalnya unit + source_type + source_id/payment_id, ditambah provider event ID untuk event webhook. Constraint ledger yang ada harus diverifikasi kesesuaiannya dengan skema aktual sebelum dipakai untuk cicilan.
4. Status menunggu, gagal, dibatalkan, atau belum diverifikasi tidak boleh dihitung sebagai pendapatan diterima.
5. Refund/pembatalan setelah pembayaran harus menghasilkan pembalikan (reversal) yang merujuk transaksi asal, bukan menghapus jejak.
6. Untuk pesanan mitra, catat hanya komisi ALNUM sebagai pendapatan platform; bagian mitra bukan pendapatan ALNUM.
7. Simpan tarif komisi yang berlaku pada saat transaksi. Tarif Shop/Nutrition awal 20% ALNUM dan 80% mitra; tarif Digital mengikuti kontrak layanan/mitra.
8. Catatan historis tetap berada di penyimpanan lama. Backfill hanya boleh dilakukan setelah pencadangan, rekonsiliasi, dan persetujuan pengelola; tandai sebagai data migrasi agar tidak menggandakan pendapatan.
9. Jangan menyamakan nilai pesanan (gross order value), kas yang telah diterima, pendapatan komisi ALNUM, dan kewajiban kepada mitra. Keempat angka harus dilaporkan terpisah.

## Batasan yang ditemukan

- Sinkronisasi cloud saat ini menyimpan satu dokumen JSON milik pengelola, bukan event transaksi terpisah.
- Pembayaran pada aplikasi masih dicatat manual; konfigurasi DANA/QRIS belum menjadi checkout atau verifikasi pembayaran otomatis.
- Belum ada bukti dari kode yang diperiksa bahwa webhook pembayaran eksternal sudah terhubung ke transaksi. Karena penyedia pembayaran dan mekanisme verifikasinya belum ditetapkan, jangan aktifkan pencatatan otomatis berdasarkan data yang dikirim browser.
- RPC ledger komisi yang disiapkan sebelumnya hanya boleh dipanggil oleh service role dari server/Edge Function tepercaya. Kunci service role tidak boleh berada di `admin.html` atau `public.html`.

## Urutan implementasi aman berikutnya

1. Pastikan skema pusat admin dan ledger sudah diterapkan di Supabase setelah backup dan uji akses.
2. Tentukan sumber pembayaran tepercaya (misalnya penyedia QRIS/payment gateway yang memiliki webhook dan verifikasi tanda tangan).
3. Buat Edge Function yang memverifikasi webhook, mengambil data pesanan dari sumber tepercaya, menghitung komisi berdasarkan aturan tersimpan, lalu memanggil RPC ledger.
4. Tambahkan rekonsiliasi untuk transaksi manual yang sudah ada; jangan otomatis mengirim ulang data lama.
5. Setelah pengujian sandbox dan pencocokan total, baru tampilkan ringkasan ledger terpusat di dashboard Keuangan.

Dokumen ini adalah peta teknis, bukan tanda bahwa integrasi pembayaran sudah aktif.
