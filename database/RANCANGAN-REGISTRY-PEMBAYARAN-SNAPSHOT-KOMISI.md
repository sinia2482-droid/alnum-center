# Rancangan Registry Pembayaran dan Snapshot Komisi per Pesanan

**Status: rancangan teknis untuk review; bukan migrasi siap produksi.** Skema order aktual dan lingkungan Supabase belum diverifikasi. Jangan jalankan SQL produksi berdasarkan dokumen ini tanpa review skema, backup, dan uji staging.

## 1. Tujuan

Menutup celah yang ditemukan pada audit komisi cicilan:
- satu payment ID hanya diterima sekali;
- setiap cicilan terhubung ke satu order induk;
- tarif dan batas komisi dibekukan ketika order dibuat;
- total komisi tidak melampaui batas komisi order;
- dua pembayaran bersamaan tidak membaca saldo akumulasi yang sama;
- refund/reversal tetap tertaut ke penerimaan asal.

## 2. Entitas data yang direkomendasikan

### A. Snapshot komisi order

Satu baris per order yang memenuhi syarat:
- `unit` (shop/nutrition/digital/kids sesuai model transaksi);
- `order_id` (ID stabil dari sistem order);
- `gross_order_amount` dan `currency=IDR`;
- `commission_rate_at_sale`;
- `commission_cap_amount` (nilai komisi maksimum yang dibekukan);
- `beneficiary_type/ref/name`;
- `agreement_version` dan `effective_at`;
- `created_at`, `created_by`, dan audit metadata.

Unique key yang disarankan: `(unit, order_id)`. Snapshot tidak boleh diedit setelah pembayaran pertama diterima. Koreksi kontrak harus melalui prosedur koreksi yang diaudit, bukan overwrite.

### B. Registry penerimaan pembayaran

Satu baris per pembayaran/cicilan:
- `provider` dan `provider_payment_id` (jika tersedia);
- `provider_event_id`;
- `unit`, `order_id`, `payment_id` internal;
- `amount_received`, `currency`, `verified_at`, `paid_at`;
- `verification_source` (provider/manual_verified/migration_reviewed);
- `verification_reference`;
- `processing_status`;
- `payload_hash` untuk deteksi event ID yang sama dengan isi berbeda;
- referensi ledger dan audit.

Unique key harus mencegah payment ID provider diproses dua kali. Untuk pembayaran manual, gunakan ID penerimaan internal yang dibuat server setelah pemeriksaan admin. Jangan membuat ID palsu dari nama, tanggal, atau nominal.

### C. Alokasi komisi pembayaran

Satu baris per payment yang berhasil diproses:
- `payment_id`;
- `order_id`;
- `cumulative_verified_amount`;
- `commission_before`;
- `commission_after`;
- `commission_for_payment`;
- `beneficiary_for_payment`;
- `commission_transaction_id`;
- `created_at`.

Unique key pada payment_id memastikan satu alokasi per penerimaan.

## 3. Alur transaksi atomik server-side

Semua langkah berikut harus berlangsung dalam satu transaksi database yang sama:

1. Validasi bahwa pemanggil adalah service role dari Edge Function tepercaya.
2. Simpan/claim provider event dan payment ID menggunakan unique constraint.
3. Jika ID sudah ada, ambil catatan lama dan bandingkan unit, order, nominal, mata uang, serta hash. Jika cocok, jawab sebagai duplikat idempoten; jika berbeda, tolak dan buat temuan audit.
4. Ambil snapshot order dengan row-level lock (`SELECT ... FOR UPDATE`).
5. Pastikan order/unit/beneficiary/status dan nominal sesuai data server.
6. Hitung total penerimaan tervalidasi sebelumnya + pembayaran baru. Tolak atau tahan jika melampaui tagihan order.
7. Hitung komisi kumulatif target:
   `target = min(round(cumulative_received × rate_at_sale / 100, 2), commission_cap_amount)`.
8. Hitung komisi cicilan baru sebagai `target - commission_already_recognized`. Nilai negatif atau melebihi sisa cap harus ditolak dan masuk review.
9. Catat penerimaan, alokasi, transaksi ledger, dan audit.
10. Commit seluruh perubahan bersama-sama. Jika satu langkah gagal, seluruh transaksi rollback.

Jangan membagi proses ini menjadi beberapa panggilan browser/Edge Function yang terpisah; kondisi race dapat membuat total komisi berlebih.

## 4. Refund dan reversal

- Refund harus punya refund_id unik dan referensi payment_id asal.
- Refund tidak menghapus payment, allocation, atau commission transaction lama.
- Reversal dicatat sebagai peristiwa terpisah dengan nominal, alasan, waktu, sumber verifikasi, dan referensi transaksi asal.
- Refund sebagian membalik bagian komisi/hak mitra yang relevan berdasarkan kebijakan refund yang disetujui.
- Jika mitra sudah menerima payout, reversal tidak boleh membuat saldo payout negatif diam-diam; buat saldo koreksi/receivable yang terlihat dan minta persetujuan admin.
- Kebijakan refund produk/layanan harus disepakati sebelum implementasi final.

## 5. Status yang disarankan

Pembayaran: `received_unverified`, `verified`, `rejected`, `review_required`, `refunded_partial`, `refunded_full`.

Rekonsiliasi: `matched`, `duplicate_same_payload`, `duplicate_conflict`, `amount_mismatch`, `order_not_found`, `unit_mismatch`, `overpayment_review`, `missing_provider`, `missing_ledger`, `manual_verified`.

## 6. Matriks uji staging

| Uji | Kondisi | Hasil wajib |
|---|---|---|
| Payment pertama | Satu pembayaran valid | Registry, alokasi, ledger, audit tercatat bersama |
| Retry identik | ID sama dan semua data sama | Tidak ada baris penerimaan/komisi tambahan |
| Konflik ID | ID sama, nominal atau order berbeda | Ditolak dan audit konflik |
| Cicilan bertahap | Beberapa payment ID untuk satu order | Akumulasi komisi sama dengan target kumulatif |
| Cicilan paralel | Dua event bersamaan pada order sama | Row lock membuat hasil serial dan konsisten |
| Lebih bayar | Total diterima melampaui tagihan | Ditahan; tidak ada pengakuan otomatis atas kelebihan |
| Perubahan tarif | Tarif baru setelah order dibuat | Order lama memakai snapshot lama |
| Refund sebagian | Refund valid tertaut payment asal | Reversal proporsional dan audit utuh |
| Kegagalan di tengah | Error setelah registry sebelum ledger | Seluruh transaksi rollback |
| Hak akses | Browser/admin/non-admin mencoba RPC | Hanya service role server yang dapat menulis |
| Rekonsiliasi | Cocokkan provider, registry, order, ledger | Seluruh selisih terlihat dan dapat ditelusuri |

## 7. Hal yang belum boleh diasumsikan

- Nama kolom dan primary key pada tabel order aktual.
- Apakah order Shop/Nutrition saat ini menyimpan snapshot tarif komisi.
- Apakah `DB.receipts` mempunyai payment ID stabil yang unik.
- Apakah seluruh pembayaran manual memiliki bukti yang dapat diverifikasi.
- Kebijakan pembalikan komisi ketika refund terjadi setelah payout.
- Skema pembukuan formal dan perlakuan pajak.

## 8. Gerbang penerapan

1. Review skema aktual dan mapping ID dari tabel/JSON yang ada.
2. Buat backup dan proyek Supabase staging.
3. Tulis migration SQL final berdasarkan skema yang telah diverifikasi.
4. Implementasikan Edge Function sesuai dokumentasi provider terpilih.
5. Jalankan seluruh matriks uji, termasuk concurrency dan rollback.
6. Jalankan rekonsiliasi baca-saja dan minta persetujuan pengelola.
7. Baru ajukan penerapan produksi dengan rencana rollback.

**Kesimpulan:** registry pembayaran + snapshot order + alokasi atomik adalah fondasi yang diperlukan sebelum mengaktifkan pengakuan komisi cicilan otomatis.