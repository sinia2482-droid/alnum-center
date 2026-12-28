# Kontrak Pencatatan Pembayaran Baru — Empat Unit ALNUM CENTER

**Status: spesifikasi aplikasi dan integrasi; belum diterapkan ke kode atau database produksi.**

Dokumen ini menetapkan satu format event pembayaran untuk ALNUM KIDS, SHOP, DIGITAL, dan NUTRITION, dengan aturan pendapatan yang berbeda sesuai model masing-masing unit.

## 1. Prinsip umum

1. Catatan pembayaran, verifikasi pembayaran, pengakuan pendapatan, dan pencairan mitra adalah empat peristiwa berbeda.
2. Setiap penerimaan mempunyai `payment_id` unik yang dibuat oleh sistem tepercaya.
3. Setiap pembayaran harus menunjuk ke sumber transaksi yang stabil: `student_id + periode`, `order_id`, atau `service_transaction_id`.
4. Metode Tunai/Transfer/QRIS bukan bukti verifikasi dengan sendirinya.
5. Browser hanya boleh mengajukan catatan pembayaran. Browser tidak boleh mengesahkan pembayaran provider atau memanggil RPC ledger yang hanya untuk service role.
6. Event yang sama dikirim ulang harus idempoten. ID sama dengan isi berbeda harus ditolak dan masuk audit.
7. Data lama tidak otomatis dianggap verified. Data historis tetap dapat ditampilkan sebagai catatan lama sampai direkonsiliasi.
8. Semua nominal disimpan sebagai integer rupiah (IDR), bukan floating point.

## 2. Bentuk event kanonis

Setiap pembayaran baru memakai struktur konseptual berikut:

| Field | Aturan |
|---|---|
| `payment_id` | UUID/ID stabil dibuat server, unik global |
| `unit` | `kids`, `shop`, `digital`, atau `nutrition` |
| `source_type` | `student_fee`, `shop_order`, `digital_order`, `digital_partner_transaction`, `nutrition_order` |
| `source_id` | ID stabil siswa/order/transaksi sesuai source_type |
| `period_key` | Wajib untuk iuran KIDS berkala; contoh YYYY-MM |
| `amount_idr` | Integer positif |
| `currency` | Selalu `IDR` pada tahap awal |
| `method` | Tunai, Transfer, QRIS, atau provider lain |
| `verification_status` | `recorded_unverified`, `verified`, `rejected`, `review_required` |
| `verification_source` | `admin_cash_check`, `bank_statement_review`, atau provider webhook tervalidasi |
| `provider_payment_id` | ID dari provider bila tersedia |
| `provider_event_id` | ID event provider bila tersedia; unique ketika tidak null |
| `received_at` | Waktu penerimaan yang dilaporkan |
| `verified_at` | Waktu verifikasi server |
| `created_by` | User pengelola yang mencatat |
| `evidence_reference` | Referensi bukti tersimpan secara privat; jangan taruh URL publik |
| `payload_hash` | Hash data kanonis untuk deteksi konflik duplikasi |

Event terverifikasi harus menyimpan siapa/apa yang memverifikasi, kapan, dan rujukan bukti. Perubahan status dilakukan melalui aksi audit, bukan mengedit riwayat secara diam-diam.

## 3. Aturan spesifik per unit

### A. ALNUM KIDS

- Setiap pembayaran wajib merujuk `student_id`, bukan hanya nama siswa.
- Pendaftaran menggunakan `source_type=student_fee` dan `fee_kind=registration`.
- Iuran bulanan menggunakan `fee_kind=monthly` dan `period_key=YYYY-MM`.
- Pembayaran untuk periode yang sama boleh dicicil; setiap cicilan memiliki payment_id berbeda dan satu fee obligation induk.
- Laporan membedakan tagihan, penerimaan terverifikasi, tunggakan, dan pengeluaran tutor/kelas.
- Pembayaran KIDS langsung dicatat sebagai penerimaan bruto unit KIDS pada laporan manajemen; honor tutor dan biaya kelas dicatat sebagai pengeluaran terpisah.
- Jangan menerapkan pembagian komisi Shop/Nutrition 20:80 kepada pembayaran KIDS secara otomatis.

**Perbaikan yang dibutuhkan:** data `DB.payments` saat ini menyimpan nama siswa. Saat pembayaran baru dibuat, simpan `studentId` stabil dan `periodKey`. Pertahankan properti lama agar kompatibel selama masa transisi.

### B. ALNUM SHOP

- Pembayaran harus merujuk `shopOrders.id` yang stabil.
- Snapshot tarif komisi dan identitas mitra dibekukan pada saat order dikonfirmasi.
- Untuk pesanan mitra, komisi default 20% ALNUM dan 80% mitra, kecuali perjanjian produk/mitra menetapkan tarif lain.
- Sesuai keputusan pengelola, komisi ALNUM diakui proporsional pada setiap cicilan yang sudah diverifikasi.
- Penghitungan memakai target kumulatif yang dikunci di database; cicilan terakhir menyesuaikan pembulatan agar jumlah akhir tidak melampaui cap order.
- Pesanan produk milik ALNUM sendiri dicatat sebagai penerimaan bruto unit, dengan harga pokok/stok sebagai komponen biaya terpisah.

### C. ALNUM DIGITAL

Pisahkan dua model yang tidak boleh dicampur:

1. **Layanan milik ALNUM** (`serviceOrders`): penerimaan terverifikasi adalah pendapatan bruto layanan ALNUM. Biaya provider/operasional dicatat sebagai biaya.
2. **Layanan mitra** (`digitalPartnerTransactions`): pembayaran pelanggan dan bagian mitra bukan seluruhnya pendapatan ALNUM. Hanya fee/komisi ALNUM yang menjadi pendapatan ALNUM; hak mitra dicatat sebagai kewajiban/payout.

Status `Berhasil` pada aplikasi lama menunjukkan status pemenuhan transaksi, bukan bukti bahwa pembayaran sudah diverifikasi. Event pembayaran dan event pemenuhan layanan harus dipisahkan.

### D. ALNUM NUTRITION

- Pembayaran harus merujuk `nutritionOrders.id`.
- Snapshot mitra, tarif, dan cap komisi dibuat saat order disetujui.
- Default komisi 20% ALNUM / 80% mitra sesuai keputusan pengelola, kecuali ada perjanjian khusus.
- Komisi diakui proporsional pada setiap cicilan terverifikasi, menggunakan akumulasi atomik yang sama dengan SHOP.
- Pesanan langsung milik ALNUM (jika ada) dicatat sebagai penerimaan bruto dengan biaya barang terpisah.

## 4. Siklus status

`recorded_unverified → verified` atau `recorded_unverified → rejected/review_required`.

Status `verified` tidak boleh diubah atau dihapus untuk menyamarkan riwayat. Refund, chargeback, koreksi, dan pembatalan harus menjadi event pembalik yang merujuk payment asal dan memerlukan alasan serta audit.

Event pembayaran dan status pemenuhan order adalah dua state machine berbeda:
- pembayaran: belum diverifikasi / terverifikasi / ditolak / refund;
- pemenuhan: baru / diproses / selesai / gagal.

Order yang selesai belum tentu lunas; order yang lunas belum tentu sudah dipenuhi.

## 5. Aturan pengendalian dan laporan

- Ringkasan dashboard memakai hanya pembayaran verified dan event reversal yang sah.
- Tampilkan terpisah: nilai order, uang diterima, pendapatan ALNUM, hak mitra, pembayaran payout, biaya, dan refund.
- Jangan menjumlah gross order sekaligus komisi sebagai pendapatan; untuk transaksi mitra, hanya bagian ALNUM yang menjadi pendapatan ALNUM.
- Jangan menjumlah legacyTransactions jika transaksi yang sama sudah dipindahkan ke ledger pusat.
- Setiap migrasi memakai `legacy_source_id` dan rekonsiliasi sebelum dinyatakan cocok.
- RLS membatasi baca/tulis sesuai role; fungsi penulisan ledger hanya service role di server.
- Semua perubahan status dan koreksi dicatat dalam audit trail.

## 6. Rencana perubahan aplikasi bertahap

1. Tambahkan `studentId`, `periodKey`, dan status verifikasi pada pembayaran KIDS baru.
2. Tambahkan `orderId`, `paymentId`, unit, currency, dan status verifikasi pada receipt baru.
3. Tambahkan validasi nominal: pembayaran melebihi sisa tagihan ditolak dan ditampilkan jelas, tidak dipotong diam-diam.
4. Pisahkan aksi admin “Catat pembayaran” dan “Verifikasi pembayaran”.
5. Pisahkan status pemenuhan transaksi DIGITAL mitra dari status pembayaran.
6. Buat server-side endpoint/Edge Function untuk memverifikasi webhook provider dan mencatat event idempoten.
7. Sambungkan event verified ke fungsi komisi atomik yang memakai order snapshot dan row lock.
8. Jalankan mode bayangan (read-only) dan rekonsiliasi sebelum menjadikan ledger pusat sebagai sumber angka dashboard.

## 7. Kriteria penerimaan

- Satu pembayaran baru memiliki satu payment_id unik dan relasi sumber yang tidak ambigu.
- Retry event yang sama tidak menggandakan penerimaan atau komisi.
- ID sama dengan nominal/order/unit berbeda ditolak.
- Dua cicilan paralel tidak melampaui batas komisi order.
- KIDS bisa mencatat dua pembayaran berbeda pada periode fee yang sama tanpa tertukar antar siswa.
- Status Berhasil pada DIGITAL tidak otomatis mengubah status pembayaran menjadi verified.
- Perubahan status pemenuhan tidak mencatat komisi ulang.
- Riwayat lama tidak berubah dan tidak dianggap verified tanpa review.
- Dashboard tidak menghitung transaksi yang sama dua kali.

**Keputusan yang masih diperlukan sebelum coding final:** apakah pembayaran tunai yang diterima langsung oleh pengelola boleh diverifikasi melalui konfirmasi admin dengan bukti/nomor kuitansi internal, atau harus selalu dicocokkan dengan catatan kas/bank. Rancangan ini mengizinkan verifikasi admin untuk tunai hanya jika bukti dan identitas petugas disimpan; kebijakan final perlu persetujuan pengelola.
