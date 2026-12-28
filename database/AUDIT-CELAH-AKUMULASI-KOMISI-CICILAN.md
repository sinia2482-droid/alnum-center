# Audit Celah Akumulasi Komisi Cicilan

**Status: temuan desain dan gerbang implementasi.** Belum ada SQL produksi yang dijalankan dan tidak ada data transaksi yang diubah.

## 1. Temuan

Tabel ledger saat ini menggunakan unique key `(unit, source_type, source_id)`. Ini tepat untuk idempotensi per cicilan apabila `source_id` adalah ID pembayaran/cicilan yang unik. Order ID harus disimpan sebagai referensi induk, bukan dipakai sebagai source_id untuk semua cicilan.

RPC `alnum_record_commission` saat ini menghitung:
`round(payment_amount × commission_rate / 100, 2)`.

Perhitungan ini memadai untuk pembagian proporsional sederhana, tetapi RPC belum menerima/menyimpan secara eksplisit:
- order_id induk yang tervalidasi;
- nilai komisi total yang dibekukan pada saat order dibuat;
- total penerimaan tervalidasi sebelumnya;
- total komisi yang sudah diakui pada order tersebut;
- identitas refund/correction yang mengacu ke cicilan asal.

Karena itu, fungsi sekarang belum dapat membuktikan sendiri bahwa akumulasi komisi seluruh cicilan tidak melewati komisi maksimum order. Dokumen kontrak telah menyebut alokasi kumulatif dan penyesuaian cicilan terakhir, tetapi kemampuan itu belum diimplementasikan pada RPC.

## 2. Aturan target yang wajib

Untuk setiap order mitra Shop/Nutrition, server harus menyimpan snapshot yang tidak berubah:
- order_id;
- unit;
- gross_order_amount;
- commission_rate_at_sale;
- total_alnum_commission_cap;
- beneficiary/partner reference;
- tanggal efektif dan versi kesepakatan.

Untuk setiap cicilan tervalidasi, server menghitung:
`cumulative_target = round(min(cumulative_verified_payments, gross_order_amount) × commission_rate_at_sale, 2)`

`commission_for_this_payment = cumulative_target − previously_recognized_commission`

Ketentuan:
1. Kunci transaksi per order agar dua cicilan bersamaan tidak membaca saldo akumulasi yang sama.
2. Tolak atau tahan pembayaran yang melebihi sisa tagihan; jangan otomatis mengakui kelebihan.
3. Komisi cicilan terakhir menjadi selisih terhadap target kumulatif sehingga total tidak melampaui snapshot komisi order.
4. Gunakan payment_id unik sebagai idempotency key; event ID provider juga dicatat dan diverifikasi.
5. Jika payment_id sama datang dengan nominal/order/unit berbeda, tandai konflik dan jangan ubah catatan awal.
6. Refund harus membuat reversal tertaut ke pembayaran asal; jangan menghapus atau menulis ulang histori.
7. Simpan perhitungan input, output, versi tarif, dan referensi order dalam audit trail.

## 3. Rancangan implementasi yang direkomendasikan

Jangan menambal perhitungan hanya di browser atau mengandalkan metadata JSON tanpa penguncian database. Sebelum produksi, desain database perlu memiliki:
- tabel snapshot kontrak/komisi per order;
- tabel penerimaan pembayaran per payment_id dengan unique constraint provider/payment;
- fungsi server-side atomik yang mengunci baris order, memvalidasi akumulasi, menghitung selisih komisi, dan mencatat penerimaan + ledger dalam satu transaksi;
- aturan reversal yang mempertahankan jejak asal;
- pengujian concurrency dua event untuk order yang sama.

RPC lama `alnum_record_commission` tidak boleh dianggap sudah memenuhi kontrol kumulatif sampai desain atomik ini dibuat dan diuji. Jangan memanggil RPC lama untuk mengakui cicilan produksi sebelum kontrol tersebut tersedia.

## 4. Uji penerimaan wajib

- Tiga cicilan dengan jumlah yang tepat menghasilkan total komisi sesuai snapshot order.
- Pembulatan cicilan tidak menyebabkan komisi kumulatif melebihi cap.
- Dua cicilan bersamaan menghasilkan urutan/hasil konsisten tanpa over-recognition.
- Retry payment_id yang sama tidak menggandakan penerimaan.
- Payment_id sama dengan isi berbeda ditolak dan masuk pemeriksaan.
- Pembayaran melebihi sisa tagihan ditahan.
- Refund sebagian/penuh membentuk reversal tertaut.
- Tarif baru tidak mengubah order yang telah dibuat.
- Admin dapat meninjau audit; pengguna non-admin tidak dapat membaca atau menulis ledger.
- Semua skenario lulus di staging dengan bukti hasil query dan laporan rekonsiliasi.

## 5. Keputusan status

- Idempotensi per cicilan melalui source_id unik: didukung oleh unique constraint ledger.
- Pengakuan komisi proporsional: rumus dasarnya tersedia.
- Batas komisi kumulatif per order dengan penguncian atomik: **belum diimplementasikan; blocker sebelum produksi**.
- Webhook/Edge Function dan migrasi: belum aktif.
