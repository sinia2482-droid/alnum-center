# Kontrak Event Pembayaran dan Integrasi Empat Unit ALNUM CENTER

**Status: spesifikasi implementasi; belum ada webhook, Edge Function, atau payment gateway yang diaktifkan.**

Dokumen ini menetapkan batas aman antara aplikasi admin saat ini, sumber pembayaran tepercaya, dan buku besar komisi pusat. Jangan memanggil RPC ledger dari browser.

## 1. Prinsip sumber kebenaran

1. Browser hanya mengirim permintaan/menampilkan status. Browser tidak boleh menyatakan pembayaran berhasil untuk tujuan buku besar.
2. Event dianggap sah setelah diverifikasi oleh server: tanda tangan webhook valid, identitas merchant cocok, nominal dan mata uang cocok, status provider benar-benar sukses, serta referensi pembayaran belum pernah diproses.
3. Edge Function mengambil data order/pembayaran dari sumber server tepercaya. Jangan percaya nilai komisi, penerima, tarif, atau total dari payload browser/webhook tanpa pencocokan.
4. RPC `alnum_record_commission` dipanggil hanya oleh service role di Edge Function.
5. Setiap event pembayaran memiliki ID stabil sendiri. Cicilan/pembayaran bertahap harus mempunyai satu ID event per penerimaan dana; jangan gunakan ID order yang sama untuk beberapa pembayaran.
6. Pengiriman webhook berulang harus aman (idempotent). Event yang sama tidak boleh menambah pendapatan dua kali.
7. Refund/reversal harus menjadi event pembalik yang tertaut ke transaksi asal; jangan menghapus transaksi lama.
8. Data historis dari localStorage/JSON cloud tidak dikirim otomatis. Migrasi historis perlu rekonsiliasi dan persetujuan terpisah.

## 2. Kontrak data minimum untuk event tervalidasi

| Field | Wajib | Keterangan |
|---|---|---|
| provider | Ya | Nama gateway/penyedia pembayaran yang disetujui |
| provider_event_id | Ya | ID unik event webhook |
| provider_payment_id | Ya | ID transaksi pembayaran di provider |
| order_id | Ya | ID order internal yang ditemukan di server |
| unit | Ya | `kids`, `shop`, `digital`, `nutrition` |
| amount_received | Ya | Nominal yang provider nyatakan berhasil diterima |
| currency | Ya | Harus IDR |
| provider_status | Ya | Status final sukses yang ditetapkan adapter provider |
| paid_at | Ya | Waktu pembayaran provider |
| signature_verified | Ya | Hasil verifikasi server, bukan nilai yang dipercaya dari payload |
| beneficiary_type/ref | Bersyarat | Diambil dari order/kontrak mitra server |
| commission_rate | Bersyarat | Diambil dari kontrak yang berlaku saat order, bukan payload klien |

Simpan raw event yang diperlukan untuk audit dengan pembatasan akses dan kebijakan retensi; jangan menyimpan data kartu atau rahasia pembayaran yang tidak diperlukan.

## 3. Aturan per unit

### ALNUM KIDS
- Sumber pembayaran sekarang: `DB.payments`.
- Setiap penerimaan pembayaran siswa harus memiliki ID pembayaran unik, periode/jenis biaya, siswa, nominal, dan bukti verifikasi.
- Jangan otomatis menganggap seluruh pembayaran siswa sebagai komisi tutor. Pembagian honor tutor harus mengikuti kontrak/daftar honor tersendiri.
- Jika seluruh pembayaran adalah pendapatan ALNUM dan tidak ada hak bagi hasil pada transaksi itu, event ledger dapat memakai tarif ALNUM 100% dan beneficiary amount 0; keputusan ini harus disetujui sebelum implementasi.

### ALNUM SHOP
- Sumber order: `DB.shopOrders`; bukti cicilan/terima uang ada pada `DB.receipts`.
- Produk milik ALNUM: catat penerimaan bersih sesuai aturan pembukuan yang disetujui.
- Produk mitra: tarif awal 20% ALNUM / 80% mitra sesuai kesepakatan; gunakan komisi yang dibekukan saat order dibuat.
- **Kebijakan disetujui: komisi ALNUM diakui proporsional setiap kali cicilan benar-benar diterima dan diverifikasi.** Untuk order dengan nilai komisi tetap yang dibekukan saat order dibuat, alokasikan bagian komisi cicilan dengan rumus: komisi snapshot order × (akumulasi pembayaran tervalidasi setelah cicilan ini ÷ total tagihan order) dikurangi komisi yang sudah pernah diakui. Dengan demikian, jumlah seluruh pengakuan tidak melampaui komisi snapshot order. Pembayaran berlebih, pembatalan, dan refund harus ditangani sebagai pengecualian/reversal, bukan komisi tambahan.

### ALNUM DIGITAL
- Sumber order: `DB.serviceOrders`; transaksi mitra: `DB.digitalPartnerTransactions`.
- Layanan milik ALNUM: rekam penerimaan dana sesuai nilai yang benar-benar diterima.
- Layanan mitra: hanya bagian komisi ALNUM yang masuk sebagai pendapatan platform; bagian mitra adalah kewajiban kepada mitra.
- Status `Berhasil` di browser tidak cukup sebagai bukti pembayaran jika tidak dapat dicocokkan dengan provider atau mutasi yang diverifikasi.

### ALNUM NUTRITION
- Sumber order: `DB.nutritionOrders`.
- Produk milik ALNUM dan produk mitra harus dibedakan dengan ID pemilik/mitra yang tepercaya.
- Produk mitra memakai acuan awal 20% ALNUM / 80% mitra, kecuali kontrak produk menetapkan nilai lain.
- **Kebijakan disetujui: komisi ALNUM diakui proporsional setiap kali cicilan benar-benar diterima dan diverifikasi**, dengan rumus alokasi kumulatif yang sama seperti ALNUM SHOP. Total komisi yang diakui tidak boleh melampaui komisi snapshot order.
- Jangan mengirim komisi order yang sama lebih dari sekali ketika status berubah atau webhook diulang.

## 4. Kunci idempotensi dan jejak audit

- Kunci event provider: `provider + provider_event_id`.
- Kunci pembayaran: `provider + provider_payment_id`.
- Kunci ledger: `unit + source_type + source_id`, dengan `source_id` berupa ID pembayaran/event internal yang unik.
- Simpan pemetaan event provider ke order dan ID baris ledger untuk rekonsiliasi.
- Jika RPC mengembalikan `null`, artinya event ledger dengan kunci unik itu sudah ada atau konflik diabaikan; Edge Function harus memeriksa baris yang sudah ada dan memastikan nominal/asalnya cocok, bukan menganggap event baru berhasil dicatat.
- Event dengan ID sama tetapi nominal/order/unit berbeda harus ditolak dan ditandai untuk pemeriksaan manual.

## 5. Alur server yang direncanakan

1. Terima webhook pada endpoint provider-specific.
2. Verifikasi signature sesuai dokumentasi resmi provider dan validasi timestamp/replay protection.
3. Catat event ID secara atomik agar event duplikat tidak diproses dua kali.
4. Ambil order dan aturan komisi dari database server.
5. Cocokkan unit, order, nominal, mata uang, penerima, dan status pembayaran.
6. Hitung komisi pada server memakai tarif dan komisi snapshot yang disepakati saat order dibuat; untuk cicilan, gunakan alokasi kumulatif agar pembulatan tidak membuat total melampaui komisi order.
7. Panggil `alnum_record_commission` menggunakan service role dari Edge Function.
8. Simpan hasil pemrosesan dan relasi ke ledger; kirim respons sukses ke provider.
9. Jalankan rekonsiliasi berkala antara provider, order, receipts, dan ledger.

## 6. Gerbang sebelum implementasi kode

Kebijakan cicilan Shop/Nutrition telah diputuskan: **komisi diakui proporsional pada setiap cicilan yang berhasil diverifikasi**. Namun adapter webhook final belum boleh dibuat sebelum dipastikan:
- Nama penyedia pembayaran yang akan digunakan.
- Akun merchant/produk pembayaran yang aktif dan dokumentasi webhook resminya.
- Aturan pencatatan biaya/pendapatan untuk produk milik ALNUM sendiri.
- Aturan pembagian pembayaran KIDS dan honor tutor.
- Skema database order yang menjadi sumber tepercaya untuk Edge Function.
- Proyek Supabase staging dan secret management untuk Edge Function.

## 7. Uji penerimaan sebelum produksi

- Signature tidak valid ditolak.
- Event replay/duplikat tidak menggandakan ledger.
- Nominal atau mata uang berbeda ditolak.
- Order/unit tidak ditemukan ditolak.
- Pembayaran pending/failed/cancelled tidak membuat komisi.
- Pembayaran cicilan Shop/Nutrition mengakui komisi proporsional hanya atas penerimaan yang tervalidasi; jumlah kumulatif tidak melampaui komisi snapshot order.
- Refund menghasilkan reversal yang tertaut ke sumber.
- Komisi Shop/Nutrition mengikuti tarif snapshot saat order dibuat.
- Pengguna browser termasuk admin tidak dapat memanggil RPC service-role-only.
- Total provider, receipts, dan ledger cocok pada rekonsiliasi.
