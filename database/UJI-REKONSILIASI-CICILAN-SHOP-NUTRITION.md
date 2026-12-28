# Uji Rekonsiliasi Cicilan ALNUM SHOP dan ALNUM NUTRITION

Status: rencana uji staging/read-only. Belum dijalankan pada Supabase produksi dan tidak mengubah transaksi.

## Kebijakan yang diuji

Komisi ALNUM diakui proporsional pada setiap cicilan yang berhasil diterima dan diverifikasi. Acuan awal: 20% ALNUM dan 80% mitra, kecuali kesepakatan produk/mitra yang disimpan saat penjualan menetapkan tarif lain.

## Contoh data uji

Pesanan mitra bernilai Rp1.000.000 dengan tarif komisi 20%:
- Cicilan 1: Rp300.000 → komisi ALNUM Rp60.000; hak mitra Rp240.000.
- Cicilan 2: Rp200.000 → komisi ALNUM Rp40.000; hak mitra Rp160.000.
- Cicilan 3: Rp500.000 → komisi ALNUM Rp100.000; hak mitra Rp400.000.
- Total: penerimaan Rp1.000.000; komisi ALNUM Rp200.000; hak mitra Rp800.000.

Setiap cicilan harus mempunyai payment_id/source_id tersendiri. Order ID boleh disimpan sebagai referensi metadata, tetapi tidak boleh dipakai sendirian sebagai identitas event cicilan.

## Matriks uji wajib

| No. | Skenario | Hasil yang diharapkan |
|---:|---|---|
| 1 | Cicilan pertama terverifikasi | Satu event ledger; komisi dan hak mitra sesuai nominal cicilan. |
| 2 | Cicilan kedua dengan payment ID berbeda | Event kedua tercatat terpisah; akumulasi sesuai jumlah diterima. |
| 3 | Webhook/event cicilan pertama dikirim ulang dengan ID sama | Tidak ada tambahan event atau pendapatan. |
| 4 | ID pembayaran sama tetapi nominal/order berbeda | Ditolak atau masuk pemeriksaan manual; jangan diam-diam dianggap duplikat yang sah. |
| 5 | Status pending, gagal, atau dibatalkan | Tidak ada pendapatan/komisi yang dikonfirmasi. |
| 6 | Cicilan lebih besar dari sisa tagihan | Ditolak atau ditahan untuk pemeriksaan; jangan mengakui kelebihan otomatis. |
| 7 | Total cicilan melebihi nilai pesanan | Tandai AMOUNT_MISMATCH; hentikan pengakuan otomatis sampai ditinjau. |
| 8 | Tarif komisi berubah setelah penjualan | Cicilan order lama tetap memakai tarif yang dibekukan saat order dibuat. |
| 9 | Refund sebagian | Catat reversal proporsional yang tertaut ke cicilan asal; jangan hapus transaksi asal. |
| 10 | Refund penuh | Reversal menutup nilai terkait sesuai bukti refund; audit tetap utuh. |
| 11 | Dua event cicilan diproses bersamaan | Tidak ada duplikasi; unique key dan transaksi database menjaga idempotensi. |
| 12 | Order Shop dibandingkan dengan Nutrition | Unit tetap benar dan tidak dapat tertukar. |
| 13 | Hak mitra dibayar sebagian | Payout hanya mengurangi saldo hak mitra sebesar nilai transfer yang benar-benar dibayar. |
| 14 | Pengguna non-admin mencoba membaca ledger | Akses ditolak oleh RLS. |
| 15 | Browser mencoba memanggil RPC pencatatan komisi | Ditolak; hanya service role di server tepercaya yang dapat memanggil. |

## Pemeriksaan penting terhadap desain RPC saat ini

RPC `alnum_record_commission` menggunakan unique key `(unit, source_type, source_id)` dan `ON CONFLICT DO NOTHING`. Untuk skema cicilan:
- `source_id` harus mewakili ID pembayaran/cicilan yang unik, bukan sekadar order ID.
- Edge Function harus memeriksa hasil RPC yang null (kemungkinan event duplikat) dengan mengambil event ledger yang sudah ada dan membandingkan unit, source type, payment ID, nominal, tarif, serta referensi order.
- Jika ID yang sama datang dengan isi yang berbeda, jangan mengabaikan perbedaan tersebut. Masukkan ke antrean pemeriksaan dan jangan mengubah event awal.
- Pastikan source_type dibedakan secara konsisten untuk provider payment, pembayaran manual terverifikasi, dan sumber migrasi.
- Satu cicilan tidak boleh dikirim dua kali dengan source_type berbeda hanya untuk menghindari unique key.

## Kriteria lulus

Semua skenario harus lulus di staging dengan akun admin dan non-admin. Total komisi + hak mitra harus sama dengan penerimaan yang memenuhi syarat, dan setiap pembayaran hanya dihitung sekali. Uji concurrency harus dijalankan di database, bukan hanya simulasi frontend.

## Larangan sebelum lulus

- Jangan menerapkan SQL ini ke produksi sebagai pengganti uji.
- Jangan backfill seluruh transaksi lama.
- Jangan mengaktifkan webhook/Edge Function produksi.
- Jangan mengubah data pembayaran atau pesanan lama.
- Jangan menyatakan buku besar telah aktif sebelum skema, fungsi, RLS, dan uji staging selesai.
