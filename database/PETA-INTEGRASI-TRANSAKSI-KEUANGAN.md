# Peta Integrasi Transaksi ke Keuangan ALNUM CENTER

Status: dokumen analisis; belum mengubah aplikasi, database, atau transaksi yang tersimpan.

## Temuan dari admin.html

- Data utama disimpan pada objek `DB`, dibaca dari `localStorage` dengan prefiks `alnum_`, dan ditulis kembali oleh `persist()`.
- Sinkronisasi cloud saat ini mengirim satu objek `window.DB` ke `public.alnum_center_data` milik akun pengelola. Ada pemeriksaan `updated_at` dan mekanisme jeda saat konflik agar perubahan perangkat lain tidak tertimpa.
- Riwayat pembayaran memakai `DB.payments`, `DB.receipts`, `DB.shopOrders`, `DB.serviceOrders`, `DB.nutritionOrders`, `DB.digitalPartnerTransactions`, dan `DB.legacyTransactions`.
- Pembayaran pesanan dicatat melalui `receiveOrderPayment()`: nilai diterima menambah `paidAmount`, mengubah `paymentStatus`, lalu membuat baris `DB.receipts`.
- Pendapatan pesanan mitra Shop/Nutrition dihitung sebagai komisi ALNUM hanya jika pesanan berstatus Selesai dan Lunas. Transaksi mitra Digital dihitung saat status Berhasil.
- Pembayaran KIDS masuk dari `DB.payments`; transaksi lama masuk dari `DB.legacyTransactions`.

## Pemetaan sumber transaksi

| Unit | Sumber data saat ini | Syarat awal pengakuan pendapatan ALNUM |
|---|---|---|
| ALNUM KIDS | `DB.payments` | Pembayaran tercatat dan diterima |
| ALNUM SHOP milik ALNUM | `DB.shopOrders` | Bagian yang benar-benar diterima (`paidAmount`) |
| ALNUM SHOP mitra | `DB.shopOrders` | Pesanan Selesai dan Lunas; hanya `commissionAmount` |
| ALNUM DIGITAL milik ALNUM | `DB.serviceOrders` | Pembayaran diterima (`paidAmount`) |
| ALNUM DIGITAL mitra | `DB.digitalPartnerTransactions` | Status Berhasil; hanya `alnumCommission` |
| ALNUM NUTRITION milik ALNUM/arsip | `DB.nutritionOrders` | Pembayaran diterima (`paidAmount`) |
| ALNUM NUTRITION mitra | `DB.nutritionOrders` | Pesanan Selesai dan Lunas; hanya `commissionAmount` |
| Transaksi lama | `DB.legacyTransactions` | Nilai `paidAmount` yang sudah tercatat |

## Aturan integrasi yang wajib dipertahankan

1. Jangan mengimpor ulang seluruh `DB` sebagai transaksi baru. Gunakan event pembayaran baru dan ID sumber yang stabil.
2. Kunci anti-duplikasi: kombinasi unit + jenis sumber + ID sumber + ID pembayaran. Pembayaran cicilan harus menjadi event terpisah; jangan hanya memakai nomor pesanan sebagai ID pembayaran.
3. Status menunggu, gagal, dibatalkan, atau belum diverifikasi tidak boleh dihitung sebagai pendapatan diterima.
4. Refund/pembatalan setelah pembayaran harus menghasilkan pembalikan (reversal) yang merujuk transaksi asal, bukan menghapus jejak.
5. Untuk pesanan mitra, catat hanya komisi ALNUM sebagai pendapatan platform; bagian mitra bukan pendapatan ALNUM.
6. Simpan tarif komisi yang berlaku pada saat transaksi. Shop/Nutrition menggunakan acuan awal 20% ALNUM dan 80% mitra; tarif Digital mengikuti kontrak layanan/mitra.
7. Catatan historis tetap berada di penyimpanan lama. Backfill hanya boleh dilakukan setelah pencadangan, rekonsiliasi, dan persetujuan pengelola; tandai sebagai data migrasi agar tidak menggandakan pendapatan.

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
